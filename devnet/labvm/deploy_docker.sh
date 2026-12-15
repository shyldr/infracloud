#!/usr/bin/env bash
# =====================================================================
# deploy_docker.sh — DEEL 2: beide Flask-apps automatisch deployen als Docker-containers
# Waar : LABVM (stuurt alles via SSH naar de CML-server)
# Start: bash labvm/deploy_docker.sh          (mag je 2x na elkaar draaien: geen fouten)
# Stappen:
#   0) controleren: SSH en sudo zonder wachtwoord
#   1) prep_docker.sh naar de server kopiëren (scp) en uitvoeren (Docker installeren/controleren)
#   2) laatste versie ophalen (git clone of git pull)
#   3) images bouwen: flask-app-image en flask-app-login-image
#   4) venv-apps stoppen (zelfde poorten 5050/5051)
#   5) backup van de database + oude containers stoppen en verwijderen (alleen als ze bestaan)
#   6) nieuwe containers starten (docker run -d --restart unless-stopped)
#   7) docker ps, docker port en curl-test
# =====================================================================
set -e   # stop bij de eerste fout: mislukt de build, dan worden de oude containers NIET verwijderd

source "$(dirname "$0")/config.sh"

titel "0) Verbinding met $SERVER controleren"
controleer_ssh
echo "SSH en sudo zonder wachtwoord: OK"

titel "1) prep_docker.sh op de server"
# Het script moet draaien VÓÓR de clone, daarom sturen we onze eigen kopie mee met scp
scp $SSH_OPTS -q "$(dirname "$0")/../server/prep_docker.sh" "$SERVER:/tmp/prep_docker.sh"
op_server "bash /tmp/prep_docker.sh"

titel "2) Laatste versie ophalen ($REPO_URL, branch $BRANCH)"
haal_code

titel "3) Images bouwen"
# Vangnet: geeft Docker Hub "429 Too Many Requests" (te veel downloads vanaf hetzelfde IP),
# dan opnieuw bouwen met de klassieke builder (DOCKER_BUILDKIT=0). Die gebruikt het
# basis-image python:3.12-slim dat al lokaal staat, zonder Docker Hub te contacteren.
for APP in flask_app flask_app_login; do
  [ "$APP" = flask_app ] && IMG=$IMG_APP || IMG=$IMG_LOGIN
  op_server "cd ~/$APPS_DIR/$APP && (sudo docker build $DOCKER_BUILD_OPTS -t $IMG . || sudo DOCKER_BUILDKIT=0 docker build $DOCKER_BUILD_OPTS -t $IMG .)"
done
op_server "sudo docker images | grep -E 'REPOSITORY|flask-app'"

titel "4) venv-apps stoppen (zelfde poorten)"
op_server "if [ -f ~/$APPS_DIR/server/stop_venv.sh ]; then bash ~/$APPS_DIR/server/stop_venv.sh flask_app; bash ~/$APPS_DIR/server/stop_venv.sh flask_app_login; fi"

titel "5) Backup + oude containers verwijderen (alleen als ze bestaan)"
op_server "if sudo docker ps -a --format '{{.Names}}' | grep -qx $CT_LOGIN; then F=~/flask_backups/users_docker_\$(date +%Y%m%d_%H%M%S).db; if sudo docker cp $CT_LOGIN:/app/data/users.db \$F 2>/dev/null; then sudo chown \$(id -u):\$(id -g) \$F; echo backup: \$F; else echo 'geen database om te backuppen'; fi; fi"
for C in $CT_APP $CT_LOGIN; do
  op_server "if sudo docker ps -a --format '{{.Names}}' | grep -qx $C; then echo 'container $C stoppen en verwijderen'; sudo docker stop $C >/dev/null; sudo docker rm $C >/dev/null; else echo 'container $C bestaat niet (eerste keer)'; fi"
done

titel "6) Nieuwe containers starten"
# -d                       : op de achtergrond (detached)
# --restart unless-stopped : herstart automatisch (crash, reboot), behalve als jij hem stopt
# -p HOST:CONTAINER        : poort op de server doorsturen naar de poort in de container
# -v volume:/app/data      : named volume => database blijft bestaan als de container weg is
# --env-file               : SECRET_KEY uit ~/flask_data/secret.env (niet in git, niet in het image)
op_server "sudo docker run -d --restart unless-stopped --name $CT_APP -p $PORT_APP:5050 $IMG_APP"
op_server "sudo docker run -d --restart unless-stopped --name $CT_LOGIN -p $PORT_LOGIN:5051 \
  -v $VOLUME:/app/data -e DATABASE_PATH=/app/data/users.db --env-file ~/flask_data/secret.env $IMG_LOGIN"

titel "7) Controle"
sleep 3
op_server "sudo docker ps --filter name=flask-app"
echo
op_server "echo -n '$CT_APP       : '; sudo docker port $CT_APP"
op_server "echo -n '$CT_LOGIN : '; sudo docker port $CT_LOGIN"
echo
op_server "sudo docker volume ls | grep -E 'DRIVER|$VOLUME'"
echo
op_server "curl -s -o /dev/null -w '   flask_app       http://localhost:$PORT_APP/  => HTTP %{http_code}\n' --max-time 15 http://localhost:$PORT_APP/"
op_server "curl -s -o /dev/null -w '   flask_app_login http://localhost:$PORT_LOGIN/  => HTTP %{http_code}\n' --max-time 15 http://localhost:$PORT_LOGIN/"
op_server "curl -s --max-time 15 http://localhost:$PORT_APP/ | grep -o 'Versie [0-9]*' | sed 's/^/   startpagina toont: /'"
curl -s -o /dev/null -w "   vanaf LABVM: flask_app => HTTP %{http_code}\n" --max-time 15 "http://$SERVER_IP:$PORT_APP/" || echo "   (niet bereikbaar vanaf LABVM)"
echo
SERVER_COMMIT=$(op_server "git -C ~/$REPO_DIR rev-parse HEAD")
GITHUB_COMMIT=$(git ls-remote "$REPO_URL" "refs/heads/$BRANCH" | cut -f1)
echo "Commit op de server : $SERVER_COMMIT"
echo "Commit op GitHub    : $GITHUB_COMMIT"
[ "$SERVER_COMMIT" = "$GITHUB_COMMIT" ] && echo "=> GELIJK" || echo "=> VERSCHILLEND!"

titel "Klaar: Docker-deployment"
echo "flask_app       : http://$SERVER_IP:$PORT_APP      (extern: http://<router-extern-IP>:$EXT_PORT_APP)"
echo "flask_app_login : http://$SERVER_IP:$PORT_LOGIN      (extern: http://<router-extern-IP>:$EXT_PORT_LOGIN)"
