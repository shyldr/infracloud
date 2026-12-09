#!/usr/bin/env bash
# =====================================================================
# Preparation script (deel 1 - venv) - draait OP de CML Linux-server
# (ubuntu-te, 10.123.0.254) als gewone gebruiker (cisco).
#
#   1. controleert of git, python3, python3-venv en pip aanwezig zijn
#   2. maakt de nodige folders aan
#   3. maakt per Flask-app een Python virtual environment (venv)
#   4. installeert Flask + dependencies uit requirements.txt
#   5. maakt eenmalig een SECRET_KEY aan (buiten de repository, chmod 600)
#
# Gebruik:  bash prep_venv.sh   (wordt door remote_deploy.sh aangeroepen)
# =====================================================================
set -euo pipefail

BASE="${BASE:-$HOME/flask_deploy}"              # alles van de deployment
APP_ROOT="${APP_ROOT:-$BASE/repo/devnet}"       # map met flask_app/ en flask_app_login/
VENV_DIR="$BASE/venvs"                          # venvs NIET in de repo
APPS=(flask_app flask_app_login)

echo "== [prep] 1. Software controleren"
MISSING=()
command -v git     >/dev/null || MISSING+=(git)
command -v python3 >/dev/null || MISSING+=(python3)
python3 -c 'import ensurepip' 2>/dev/null || MISSING+=(python3-venv)
python3 -m pip --version >/dev/null 2>&1 || MISSING+=(python3-pip)
if [ ${#MISSING[@]} -gt 0 ]; then
  echo "   Ontbrekend: ${MISSING[*]} -> installeren met sudo"
  sudo apt-get update -y
  sudo apt-get install -y "${MISSING[@]}"
fi
git --version; python3 --version; python3 -m pip --version

echo "== [prep] 2. Folders aanmaken in $BASE"
mkdir -p "$VENV_DIR" "$BASE/logs" "$BASE/run" "$BASE/data"
chmod 700 "$BASE/data"

echo "== [prep] 3+4. venv per app + dependencies"
for APP in "${APPS[@]}"; do
  REQ="$APP_ROOT/$APP/requirements.txt"
  [ -f "$REQ" ] || { echo "   FOUT: $REQ niet gevonden (eerst git clone?)"; exit 1; }
  if [ ! -x "$VENV_DIR/$APP/bin/python" ]; then
    echo "   venv aanmaken: $VENV_DIR/$APP"
    python3 -m venv "$VENV_DIR/$APP"
  fi
  "$VENV_DIR/$APP/bin/python" -m pip install --quiet --upgrade pip
  "$VENV_DIR/$APP/bin/python" -m pip install --quiet -r "$REQ"
  echo "   $APP: $("$VENV_DIR/$APP/bin/python" -m pip show flask | grep ^Version)"
done

echo "== [prep] 5. SECRET_KEY (buiten de repo)"
if [ ! -f "$BASE/secret.env" ]; then
  ( umask 077; echo "SECRET_KEY=$(python3 -c 'import secrets;print(secrets.token_hex(32))')" > "$BASE/secret.env" )
  echo "   secret.env aangemaakt (chmod 600)"
else
  echo "   secret.env bestaat al"
fi

echo "== [prep] Klaar. Server is voorbereid."
