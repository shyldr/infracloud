#!/usr/bin/env bash
# Deel 2 - stap 5: geautomatiseerde deployment (Docker) op ubuntu-te.
#  1. prep-script uitvoeren (Docker aanwezig + actief)
#  2. laatste versie ophalen uit GitHub
#  3. Docker-images bouwen
#  4. vorige containers stoppen en verwijderen
#  5. nieuwe containers starten met port mapping
# Uitvoeren als gewone gebruiker (cisco):  bash deploy_docker.sh
set -euo pipefail
cd "$(dirname "$0")"; source ./common.sh
D="sudo docker"

echo ">> [1/5] Prep-script uitvoeren"
sudo BASE="$BASE" bash ./prep_docker.sh
bash ./stop_venv.sh || true            # venv-versie van deel 1 vrijgeven (zelfde poorten)

echo ">> [2/5] GitHub"
fetch_repo
secret_env
TAG="$(git -C "$REPO_DIR" rev-parse --short HEAD)"

echo ">> [3/5] Images bouwen (tag latest + $TAG)"
$D build -q -t flask_app:latest       -t "flask_app:$TAG"       "$REPO_DIR/flask_app"
$D build -q -t flask_app_login:latest -t "flask_app_login:$TAG" "$REPO_DIR/flask_app_login"

echo ">> [4/5] Vorige containers stoppen en verwijderen"
for C in flask_app flask_app_login; do
  $D rm -f "$C" >/dev/null 2>&1 && echo "   $C verwijderd" || echo "   $C bestond niet"
done

echo ">> [5/5] Containers starten met port mapping"
$D run -d --name flask_app --restart unless-stopped -p 5050:5050 flask_app:latest
$D run -d --name flask_app_login --restart unless-stopped -p 5555:5555 \
   --env-file "$BASE/.env" -v login_data:/home/flask_app_login/data flask_app_login:latest

sleep 5
$D ps --filter name=flask_app --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
$D image prune -f >/dev/null
echo ">> Deployment (Docker) klaar: http://10.123.0.254:5050  https://10.123.0.254:5555"
