#!/usr/bin/env bash
# =====================================================================
# start_venv.sh <appnaam> — start ÉÉN app op de achtergrond met nohup
# Waar : CML Linux-server (wordt gebruikt door labvm/deploy_venv.sh)
# Start: bash ~/infracloud/devnet/server/start_venv.sh flask_app
#        bash ~/infracloud/devnet/server/start_venv.sh flask_app_login
# Wat  : - start de app met de Python uit haar venv (~/venvs/<app>/bin/python)
#        - nohup  : de app blijft draaien als de SSH-sessie sluit
#        - -u     : geen output-buffer => logregels meteen in app.log
#        - > app.log 2>&1 : gewone output (1) én foutmeldingen (2) naar hetzelfde logbestand
#        - &      : op de achtergrond;  $! = PID van dat achtergrondproces => app.pid
# =====================================================================
set -e

APP="$1"
APPS_DIR="$(cd "$(dirname "$0")/.." && pwd)"
case "$APP" in
  flask_app)       PORT=5050 ;;
  flask_app_login) PORT=5051 ;;
  *) echo "Gebruik: $0 flask_app|flask_app_login"; exit 1 ;;
esac

cd "$APPS_DIR/$APP"

# Draait hij al? (kill -0 stuurt geen signaal, maar test alleen of de PID bestaat)
if [ -f app.pid ] && kill -0 "$(cat app.pid)" 2>/dev/null; then
  echo "$APP draait al (PID $(cat app.pid))"
  exit 0
fi

# Is de poort al bezet door een ander programma (bv. een container of een manueel gestarte app)?
if ss -lnt | grep -q ":$PORT "; then
  echo "FOUT: poort $PORT is al in gebruik. Wie luistert er?"
  sudo ss -lntp | grep ":$PORT "
  exit 1
fi

if [ "$APP" = "flask_app_login" ]; then
  # Database BUITEN de repo-map => overleeft git pull / nieuwe clone
  export DATABASE_PATH=~/flask_data/login/users.db
  # SECRET_KEY inlezen uit het geheime bestand (staat niet in git)
  set -a; source ~/flask_data/secret.env; set +a
fi

# < /dev/null: de app leest niets van de SSH-sessie => SSH kan meteen afsluiten
nohup ~/venvs/$APP/bin/python -u "$APP.py" > app.log 2>&1 < /dev/null &
echo $! > app.pid
echo "$APP gestart met PID $(cat app.pid), log: $APPS_DIR/$APP/app.log"

# Even wachten en controleren dat hij niet meteen crasht
sleep 2
if ! kill -0 "$(cat app.pid)" 2>/dev/null; then
  echo "FOUT: $APP is meteen gestopt. Laatste logregels:"
  tail -n 20 app.log
  rm -f app.pid
  exit 1
fi
