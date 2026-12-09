#!/usr/bin/env bash
# =====================================================================
# Geautomatiseerde deployment (deel 2 - Docker), uit te voeren OP DE LABVM.
# Via SSH (Static PAT 10.10.20.1:2222 -> ubuntu-te:22):
#   1. prep_docker.sh          (folders, Docker, service, controle)
#   2. remote_deploy_docker.sh (git pull, images bouwen, oude containers
#                               weg, nieuwe containers met port mapping)
# Gebruik (in de map devnet):   bash scripts/deploy_docker.sh
#   BRANCH=<branch> bash scripts/deploy_docker.sh    (andere branch dan main)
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

echo "### Docker-deployment naar $SSH_USER@$SERVER:$SSH_PORT  ($REPO_URL, $BRANCH)"
# -t: sudo kan zo nodig interactief het labwachtwoord vragen
scp -q -P "$SSH_PORT" -o StrictHostKeyChecking=accept-new "$SCRIPT_DIR/prep_docker.sh" "$SSH_USER@$SERVER:prep_docker.sh"
"${SSH[@]}" -t 'bash ~/prep_docker.sh'
"${SSH[@]}" "REPO_URL='$REPO_URL' BRANCH='$BRANCH' SUBDIR='$SUBDIR' bash -s" < "$SCRIPT_DIR/remote_deploy_docker.sh"
echo "### Extern testen:  bash scripts/test_e2e.sh $SERVER 50505 5555"
