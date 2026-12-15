# Testresultaten

## Hoe is er getest?

Claude Code draaide **niet** op jouw LABVM en kon de CML-server (10.123.0.254) en de router niet bereiken.
Daarom is een **gesimuleerde server** gebouwd in een Ubuntu 24.04-container:

| Echt lab | Testomgeving |
|---|---|
| LABVM | gebruiker `root` in de container |
| CML-server `cisco@10.123.0.254` | gebruiker `cisco` op dezelfde machine, SSH via `cisco@127.0.0.1` (`SERVER_IP=127.0.0.1`) |
| GitHub `main` | de echte GitHub-repo, branch `claude/cool-faraday-luhza4` (`BRANCH=...`) |
| `systemctl enable --now docker` | container heeft geen systemd: vervangen door een script dat alleen een melding toont |
| internet via router | internet via een proxy: daarom `DOCKER_BUILD_OPTS="--network host --build-arg HTTPS_PROXY=..."` (in het lab **leeg** laten) |

De scripts zelf zijn **niet** aangepast voor de test: alleen de variabelen uit `labvm/config.sh` zijn overschreven.
Tests met de router, de Alpine-client en een externe client moet je **zelf** doen (zie onderaan, status "ZELF").

Legende: **OK** = geslaagd · **NIET OK** = mislukt · **ZELF** = kon Claude niet testen, jij voert het uit.

## 1. Apps lokaal (LABVM)

| # | Test | Commando | Verwacht | Werkelijk | Status |
|---|---|---|---|---|---|
| 1.1 | flask_app in venv | `python3 -m venv ...; pip install -r requirements.txt; python -u flask_app.py` + `curl -s localhost:5050 \| grep Versie` | `Versie 1` | `Versie 1` | OK |
| 1.2 | login-app in venv | idem, `curl -o /dev/null -w '%{http_code}' localhost:5051/` | 200 | 200 | OK |
| 1.3 | geldige login | `curl -F username=jan -F password=Geheim123 localhost:5051/login/v2` | `V2 login successful`, 200 | idem, 200 | OK |
| 1.4 | ongeldige login | `curl -F username=jan -F password=fout localhost:5051/login/v2` | `Invalid username or password`, 401 | idem, 401 | OK |
| 1.5 | DATABASE_PATH | `DATABASE_PATH=.../data/users.db`, daarna `ls data` | `users.db` aangemaakt (map ook) | `users.db` | OK |
| 1.6 | Docker-build lokaal | `docker build -t flask-app-image .` | image gebouwd | gebouwd | OK |

## 2. Deployment venv (`labvm/deploy_venv.sh`)

| # | Test | Commando | Verwacht | Werkelijk | Status |
|---|---|---|---|---|---|
| 2.1 | SSH zonder wachtwoord | `bash labvm/setup_ssh.sh` | "SSH zonder wachtwoord werkt al", "sudo zonder wachtwoord: OK" | idem | OK |
| 2.2 | eerste deployment | `bash labvm/deploy_venv.sh` | git clone, venvs, pip, apps gestart, HTTP 200 | **1ste poging: stopte met "Address already in use" (poort 5050 bezet door een eerder testproces)**. `set -e` + controle in `start_venv.sh` deden hun werk. Na het stoppen van dat proces: OK | OK |
| 2.3 | tweede + derde uitvoering | `bash labvm/deploy_venv.sh` (2x) | geen fouten, "git pull", "bestaat al", "Requirement already satisfied" | exit 0, 24x "Requirement already satisfied" | OK |
| 2.4 | commit vergelijken | (in het script) `git rev-parse HEAD` vs `git ls-remote` | GELIJK | `209c722… = 209c722…` => GELIJK | OK |
| 2.5 | poorten | `ss -lntp` | python luistert op 5050 en 5051 | `0.0.0.0:5050 python pid=3514`, `0.0.0.0:5051 python pid=3536` | OK |
| 2.6 | één app stoppen | `ssh cisco@SERVER 'bash ~/infracloud/devnet/server/stop_venv.sh flask_app'` | flask_app 000, login 200 | flask_app 000, login 200 | OK |
| 2.7 | opnieuw starten | `... server/start_venv.sh flask_app` | 200 | 200 | OK |
| 2.8 | venv na Docker | `deploy_venv.sh` terwijl containers draaien | containers gestopt ("poortconflict"), venv-apps starten | idem, HTTP 200 | OK |
| 2.9 | poort al bezet | `start_venv.sh` als poort bezet is | duidelijke fout + wie luistert er | "FOUT: poort 5050 is al in gebruik" + `ss`-regel | OK |

