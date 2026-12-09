#!/usr/bin/env bash
# Geautomatiseerde deployment VANUIT DE LABVM naar ubuntu-te (via Static PAT 2222 -> :22).
#   bash labvm/deploy.sh venv     # deel 1
#   bash labvm/deploy.sh docker   # deel 2
#   bash labvm/deploy.sh test     # end-to-end test (intern + extern)
# Het labwachtwoord (cisco) wordt door ssh/sudo gevraagd; het staat nergens in een bestand.
set -euo pipefail
MODE="${1:?gebruik: $0 venv|docker|test}"
ROUTER="${ROUTER:-10.10.20.1}"
SSH_PORT="${SSH_PORT:-2222}"
USER_TE="${USER_TE:-cisco}"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# Eén SSH-verbinding hergebruiken (wachtwoord maar één keer typen)
SSH_OPTS="-o StrictHostKeyChecking=accept-new -o ControlMaster=auto -o ControlPath=/tmp/te-%r@%h:%p -o ControlPersist=60"
SSH="ssh -t -p $SSH_PORT $SSH_OPTS $USER_TE@$ROUTER"

case "$MODE" in
  venv|docker)
    echo ">> Scripts kopiëren naar ubuntu-te:~/deploy/bin"
    $SSH "mkdir -p ~/deploy/bin"
    scp -P "$SSH_PORT" $SSH_OPTS "$HERE"/scripts/{common.sh,prep_venv.sh,prep_docker.sh,deploy_venv.sh,deploy_docker.sh,stop_venv.sh} \
        "$USER_TE@$ROUTER:deploy/bin/"
    [ -n "${REPO_URL:-}" ] && R="REPO_URL=$REPO_URL " || R=""
    echo ">> Deployment ($MODE) uitvoeren op ubuntu-te"
    $SSH "${R}bash ~/deploy/bin/deploy_$MODE.sh"
    ;;
  test)
    echo "== Intern (vanaf ubuntu-te zelf)"
    $SSH "curl -s http://localhost:5050/health; echo; curl -sk https://localhost:5555/health; echo"
    echo "== Extern (vanaf de LABVM via Static PAT)"
    bash "$HERE/scripts/test_e2e.sh" "$ROUTER" 50505 5555
    ;;
  *) echo "onbekende modus: $MODE"; exit 1;;
esac
