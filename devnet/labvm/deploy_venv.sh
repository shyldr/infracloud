#!/usr/bin/env bash
# =====================================================================
# deploy_venv.sh — DEEL 1: beide Flask-apps automatisch deployen met venv
# Waar : LABVM (stuurt alles via SSH naar de CML-server)
# Start: bash labvm/deploy_venv.sh
# Stappen:
#   0) controleren: SSH en sudo zonder wachtwoord
#   1) code ophalen op de server: eerste keer git clone, daarna git pull
#   2) server/prep_venv.sh uitvoeren op de server (software, mappen, venvs, pip)
#   3) backup van de login-database
#   4) draaiende apps stoppen: venv-apps via PID-bestand, containers op dezelfde poort
#   5) beide apps starten met nohup ... & en de PID bewaren ($!)
#   6) testen met curl + commit op de server vergelijken met GitHub
# Lokaal (op LABVM) draaien alleen: ssh, git ls-remote, curl. De rest draait op de server.
# =====================================================================
set -e   # stop bij de eerste fout: als bv. pip mislukt, wordt de app NIET gestart

source "$(dirname "$0")/config.sh"

titel "0) Verbinding met $SERVER controleren"
controleer_ssh
echo "SSH en sudo zonder wachtwoord: OK"

titel "1) Code ophalen ($REPO_URL, branch $BRANCH)"
haal_code

titel "2) prep_venv.sh op de server"
op_server "bash ~/$APPS_DIR/server/prep_venv.sh"

titel "3) Backup van de login-database (venv)"
op_server "if [ -f ~/flask_data/login/users.db ]; then F=~/flask_backups/users_venv_\$(date +%Y%m%d_%H%M%S).db; cp ~/flask_data/login/users.db \$F; echo backup: \$F; else echo 'nog geen database'; fi"

titel "4) Oude processen stoppen"
# Containers die dezelfde poorten gebruiken stoppen (niet verwijderen) — alleen als Docker bestaat
op_server "if command -v docker >/dev/null; then for C in $CT_APP $CT_LOGIN; do if sudo docker ps --format '{{.Names}}' | grep -qx \$C; then echo \"container \$C stoppen (poortconflict)\"; sudo docker stop \$C >/dev/null; fi; done; fi"
op_server "bash ~/$APPS_DIR/server/stop_venv.sh flask_app"
op_server "bash ~/$APPS_DIR/server/stop_venv.sh flask_app_login"

titel "5) Apps starten met nohup (PID in app.pid)"
op_server "bash ~/$APPS_DIR/server/start_venv.sh flask_app"
op_server "bash ~/$APPS_DIR/server/start_venv.sh flask_app_login"

titel "6) Testen"
echo "Luisterende poorten op de server (ss -lntp):"
op_server "ss -lntp | grep -E ':($PORT_APP|$PORT_LOGIN) '"
echo
echo "curl OP de server (localhost):"
op_server "curl -s -o /dev/null -w '   flask_app       http://localhost:$PORT_APP/  => HTTP %{http_code}\n' --max-time 15 http://localhost:$PORT_APP/"
op_server "curl -s -o /dev/null -w '   flask_app_login http://localhost:$PORT_LOGIN/  => HTTP %{http_code}\n' --max-time 15 http://localhost:$PORT_LOGIN/"
op_server "curl -s --max-time 15 http://localhost:$PORT_APP/ | grep -o 'Versie [0-9]*' | sed 's/^/   startpagina toont: /'"
echo
echo "curl vanaf LABVM naar de server ($SERVER_IP):"
curl -s -o /dev/null -w "   flask_app       => HTTP %{http_code}\n" --max-time 15 "http://$SERVER_IP:$PORT_APP/" || echo "   (niet bereikbaar vanaf LABVM)"
curl -s -o /dev/null -w "   flask_app_login => HTTP %{http_code}\n" --max-time 15 "http://$SERVER_IP:$PORT_LOGIN/" || echo "   (niet bereikbaar vanaf LABVM)"
echo
SERVER_COMMIT=$(op_server "git -C ~/$REPO_DIR rev-parse HEAD")
GITHUB_COMMIT=$(git ls-remote "$REPO_URL" "refs/heads/$BRANCH" | cut -f1)
echo "Commit op de server : $SERVER_COMMIT"
echo "Commit op GitHub    : $GITHUB_COMMIT"
if [ "$SERVER_COMMIT" = "$GITHUB_COMMIT" ]; then
  echo "=> GELIJK: de server draait de laatste versie van GitHub"
else
  echo "=> VERSCHILLEND: de server draait NIET de laatste versie!"
fi

titel "Klaar: venv-deployment"
echo "flask_app       : http://$SERVER_IP:$PORT_APP      (extern: http://<router-extern-IP>:$EXT_PORT_APP)"
echo "flask_app_login : http://$SERVER_IP:$PORT_LOGIN      (extern: http://<router-extern-IP>:$EXT_PORT_LOGIN)"