## 3. Deployment Docker (`labvm/deploy_docker.sh`)

| # | Test | Commando | Verwacht | Werkelijk | Status |
|---|---|---|---|---|---|
| 3.1 | eerste deployment | `bash labvm/deploy_docker.sh` | images gebouwd, 2 containers Up, HTTP 200 | exit 0, 16 s | OK |
| 3.2 | tweede uitvoering | `bash labvm/deploy_docker.sh` | geen fout; "container ... stoppen en verwijderen"; build `CACHED` | exit 0, 11 s | OK |
| 3.3 | docker ps / port | (in het script) | `0.0.0.0:5050->5050/tcp`, `0.0.0.0:5051->5051/tcp` | idem | OK |
| 3.4 | build-cache bij codewijziging | Versie 1 → 2, opnieuw bouwen | alleen `COPY . .` opnieuw, pip-laag `CACHED` | `[4/5] RUN pip install` CACHED, `[5/5] COPY . .` opnieuw | OK |
| 3.5 | Docker Hub-limiet | (toevallig gebeurd) | script stopt vóór het containers verwijdert | `429 Too Many Requests` → script stopte bij stap 3 (`set -e`). Daarna vangnet toegevoegd (klassieke builder) | OK (verbeterd) |
| 3.6 | container stoppen | `sudo docker stop flask-app` | snel, exitcode 0 | eerst 10 s + exit 137 → `STOPSIGNAL SIGINT` toegevoegd → **0,25 s, Exited (0)** | OK (verbeterd) |
| 3.7 | één container stoppen, andere werkt | `sudo docker stop flask-app; curl localhost:5051` | login 200 | 200 | OK |
| 3.8 | poortconflict zichtbaar | `sudo docker start flask-app` terwijl venv-app op 5050 draait | fout | `failed to bind host port 0.0.0.0:5050/tcp: address already in use` | OK (verwachte fout) |
| 3.9 | status.sh | `bash labvm/status.sh` | 6 blokken, niets crasht | alles getoond, venv 3 en Docker 3 gebruikers | OK |

## 4. Persistentie (login-database)

| # | Test | Commando | Verwacht | Werkelijk | Status |
|---|---|---|---|---|---|
| 4.1 | venv: account overleeft deployment | `curl -F username=demo -F password=Demo12345 http://SERVER:5051/signup/v2`; `deploy_venv.sh`; login v2 | 200 | 200 | OK |
| 4.2 | Docker: account overleeft deployment | idem met `deploy_docker.sh` | 200 | 200 | OK |
| 4.3 | `docker rm` | `sudo docker rm -f flask-app-login`; `deploy_docker.sh`; login demo | 200 (volume blijft) | `docker volume ls` toont nog `flask_login_data`; login 200 | OK |
| 4.4 | backup vóór volumetest | `sudo docker cp flask-app-login:/app/data/users.db ~/flask_backups/users_VOOR_VOLUMETEST.db` | bestand bestaat | 20480 bytes | OK |
| 4.5 | `docker volume rm` | `sudo docker rm -f flask-app-login; sudo docker volume rm flask_login_data`; `deploy_docker.sh`; login demo | 401 (data weg) | 401 | OK |
| 4.6 | backup terugzetten | `sudo docker cp ~/flask_backups/users_VOOR_VOLUMETEST.db flask-app-login:/app/data/users.db; sudo docker restart flask-app-login` | login demo 200 | 200 | OK |
| 4.7 | volume inspect | `sudo docker volume inspect flask_login_data` | Mountpoint `/var/lib/docker/volumes/flask_login_data/_data` | idem | OK |
| 4.8 | show_db.sh | `bash labvm/show_db.sh` | gebruikers + verkorte hash | `demo … hash 3e83e8629648...` | OK |
| 4.9 | automatische backup | 2de `deploy_docker.sh` | `backup: ~/flask_backups/users_docker_<datum>.db` | idem | OK |

