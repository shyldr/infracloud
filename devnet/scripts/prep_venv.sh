#!/usr/bin/env bash
# Deel 1 - stap 3: preparation script (Python venv) voor ubuntu-te.
#  - installeert git, python3, python3-venv, python3-pip (indien nodig)
#  - maakt de mappen aan
#  - maakt per app een venv en installeert requirements.txt (als de code er al is)
# Gebruik: sudo bash prep_venv.sh            (APP_USER = de gebruiker die sudo gebruikte)
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "Voer uit met sudo."; exit 1; }

APP_USER="${SUDO_USER:-cisco}"
BASE="${BASE:-/home/$APP_USER/deploy}"        # alles van de deployment staat hier
VENV_DIR="$BASE/venvs"
REPO_DIR="$BASE/repo"

echo ">> [1/4] Pakketten controleren"
NEED=""
for p in git python3 python3-venv python3-pip curl; do dpkg -s "$p" >/dev/null 2>&1 || NEED="$NEED $p"; done
if [ -n "$NEED" ]; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y && apt-get install -y $NEED
else
  echo "   alles al geïnstalleerd"
fi

echo ">> [2/4] Mappen aanmaken in $BASE"
install -d -o "$APP_USER" -g "$APP_USER" "$BASE" "$VENV_DIR" "$BASE/logs" "$BASE/run" "$BASE/data"

echo ">> [3/4] venv per app + dependencies"
for APP in flask_app flask_app_login; do
  sudo -u "$APP_USER" python3 -m venv "$VENV_DIR/$APP"
  sudo -u "$APP_USER" "$VENV_DIR/$APP/bin/python" -m pip install --quiet --upgrade pip
  if [ -f "$REPO_DIR/$APP/requirements.txt" ]; then
    sudo -u "$APP_USER" "$VENV_DIR/$APP/bin/python" -m pip install --quiet -r "$REPO_DIR/$APP/requirements.txt"
    echo "   $APP: requirements.txt geïnstalleerd"
  else
    sudo -u "$APP_USER" "$VENV_DIR/$APP/bin/python" -m pip install --quiet flask
    echo "   $APP: nog geen code, enkel flask geïnstalleerd"
  fi
done

echo ">> [4/4] Controle"
git --version; python3 --version
for APP in flask_app flask_app_login; do
  echo -n "   $APP: "; "$VENV_DIR/$APP/bin/python" -c "import flask, importlib.metadata as m; print('flask', m.version('flask'))"
done
echo ">> Prep (venv) klaar."
