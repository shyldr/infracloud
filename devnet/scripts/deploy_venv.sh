#!/usr/bin/env bash
# =====================================================================
# Geautomatiseerde deployment (deel 1 - venv), uit te voeren OP DE LABVM.
# Verbindt via SSH (Static PAT op router-1: 10.10.20.1:2222 -> 10.123.0.254:22)
# met ubuntu-te en voert daar remote_deploy.sh uit:
#   git clone/pull  ->  prep_venv.sh  ->  start_apps.sh
#
# Gebruik (op de LABVM, in de map devnet):
#   bash scripts/deploy_venv.sh
#   BRANCH=<branch> bash scripts/deploy_venv.sh     (andere branch dan main)
#   SERVER=10.10.20.1 SSH_PORT=2222 SSH_USER=cisco bash scripts/deploy_venv.sh
# Tip: ssh-copy-id -p 2222 cisco@10.10.20.1  -> geen wachtwoord meer nodig.
# =====================================================================
set -euo pipefail

SERVER="${SERVER:-10.10.20.1}"
SSH_PORT="${SSH_PORT:-2222}"
SSH_USER="${SSH_USER:-cisco}"
REPO_URL="${REPO_URL:-https://github.com/shyldr/infracloud.git}"
BRANCH="${BRANCH:-main}"
SUBDIR="${SUBDIR:-devnet}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SSH=(ssh -p "$SSH_PORT" -o StrictHostKeyChecking=accept-new "$SSH_USER@$SERVER")

echo "### Deployment naar $SSH_USER@$SERVER:$SSH_PORT  (repo: $REPO_URL)"

# Eenmalig: systeempakketten (sudo vraagt het labwachtwoord interactief)
"${SSH[@]}" -t 'dpkg -s git python3-venv python3-pip >/dev/null 2>&1 \
  || { sudo apt-get update -y && sudo apt-get install -y git python3-venv python3-pip; }'

# Deployment zelf: het script wordt via stdin naar de server gestuurd
"${SSH[@]}" "REPO_URL='$REPO_URL' BRANCH='$BRANCH' SUBDIR='$SUBDIR' bash -s" < "$SCRIPT_DIR/remote_deploy.sh"

echo "### Extern testen:  bash scripts/test_e2e.sh $SERVER 50505 5555"
