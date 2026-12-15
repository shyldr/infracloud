#!/usr/bin/env bash
# =====================================================================
# status.sh — alles in één oogopslag (venv én Docker)
# Waar : LABVM (vraagt alles op via SSH bij de CML-server)
# Start: bash labvm/status.sh
# Toont: commits (server vs GitHub), venv-processen en poorten, Docker images/
#        containers/poorten/volumes, laatste logregels, curl-test en aantal gebruikers.
# Geen set -e hier: een statusoverzicht moet ALLES tonen, ook als één onderdeel faalt.
# =====================================================================
source "$(dirname "$0")/config.sh"

titel "1. Commit: server versus GitHub ($BRANCH)"
echo "server : $(op_server "git -C ~/$REPO_DIR log -1 --format='%H  %s'" 2>/dev/null || echo 'geen repo')"
echo "GitHub : $(git ls-remote "$REPO_URL" "refs/heads/$BRANCH" | cut -f1)"

titel "2. venv-processen (ps) en luisterende poorten (ss -lntp)"
# [v] in het patroon: zo vindt grep zichzelf niet terug in de proceslijst
op_server "ps -eo pid,user,etime,cmd | grep -E '[v]envs/flask_app(_login)?/bin/python' || echo '(geen venv-app actief)'"
echo
op_server "sudo ss -lntp | grep -E 'State|:($PORT_APP|$PORT_LOGIN) '"
for APP in flask_app flask_app_login; do
  echo "$APP PID-bestand: $(op_server "cat ~/$APPS_DIR/$APP/app.pid 2>/dev/null || echo 'geen'")"
done

titel "3. Docker: images, containers, poorten, volumes"
op_server "sudo docker images | grep -E 'REPOSITORY|flask-app'"
echo
op_server "sudo docker ps -a --filter name=flask-app"
echo
for C in $CT_APP $CT_LOGIN; do
  echo "docker port $C: $(op_server "sudo docker port $C 2>/dev/null | head -1" || true)"
done
echo
op_server "sudo docker volume ls | grep -E 'DRIVER|$VOLUME'"

titel "4. Laatste 10 logregels"
for APP in flask_app flask_app_login; do
  echo "--- venv-log ~/$APPS_DIR/$APP/app.log"
  op_server "tail -n 10 ~/$APPS_DIR/$APP/app.log 2>/dev/null || echo '(geen logbestand)'"
done
for C in $CT_APP $CT_LOGIN; do
  echo "--- docker logs --tail 10 $C"
  op_server "sudo docker logs --tail 10 $C 2>&1 || true"
done

titel "5. curl-test (HTTP-statuscode, 000 = geen antwoord)"
op_server "curl -s -o /dev/null -w 'server localhost:$PORT_APP   (flask_app)       => %{http_code}\n' --max-time 15 http://localhost:$PORT_APP/"
op_server "curl -s -o /dev/null -w 'server localhost:$PORT_LOGIN   (flask_app_login) => %{http_code}\n' --max-time 15 http://localhost:$PORT_LOGIN/"
curl -s -o /dev/null -w "LABVM  $SERVER_IP:$PORT_APP  (flask_app)       => %{http_code}\n" --max-time 15 "http://$SERVER_IP:$PORT_APP/"
curl -s -o /dev/null -w "LABVM  $SERVER_IP:$PORT_LOGIN  (flask_app_login) => %{http_code}\n" --max-time 15 "http://$SERVER_IP:$PORT_LOGIN/"

titel "6. Aantal gebruikers in de login-database"
TEL='import sqlite3,sys,os; print(sqlite3.connect(sys.argv[1]).execute("SELECT COUNT(*) FROM USER_HASH").fetchone()[0] if os.path.exists(sys.argv[1]) else "geen database")'
echo "venv   (~/flask_data/login/users.db): $(op_server "python3 -c '$TEL' ~/flask_data/login/users.db")"
echo "Docker (volume $VOLUME)    : $(op_server "sudo docker exec $CT_LOGIN python3 -c '$TEL' /app/data/users.db 2>/dev/null || echo 'container draait niet'")"
