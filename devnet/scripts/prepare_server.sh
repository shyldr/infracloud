#!/usr/bin/env bash
# Preparation script voor de Linux-server (Ubuntu) in het CML-netwerk.
# Installeert de nodige software en zet de host-firewall (ufw) op.
# Gebruik:  sudo bash prepare_server.sh [--docker]
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Voer uit met sudo."; exit 1; }

WITH_DOCKER=false
[ "${1:-}" = "--docker" ] && WITH_DOCKER=true

echo ">> Pakketten bijwerken"
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y git curl ufw openssh-server python3 python3-venv python3-pip

if $WITH_DOCKER; then
  echo ">> Docker installeren"
  apt-get install -y docker.io docker-compose-v2 || apt-get install -y docker.io docker-compose
  systemctl enable --now docker
  # Huidige (sudo-)gebruiker mag docker gebruiken zonder sudo
  [ -n "${SUDO_USER:-}" ] && usermod -aG docker "$SUDO_USER"
fi

echo ">> Service-gebruiker 'flask' aanmaken"
id flask &>/dev/null || useradd --system --create-home --shell /usr/sbin/nologin flask

echo ">> Firewall (ufw) configureren"
ufw default deny incoming
ufw default allow outgoing
ufw allow 22/tcp   comment 'SSH'
ufw allow 5050/tcp comment 'flask_app'
ufw allow 5555/tcp comment 'flask_app_login (HTTPS)'
ufw --force enable
ufw status verbose

echo ">> Server is klaar."
