#!/usr/bin/env bash
# Namiddag - Geautomatiseerde deployment met Docker vanuit GitHub
# op de CML Linux-server.
# Vereist: sudo bash prepare_server.sh --docker
# Gebruik:  sudo bash deploy_docker.sh
#           (andere repo: sudo REPO_URL=https://github.com/<account>/<repo>.git SUBDIR=<map> bash deploy_docker.sh)
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Voer uit met sudo."; exit 1; }
REPO_URL="${REPO_URL:-https://github.com/shyldr/infracloud.git}"
BRANCH="${BRANCH:-main}"
SUBDIR="${SUBDIR:-devnet}"          # map in de repo waarin docker-compose.yml staat
REPO_DIR=/opt/infracloud-docker

command -v docker >/dev/null || { echo "Docker ontbreekt: voer eerst prepare_server.sh --docker uit."; exit 1; }

# venv-services van de voormiddag stoppen (zelfde poorten)
systemctl disable --now flask_app flask_app_login 2>/dev/null || true

echo ">> Code ophalen uit $REPO_URL ($BRANCH)"
if [ -d "$REPO_DIR/.git" ]; then
  git -C "$REPO_DIR" fetch --all && git -C "$REPO_DIR" reset --hard "origin/$BRANCH"
else
  git clone --branch "$BRANCH" "$REPO_URL" "$REPO_DIR"
fi
cd "$REPO_DIR/$SUBDIR"

if [ ! -f .env ]; then
  echo "SECRET_KEY=$(python3 -c 'import secrets; print(secrets.token_hex(32))')" > .env
  chmod 600 .env
fi

COMPOSE="docker compose"
$COMPOSE version >/dev/null 2>&1 || COMPOSE="docker-compose"

echo ">> Images bouwen en containers starten"
$COMPOSE up -d --build
$COMPOSE ps
docker image ls | grep -E "flask_app|REPOSITORY"

IP=$(hostname -I | awk '{print $1}')
echo ">> Deployment klaar: http://$IP:5050  en  https://$IP:5555"
