#!/usr/bin/env bash
# =====================================================================
# stop_venv.sh <appnaam> — stopt ÉÉN venv-app, de andere blijft draaien
# Waar : CML Linux-server (wordt gebruikt door labvm/deploy_venv.sh en deploy_docker.sh)
# Start: bash ~/infracloud/devnet/server/stop_venv.sh flask_app
# Wat  : leest de PID uit <app>/app.pid, stuurt "kill" (SIGTERM = net afsluiten),
#        wacht tot het proces weg is en verwijdert het PID-bestand.
#        Draait de app niet? Dan is dat geen fout (zodat een script 2x kan draaien).
# =====================================================================
set -e

APP="$1"
APPS_DIR="$(cd "$(dirname "$0")/.." && pwd)"
case "$APP" in
  flask_app|flask_app_login) ;;
  *) echo "Gebruik: $0 flask_app|flask_app_login"; exit 1 ;;
esac

PIDFILE="$APPS_DIR/$APP/app.pid"

if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
  PID=$(cat "$PIDFILE")
  echo "$APP stoppen (PID $PID)"
  kill "$PID"
  # maximaal 5 seconden wachten tot het proces echt weg is
  for i in 1 2 3 4 5; do
    kill -0 "$PID" 2>/dev/null || break
    sleep 1
  done
  kill -0 "$PID" 2>/dev/null && kill -9 "$PID"   # hard stoppen als het niet lukte
  echo "$APP gestopt"
else
  echo "$APP draait niet (geen geldig PID-bestand)"
fi
rm -f "$PIDFILE"
