#!/usr/bin/env bash
# =====================================================================
# show_db.sh — toont de gebruikers in de login-database (venv én Docker)
# Waar : LABVM (leest via SSH de database op de CML-server)
# Start: bash labvm/show_db.sh
# Wat  : - venv  : ~/flask_data/login/users.db op de server
#        - Docker: /app/data/users.db in de container (= named volume flask_login_data)
#        De python:3.12-slim image heeft geen "sqlite3"-programma, maar Python heeft
#        de module sqlite3 ingebouwd. We sturen daarom een klein Python-script via
#        SSH naar "python3 -" (het streepje = lees het script van stdin).
#        Van de wachtwoord-hash tonen we alleen de eerste 12 tekens.
# =====================================================================
set -e

source "$(dirname "$0")/config.sh"

# Klein Python-programma dat de database leest (wordt naar de server gestuurd)
PY='
import os, sqlite3, sys
db = sys.argv[1]
if not os.path.exists(db):
    print("   (database bestaat (nog) niet:", db, ")")
    sys.exit(0)
con = sqlite3.connect(db)
rows = con.execute("SELECT USERNAME, ACCOUNT_CREATED, LAST_LOGIN, NUM_LOGINS, HASH FROM USER_HASH").fetchall()
print(f"   Tabel USER_HASH (v2 + webapp, wachtwoord als salted hash): {len(rows)} gebruiker(s)")
for user, created, last, n, h in rows:
    last = last or "-"
    print(f"   - {user:<14} aangemaakt {created}  laatste login {last:<19}  logins {n:<3} hash {h[:12]}...")
plain = con.execute("SELECT USERNAME FROM USER_PLAIN").fetchall()
print(f"   Tabel USER_PLAIN (v1, wachtwoord in KLARE TEKST = onveilig, wachtwoord niet getoond): {len(plain)} gebruiker(s)")
for (user,) in plain:
    print(f"   - {user}")
'

titel "venv-database: ~/flask_data/login/users.db op $SERVER_IP"
op_server "python3 - ~/flask_data/login/users.db" <<< "$PY"

titel "Docker-database: $CT_LOGIN:/app/data/users.db (volume $VOLUME)"
if op_server "sudo docker ps --format '{{.Names}}' | grep -qx $CT_LOGIN"; then
  # docker exec -i: stdin doorgeven aan python3 in de container
  op_server "sudo docker exec -i $CT_LOGIN python3 - /app/data/users.db" <<< "$PY"
else
  echo "   container $CT_LOGIN draait niet"
fi
