#!/usr/bin/env bash
# =====================================================================
# prep_venv.sh — server klaarmaken voor de venv-deployment
# Waar : CML Linux-server (wordt automatisch gestart door labvm/deploy_venv.sh)
# Start: bash ~/infracloud/devnet/server/prep_venv.sh
# Wat  : 1) installeert git, python3, pip, venv en curl ALLEEN als ze ontbreken
#        2) maakt de mappen ~/venvs, ~/flask_data/login, ~/flask_backups
#        3) maakt eenmalig een geheime SECRET_KEY in ~/flask_data/secret.env (niet in git!)
#        4) maakt per app een venv BUITEN de repo-map (~/venvs/<app>)
#        5) installeert de pakketten uit requirements.txt in elke venv
# Mag meerdere keren draaien: wat al bestaat, wordt overgeslagen of hergebruikt.
# =====================================================================
set -e   # stop meteen als één commando mislukt => de app wordt dan ook niet gestart

# Map van de apps = de map boven deze server/-map (bv. ~/infracloud/devnet)
APPS_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APPS="flask_app flask_app_login"

echo ">> [1/5] Software controleren"
ONTBREEKT=""
for PKG in git python3 python3-pip python3-venv curl; do
  # dpkg -s geeft een fout (exitcode <> 0) als het pakket niet geïnstalleerd is
  if dpkg -s "$PKG" >/dev/null 2>&1; then
    echo "   $PKG: al geïnstalleerd"
  else
    ONTBREEKT="$ONTBREEKT $PKG"
  fi
done
if [ -n "$ONTBREEKT" ]; then
  echo "   installeren:$ONTBREEKT"
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq $ONTBREEKT
fi

echo ">> [2/5] Mappen maken (mkdir -p = geen fout als de map al bestaat)"
mkdir -p ~/venvs ~/flask_data/login ~/flask_backups
ls -ld ~/venvs ~/flask_data/login ~/flask_backups

echo ">> [3/5] SECRET_KEY"
if [ ! -f ~/flask_data/secret.env ]; then
  echo "SECRET_KEY=$(python3 -c 'import secrets; print(secrets.token_hex(32))')" > ~/flask_data/secret.env
  chmod 600 ~/flask_data/secret.env      # alleen de eigenaar mag dit lezen
  echo "   nieuw: ~/flask_data/secret.env"
else
  echo "   bestaat al: ~/flask_data/secret.env (niet overschreven, anders worden sessies ongeldig)"
fi

for APP in $APPS; do
  echo ">> [4/5] venv voor $APP"
  if [ -x ~/venvs/$APP/bin/python ]; then
    echo "   bestaat al: ~/venvs/$APP (wordt hergebruikt)"
  else
    python3 -m venv ~/venvs/$APP
    echo "   aangemaakt: ~/venvs/$APP"
  fi

  echo ">> [5/5] pakketten voor $APP (pip zegt 'Requirement already satisfied' als ze er al zijn)"
  # Geen "| tail" hierachter: dan zou set -e een mislukte pip niet meer zien!
  ~/venvs/$APP/bin/python -m pip install --disable-pip-version-check -r "$APPS_DIR/$APP/requirements.txt"
done

echo ">> prep_venv.sh klaar"
