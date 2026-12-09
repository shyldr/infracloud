#!/usr/bin/env bash
# =====================================================================
# Preparation script (deel 2 - Docker) - draait OP ubuntu-te als cisco.
#   1. de nodige folders creëren
#   2. Docker installeren indien nodig
#   3. de Docker-service activeren en starten
#   4. de werking van Docker controleren (docker info + hello-world)
#   5. SECRET_KEY voor flask_app_login (buiten de repo, chmod 600)
# Wordt door deploy_docker.sh (LABVM) via SSH uitgevoerd.
# =====================================================================
set -euo pipefail
BASE="${BASE:-$HOME/flask_deploy}"

echo "== [prep-docker] 1. Folders"
mkdir -p "$BASE/repo" "$BASE/logs"
ls -ld "$BASE" "$BASE"/*

echo "== [prep-docker] 2. Docker installeren indien nodig"
if ! command -v docker >/dev/null; then
  sudo apt-get update -y
  sudo apt-get install -y docker.io git curl
else
  echo "   Docker is al geïnstalleerd: $(docker --version)"
fi
command -v git >/dev/null || sudo apt-get install -y git

echo "== [prep-docker] 3. Docker-service activeren en starten"
if command -v systemctl >/dev/null && [ -d /run/systemd/system ]; then
  sudo systemctl enable --now docker
  systemctl is-active docker
else
  echo "   (geen systemd: docker-daemon wordt verondersteld actief te zijn)"
fi
# cisco in de groep docker -> docker zonder sudo (vanaf de volgende login)
id -nG | grep -qw docker || sudo usermod -aG docker "$USER" || true

DOCKER=docker; docker info >/dev/null 2>&1 || DOCKER="sudo docker"

echo "== [prep-docker] 4. Werking van Docker controleren"
$DOCKER info --format 'Server {{.ServerVersion}}, storage {{.Driver}}, containers {{.Containers}}, images {{.Images}}'
$DOCKER run --rm hello-world | grep -m1 "Hello from Docker"

echo "== [prep-docker] 5. SECRET_KEY"
if [ ! -f "$BASE/secret.env" ]; then
  ( umask 077; echo "SECRET_KEY=$(python3 -c 'import secrets;print(secrets.token_hex(32))' 2>/dev/null || head -c32 /dev/urandom | od -An -tx1 | tr -d ' \n')" > "$BASE/secret.env" )
  echo "   secret.env aangemaakt (chmod 600)"
else
  echo "   secret.env bestaat al"
fi
echo "== [prep-docker] Klaar. Docker is operationeel."
