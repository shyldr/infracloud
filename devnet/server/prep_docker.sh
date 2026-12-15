#!/usr/bin/env bash
# =====================================================================
# prep_docker.sh — server klaarmaken voor de Docker-deployment
# Waar : CML Linux-server. labvm/deploy_docker.sh kopieert dit script eerst
#        met scp naar de server (/tmp) en voert het daar uit — vóór de git clone.
# Start: bash prep_docker.sh
# Wat  : 1) mappen maken + eenmalig SECRET_KEY in ~/flask_data/secret.env
#        2) git installeren als het ontbreekt (nodig voor clone/pull)
#        3) Docker installeren als het ontbreekt (command -v docker)
#        4) Docker-service starten en bij boot laten starten (systemctl enable --now)
#        5) controleren: docker info + docker run --rm hello-world
# Mag meerdere keren draaien: wat al bestaat, wordt overgeslagen.
# =====================================================================
set -e

echo ">> [1/5] Mappen en SECRET_KEY"
mkdir -p ~/flask_data ~/flask_backups
if [ ! -f ~/flask_data/secret.env ]; then
  echo "SECRET_KEY=$(python3 -c 'import secrets; print(secrets.token_hex(32))')" > ~/flask_data/secret.env
  chmod 600 ~/flask_data/secret.env
  echo "   nieuw: ~/flask_data/secret.env"
else
  echo "   bestaat al: ~/flask_data/secret.env"
fi

echo ">> [2/5] git"
if command -v git >/dev/null; then
  echo "   git is er al: $(git --version)"
else
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq git
fi

echo ">> [3/5] Docker"
# command -v docker geeft het pad van het programma, of een fout als het niet bestaat
if command -v docker >/dev/null; then
  echo "   Docker is er al: $(docker --version)"
else
  echo "   Docker ontbreekt => installeren (docker.io)"
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq docker.io
fi

echo ">> [4/5] Docker-service starten en inschakelen bij opstarten"
sudo systemctl enable --now docker

echo ">> [5/5] Werkt Docker?"
sudo docker info --format '   Docker server versie {{.ServerVersion}}, containers: {{.Containers}}, images: {{.Images}}'
sudo docker run --rm hello-world | grep "Hello from Docker"

echo ">> prep_docker.sh klaar"
