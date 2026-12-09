#!/usr/bin/env bash
# =====================================================================
# Wordt door deploy_venv.sh (op de LABVM) via SSH op de server uitgevoerd.
#   1. laatste versie ophalen uit GitHub (clone of fetch + reset)
#   2. prep-script uitvoeren
#   3. beide apps (her)starten in hun venv
# Publieke repo (https): geen sleutel nodig. Privé-repo (git@...): de server
# gebruikt een read-only GitHub "deploy key" (~/.ssh/github_deploy), NIET in de repo.
# =====================================================================
set -euo pipefail

REPO_URL="${REPO_URL:?REPO_URL ontbreekt}"
BRANCH="${BRANCH:-main}"
SUBDIR="${SUBDIR:-devnet}"                     # map in de repo met de apps
BASE="${BASE:-$HOME/flask_deploy}"
REPO_DIR="$BASE/repo"
APP_ROOT="$REPO_DIR/$SUBDIR"
export BASE REPO_DIR APP_ROOT

if [ -f "$HOME/.ssh/github_deploy" ]; then
  export GIT_SSH_COMMAND="ssh -i $HOME/.ssh/github_deploy -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new"
fi

echo "== [deploy] 1. Code ophalen: $REPO_URL ($BRANCH)"
mkdir -p "$BASE"
# andere repository dan vorige keer? -> opnieuw clonen
if [ -d "$REPO_DIR/.git" ] && [ "$(git -C "$REPO_DIR" remote get-url origin)" != "$REPO_URL" ]; then
  echo "   andere repository dan vorige keer: opnieuw clonen"; rm -rf "$REPO_DIR"
fi
if [ -d "$REPO_DIR/.git" ]; then
  git -C "$REPO_DIR" fetch origin "$BRANCH"
  git -C "$REPO_DIR" reset --hard "origin/$BRANCH"
else
  git clone --branch "$BRANCH" "$REPO_URL" "$REPO_DIR"
fi
echo "   Versie: $(git -C "$REPO_DIR" log -1 --format='%h %s (%ci)')"

echo "== [deploy] 2. Prep-script"
bash "$APP_ROOT/scripts/prep_venv.sh"

echo "== [deploy] 3. Apps starten"
bash "$APP_ROOT/scripts/start_apps.sh"

IP=$(hostname -I | awk '{print $1}')
echo "== [deploy] KLAAR op $(hostname) ($IP)"
echo "   intern:  http://$IP:5050   https://$IP:5555"