## 5. Update via GitHub

| # | Test | Commando | Verwacht | Werkelijk | Status |
|---|---|---|---|---|---|
| 5.1 | Versie 2 uitrollen | `VERSIE = "Versie 2"`, `git commit -am ...`, `git push`, `bash labvm/deploy_docker.sh` | startpagina "Versie 2", commit GELIJK | "Versie 2", `9e154ba` = GitHub | OK |
| 5.2 | login blijft werken | `test_apps.sh` + login demo | 0 fouten, 200 | 0 fouten, 200 | OK |
| 5.3 | terug naar Versie 1 | (zodat jij de demo zelf kan doen) | Versie 1 | Versie 1 | OK |

## 6. Scripts en set -e

| # | Test | Commando | Verwacht | Werkelijk | Status |
|---|---|---|---|---|---|
| 6.1 | set -e | `bash -c 'set -e; false; echo "dit zie je niet"'; echo $?` | geen tekst, exitcode 1 | geen tekst, 1 | OK |
| 6.2 | prep_venv.sh 2de keer | `bash ~/infracloud/devnet/server/prep_venv.sh` | geen fout | OK | OK |
| 6.3 | prep_docker.sh 2de keer | `bash /tmp/prep_docker.sh` | geen fout | OK | OK |
| 6.4 | syntax alle scripts | `for f in labvm/*.sh server/*.sh; do bash -n $f; done` | geen meldingen | geen | OK |

## 7. ZELF te doen in het echte lab

Vervang `<EXTERN_IP>` door het IP van Ethernet0/0 (`show ip interface brief` op router-1).

| # | Test | Waar | Commando | Verwacht | Werkelijk | Status |
|---|---|---|---|---|---|---|
| 7.1 | SSH-sleutel | LABVM | `bash labvm/setup_ssh.sh` (typ 1x het wachtwoord) | "sudo zonder wachtwoord: OK" | | ZELF |
| 7.2 | server heeft internet | server | `ping -c 3 8.8.8.8; curl -I https://github.com` | 0% loss, `HTTP/2 200` | | ZELF |
| 7.3 | router NAT/PAT | router-1 | commando's uit `router/router-1_nat.txt` | `show ip nat translations` toont 2 static regels | | ZELF |
| 7.4 | deploy venv | LABVM | `bash labvm/deploy_venv.sh` (2x) | exit 0, GELIJK | | ZELF |
| 7.5 | deploy Docker | LABVM | `bash labvm/deploy_docker.sh` (2x) | exit 0, 2 containers Up | | ZELF |
| 7.6 | intern: server zelf | server | `curl -s localhost:5050 \| grep Versie; curl -s -o /dev/null -w '%{http_code}\n' localhost:5051` | `Versie 1`, `200` | | ZELF |
| 7.7 | intern: Alpine | Alpine | `wget -qO- http://10.123.0.254:5050 \| grep Versie` en `wget -qO- http://10.123.0.254:5051 \| grep -i login` | `Versie 1`, `flask_app_login` | | ZELF |
| 7.8 | intern: Alpine lynx | Alpine | `apk add lynx curl; lynx http://10.123.0.254:5050` | pagina met Versie | | ZELF |
| 7.9 | extern | LABVM of laptop | `bash labvm/test_apps.sh <EXTERN_IP> 50505 50506` | 0 fouten | | ZELF |
| 7.10 | extern in browser | laptop/gsm | `http://<EXTERN_IP>:50505` en `:50506/signup` | pagina's laden | | ZELF |
| 7.11 | NAT-vertaling zien | router-1 | na 7.9: `show ip nat translations` | regels met `10.123.0.254:5050` en een extern client-IP | | ZELF |
| 7.12 | Versie 2 extern | LABVM | wijzig VERSIE, commit, push, `deploy_docker.sh`, `curl -s http://<EXTERN_IP>:50505 \| grep Versie` | `Versie 2` | | ZELF |

Plak de output van 7.3 en 7.11 in de chat: Claude controleert ze.
