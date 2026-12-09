#!/usr/bin/env bash
# =====================================================================
# Wordt door deploy_docker.sh (LABVM) via SSH op ubuntu-te uitgevoerd,
# NA prep_docker.sh:
#   1. laatste versie van de GitHub-repository ophalen
#   2. venv-versie van deel 1 stoppen (poorten 5050/5555 vrijmaken)
#   3. Docker-images bouwen (tag = git commit + latest)
#   4. vorige containers stoppen en verwijderen
#   5. nieuwe containers starten met port mapping
#   6. controleren (docker ps + health check)
# =====================================================================
set -euo pipefail
REPO_URL="${REPO_URL:?REPO_URL ontbreekt}"
BRANCH="${BRANCH:-main}"
SUBDIR="${SUBDIR:-devnet}"
BASE="${BASE:-$HOME/flask_deploy}"
REPO_DIR="$BASE/repo"
APP_ROOT="$REPO_DIR/$SUBDIR"
DOCKER=docker; docker info >/dev/null 2>&1 || DOCKER="sudo docker"

[ -f "$HOME/.ssh/github_deploy" ] && export GIT_SSH_COMMAND="ssh -i $HOME/.ssh/github_deploy -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new"

echo "== [docker] 1. Code ophalen: $REPO_URL ($BRANCH)"
# andere repository dan vorige keer? -> opnieuw clonen
if [ -d "$REPO_DIR/.git" ] && [ "$(git -C "$REPO_DIR" remote get-url origin)" != "$REPO_URL" ]; then
  echo "   andere repository dan vorige keer: opnieuw clonen"; rm -rf "$REPO_DIR"
fi
if [ -d "$REPO_DIR/.git" ]; then
  git -C "$REPO_DIR" fetch origin "$BRANCH"
  git -C "$REPO_DIR" reset --hard "origin/$BRANCH"
else
  rm -rf "$REPO_DIR"; git clone --branch "$BRANCH" "$REPO_URL" "$REPO_DIR"
fi
TAG=$(git -C "$REPO_DIR" rev-parse --short HEAD)
echo "   Versie: $(git -C "$REPO_DIR" log -1 --format='%h %s (%ci)')"

echo "== [docker] 2. venv-versie (deel 1) stoppen als die nog draait"
[ -f "$APP_ROOT/scripts/stop_apps.sh" ] && BASE="$BASE" bash "$APP_ROOT/scripts/stop_apps.sh" || true

echo "== [docker] 3. Images bouwen"
for APP in flask_app flask_app_login; do
  $DOCKER build -q -t "$APP:$TAG" -t "$APP:latest" "$APP_ROOT/$APP"
done
$DOCKER image ls --format 'table {{.Repository}}\t{{.Tag}}\t{{.ID}}\t{{.Size}}' | grep -E 'REPOSITORY|^flask_app'

echo "== [docker] 4. Vorige containers stoppen en verwijderen"
for C in flask_app flask_app_login; do
  if $DOCKER ps -a --format '{{.Names}}' | grep -qx "$C"; then
    $DOCKER rm -f "$C" >/dev/null && echo "   verwijderd: $C"
  fi
done

echo "== [docker] 5. Nieuwe containers starten (port mapping host:container)"
$DOCKER run -d --name flask_app --restart unless-stopped \
  -p 5050:5050 flask_app:latest >/dev/null
$DOCKER run -d --name flask_app_login --restart unless-stopped \
  -p 5555:5555 --env-file "$BASE/secret.env" \
  -v flask_login_data:/home/flask_app_login/data flask_app_login:latest >/dev/null

echo "== [docker] 6. Controle"
ok=0
for i in $(seq 1 30); do
  a=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:5050/health || true)
  b=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:5555/health || true)
  [ "$a" = 200 ] && [ "$b" = 200 ] && { ok=1; break; }; sleep 1
done
$DOCKER ps --filter name=flask_app --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
if [ $ok = 1 ]; then echo "== [docker] KLAAR: beide containers actief (image-tag $TAG)"
else echo "== [docker] FOUT: containers antwoorden niet"; $DOCKER logs --tail 20 flask_app; $DOCKER logs --tail 20 flask_app_login; exit 1; fi
