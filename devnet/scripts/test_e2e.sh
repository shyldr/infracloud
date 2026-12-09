#!/usr/bin/env bash
# End-to-end test: voer uit vanaf een client (LABVM / andere host in CML).
# Gebruik:  bash test_e2e.sh <host> [poort_flask_app] [poort_flask_app_login]
#   intern:  bash test_e2e.sh 10.123.0.254            (5050 / 5555)
#   extern:  bash test_e2e.sh 10.10.20.1 50505 5555  (Static PAT op router-1)
set -uo pipefail
HOST="${1:?Geef het IP-adres van de server op}"
APP="http://$HOST:${2:-5050}"
LOGIN="https://$HOST:${3:-5555}"
C="curl -sk --max-time 10"
PASS=0; FAIL=0
check() { if eval "$2" >/dev/null 2>&1; then echo "OK   - $1"; PASS=$((PASS+1)); else echo "FAIL - $1"; FAIL=$((FAIL+1)); fi; }

# flask_app
check "flask_app bereikbaar ($APP)"       "$C -f $APP/health"
check "flask_app: datum/tijd + weer"      "$C $APP/ | grep -q 'Weerbericht'"
check "flask_app: landkaart"              "$C $APP/map | grep -q 'leaflet'"

# flask_app_login - API v1/v2
check "flask_app_login bereikbaar ($LOGIN)" "$C -f $LOGIN/health"
U="e2e$RANDOM"
check "signup v1"           "$C -F username=$U -F password=Geheim123 $LOGIN/signup/v1 | grep -q successful"
check "login v1"            "$C -F username=$U -F password=Geheim123 $LOGIN/login/v1  | grep -q successful"
check "signup v2"           "$C -F username=$U -F password=Geheim123 $LOGIN/signup/v2 | grep -q successful"
check "login v2"            "$C -F username=$U -F password=Geheim123 $LOGIN/login/v2  | grep -q successful"
check "login v2 fout pw"    "$C -F username=$U -F password=fout      $LOGIN/login/v2  | grep -q Invalid"

# flask_app_login - webformulieren met sessie
JAR=$(mktemp); W="web$RANDOM"
check "web signup"    "$C -c $JAR -b $JAR -L -d 'username=$W&password=Geheim123!&confirm=Geheim123!' $LOGIN/signup | grep -q 'Account aangemaakt'"
check "web login + account (num_logins)" "$C -c $JAR -b $JAR -L -d 'username=$W&password=Geheim123!' $LOGIN/login | grep -q 'num_logins'"
check "wachtwoord wijzigen" "$C -c $JAR -b $JAR -L -d 'old_password=Geheim123!&new_password=Nieuw12345&confirm=Nieuw12345' $LOGIN/password | grep -q 'Wachtwoord gewijzigd'"
J2=$(mktemp); check "account zonder login geweigerd" "$C -c $J2 -b $J2 -L $LOGIN/account | grep -q 'Log eerst in'"; rm -f "$J2"
rm -f "$JAR"

echo "Resultaat: $PASS geslaagd, $FAIL mislukt"
[ "$FAIL" -eq 0 ]
