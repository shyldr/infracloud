#!/usr/bin/env bash
# Deel 2 - stap 3: preparation script (Docker) voor ubuntu-te.
#  - maakt de mappen aan
#  - installeert Docker indien nodig
#  - activeert en start de Docker-service
#  - controleert de werking van Docker (docker info + hello-world)
# Gebruik: sudo bash prep_docker.sh
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "Voer uit met sudo."; exit 1; }

APP_USER="${SUDO_USER:-cisco}"
BASE="${BASE:-/home/$APP_USER/deploy}"

echo ">> [1/4] Mappen aanmaken in $BASE"
install -d -o "$APP_USER" -g "$APP_USER" "$BASE" "$BASE/logs"

echo ">> [2/4] Docker installeren indien nodig"
if command -v docker >/dev/null 2>&1; then
  echo "   Docker is al aanwezig: $(docker --version)"
else
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get install -y docker.io docker-compose-v2 git || apt-get install -y docker.io git
fi
command -v git >/dev/null || apt-get install -y git

echo ">> [3/4] Docker-service activeren en starten"
systemctl enable --now docker
usermod -aG docker "$APP_USER" || true

echo ">> [4/4] Werking controleren"
systemctl is-active docker
docker info --format 'Server version: {{.ServerVersion}} | Containers: {{.Containers}} | Images: {{.Images}}'
if docker run --rm hello-world 2>&1 | grep -m1 "Hello from Docker"; then :; else
  echo "   WAARSCHUWING: hello-world kon niet gedownload worden (internet/NAT of Docker Hub rate limit?)"
fi
echo ">> Prep (Docker) klaar."
