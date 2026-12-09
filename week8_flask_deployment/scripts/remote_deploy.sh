#!/usr/bin/env bash
# =====================================================================
# Wordt door deploy_venv.sh (op de LABVM) via SSH op de server uitgevoerd.
#   1. laatste versie ophalen uit GitHub (clone of fetch + reset)
#   2. prep-script uitvoeren
#   3. beide apps (her)starten in hun venv
# Privé-repo: de server gebruikt een read-only GitHub "deploy key"
# (~/.ssh/github_deploy). Die sleutel staat NIET in de repository.
# =====================================================================
set -euo pipefail

REPO_URL="${REPO_URL:?REPO_URL ontbreekt}"
BRANCH="${BRANCH:-main}"
BASE="${BASE:-$HOME/flask_deploy}"
REPO_DIR="$BASE/repo"
export BASE REPO_DIR

if [ -f "$HOME/.ssh/github_deploy" ]; then
  export GIT_SSH_COMMAND="ssh -i $HOME/.ssh/github_deploy -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new"
fi

echo "== [deploy] 1. Code ophalen: $REPO_URL ($BRANCH)"
mkdir -p "$BASE"
if [ -d "$REPO_DIR/.git" ]; then
  git -C "$REPO_DIR" fetch origin "$BRANCH"
  git -C "$REPO_DIR" reset --hard "origin/$BRANCH"
else
  git clone --branch "$BRANCH" "$REPO_URL" "$REPO_DIR"
fi
echo "   Versie: $(git -C "$REPO_DIR" log -1 --format='%h %s (%ci)')"

echo "== [deploy] 2. Prep-script"
bash "$REPO_DIR/scripts/prep_venv.sh"

echo "== [deploy] 3. Apps starten"
bash "$REPO_DIR/scripts/start_apps.sh"

IP=$(hostname -I | awk '{print $1}')
echo "== [deploy] KLAAR op $(hostname) ($IP)"
echo "   intern:  http://$IP:5050   https://$IP:5555"
