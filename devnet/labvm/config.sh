#!/usr/bin/env bash
# =====================================================================
# config.sh — ALLE instellingen op één plek
# Waar : LABVM. Wordt NIET zelf gestart, maar ingelezen ("source") door
#        de andere labvm/*.sh-scripts.
# Hoe  : pas hieronder de waarden aan aan jouw lab. Elke waarde kan je ook
#        tijdelijk overschrijven, bv.:  SERVER_IP=10.123.0.10 bash labvm/deploy_docker.sh
#        (de vorm ${VAR:-standaard} betekent: "gebruik VAR als die bestaat, anders standaard")
# =====================================================================

# --- CML Linux-server -------------------------------------------------
SERVER_IP="${SERVER_IP:-10.123.0.254}"
SERVER_USER="${SERVER_USER:-cisco}"
SERVER="$SERVER_USER@$SERVER_IP"

# --- GitHub ------------------------------------------------------------
REPO_URL="${REPO_URL:-https://github.com/shyldr/infracloud.git}"
BRANCH="${BRANCH:-main}"
# Map op de server waar de repo gekloond wordt, en de submap met de apps
REPO_DIR="${REPO_DIR:-infracloud}"            # = ~/infracloud op de server
APPS_DIR="$REPO_DIR/devnet"                    # = ~/infracloud/devnet

# --- Poorten (server -> extern via router) -----------------------------
PORT_APP=5050            # flask_app       op de server  (extern 50505 via Static PAT)
PORT_LOGIN=5051          # flask_app_login op de server  (extern 50506 via Static PAT)
EXT_PORT_APP=50505
EXT_PORT_LOGIN=50506

# --- Docker-namen ------------------------------------------------------
IMG_APP=flask-app-image
IMG_LOGIN=flask-app-login-image
CT_APP=flask-app
CT_LOGIN=flask-app-login
VOLUME=flask_login_data

# Extra opties voor "docker build" (normaal leeg; alleen nodig achter een proxy)
DOCKER_BUILD_OPTS="${DOCKER_BUILD_OPTS:-}"

# --- SSH-opties ----------------------------------------------------------
# BatchMode=yes          : nooit om een wachtwoord vragen (anders blijft een script hangen)
# StrictHostKeyChecking  : de eerste keer de server-sleutel automatisch aanvaarden
# ConnectTimeout=5       : niet eindeloos wachten als de server onbereikbaar is
SSH_OPTS="-o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=5"

# --- Hulpfuncties ------------------------------------------------------
# op_server "commando"  => voert een commando uit OP DE SERVER via SSH
op_server() {
  ssh $SSH_OPTS "$SERVER" "$@"
}

# titel "tekst"  => duidelijke kop in de uitvoer
titel() {
  echo
  echo "=================================================================="
  echo ">> $*"
  echo "=================================================================="
}

# haal_code  => de eerste keer git clone, daarna git pull (laatste versie van GitHub)
haal_code() {
  op_server "command -v git >/dev/null || (sudo apt-get update -qq && sudo apt-get install -y -qq git)"
  if op_server "test -d ~/$REPO_DIR/.git"; then
    echo "Repo bestaat al op de server => git pull"
    op_server "cd ~/$REPO_DIR && git fetch -q origin && git checkout -q $BRANCH && git pull --ff-only origin $BRANCH"
  else
    echo "Repo bestaat nog niet op de server => git clone"
    op_server "git clone -b $BRANCH $REPO_URL ~/$REPO_DIR"
  fi
  echo "Commit op de server: $(op_server "git -C ~/$REPO_DIR rev-parse --short HEAD")"
}

# controleer_ssh  => stopt meteen als SSH zonder wachtwoord of sudo zonder wachtwoord niet werkt
controleer_ssh() {
  if ! op_server true; then
    echo "FOUT: geen SSH-verbinding zonder wachtwoord met $SERVER."
    echo "      Voer eerst uit:  bash labvm/setup_ssh.sh"
    exit 1
  fi
  if ! op_server "sudo -n true" 2>/dev/null; then
    echo "FOUT: sudo vraagt een wachtwoord op de server."
    echo "      Voer eerst uit:  bash labvm/setup_ssh.sh   (eenmalig, vraagt 1x het wachtwoord)"
    exit 1
  fi
}
