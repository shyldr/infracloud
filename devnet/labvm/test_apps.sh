#!/usr/bin/env bash
# =====================================================================
# test_apps.sh <host> [poort_app] [poort_login] — end-to-end test van beide apps
# Waar : LABVM, of elke client met bash + curl
# Start: bash labvm/test_apps.sh 10.123.0.254                 (rechtstreeks naar de server)
#        bash labvm/test_apps.sh <router-extern-IP> 50505 50506  (extern via Static PAT)
# Test : flask_app (HTTP 200 + versienummer), flask_app_login (200),
#        signup v2 + geldige login (200) + ongeldige login (401)
# Geen set -e: we willen ALLE tests zien, ook als er één faalt. Exitcode = aantal fouten.
# =====================================================================
HOST="${1:?Gebruik: bash test_apps.sh <host> [poort_app] [poort_login]}"
P_APP="${2:-5050}"
P_LOGIN="${3:-5051}"
FOUT=0

test_ok() {   # test_ok "omschrijving" "verwacht" "werkelijk"
  if [ "$2" = "$3" ]; then echo "OK      $1 (verwacht $2, kreeg $3)"
  else echo "NIET OK $1 (verwacht $2, kreeg $3)"; FOUT=$((FOUT+1)); fi
}

CODE=$(curl -s -o /dev/null -w '%{http_code}' --max-time 15 "http://$HOST:$P_APP/")
test_ok "flask_app       http://$HOST:$P_APP/" 200 "$CODE"
VERSIE=$(curl -s --max-time 15 "http://$HOST:$P_APP/" | grep -o 'Versie [0-9]*')
echo "        startpagina toont: ${VERSIE:-geen versie gevonden}"

CODE=$(curl -s -o /dev/null -w '%{http_code}' --max-time 15 "http://$HOST:$P_LOGIN/")
test_ok "flask_app_login http://$HOST:$P_LOGIN/" 200 "$CODE"

U="test$RANDOM"
CODE=$(curl -s -o /dev/null -w '%{http_code}' --max-time 15 -F "username=$U" -F "password=Geheim123" "http://$HOST:$P_LOGIN/signup/v2")
test_ok "signup v2 ($U)" 200 "$CODE"
CODE=$(curl -s -o /dev/null -w '%{http_code}' --max-time 15 -F "username=$U" -F "password=Geheim123" "http://$HOST:$P_LOGIN/login/v2")
test_ok "login v2 GELDIG wachtwoord" 200 "$CODE"
CODE=$(curl -s -o /dev/null -w '%{http_code}' --max-time 15 -F "username=$U" -F "password=FOUT" "http://$HOST:$P_LOGIN/login/v2")
test_ok "login v2 ONGELDIG wachtwoord" 401 "$CODE"

echo "Resultaat: $FOUT fout(en)"
exit $FOUT
