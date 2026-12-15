# UITLEG — alles wat je morgen moet kunnen tonen en vertellen

Afkortingen in de commando's:
- **LABVM**: je eigen werk-VM, map `~/infracloud/devnet` (de kopie van de GitHub-repo).
- **server**: de CML Linux-server `cisco@10.123.0.254`. Op de server staat de repo in `~/infracloud`, de apps in `~/infracloud/devnet`.
- **router**: router-1 in CML. `<EXTERN_IP>` = IP-adres van Ethernet0/0 (zie `show ip interface brief`).
- `ssh cisco@10.123.0.254 '…'` voert één commando op de server uit vanaf LABVM. Je mag ook gewoon eerst `ssh cisco@10.123.0.254` doen en dan typen.

---

## 1. Het hele project in 10 zinnen

1. Ik heb twee Flask-webapps: `flask_app` (datum, kaart, weer en een versienummer) en `flask_app_login` (accounts aanmaken en inloggen met een SQLite-database).
2. De code staat publiek op GitHub, zodat elke server ze kan ophalen met `git clone` en bijwerken met `git pull`.
3. Vanaf de LABVM start ik één script; dat logt via SSH met een sleutel (zonder wachtwoord) in op de CML-server en doet daar alles.
4. In deel 1 maakt `prep_venv.sh` per app een Python virtual environment met de juiste pakketten, en starten de apps op de achtergrond met `nohup` (PID in `app.pid`, log in `app.log`).
5. In deel 2 bouwt de server met een Dockerfile per app een image, en start daaruit een container met `docker run -d --restart unless-stopped -p`.
6. Beide apps luisteren op `0.0.0.0` (alle netwerkkaarten), `flask_app` op poort 5050 en `flask_app_login` op 5051.
7. De router doet PAT (overload) zodat de server internet heeft, en Static PAT zodat externe clients de apps bereiken op `<EXTERN_IP>:50505` en `:50506`.
8. De login-database staat buiten de code: bij venv in `~/flask_data/login/users.db`, bij Docker in het named volume `flask_login_data`, zodat accounts een nieuwe deployment overleven.
9. Geheimen (`SECRET_KEY`) staan in `~/flask_data/secret.env` op de server en nooit in git; `.gitignore` en `.dockerignore` houden data, venvs, logs en geheimen buiten git en buiten het image.
10. Alle scripts gebruiken `set -e` (stop bij de eerste fout), mogen meerdere keren draaien zonder fout, en `status.sh` toont alles in één oogopslag.

---

## 2. Het netwerkpad (ASCII-schema)

```
                       BUITENWERELD                         |                 CML-INTERN NETWERK 10.123.0.0/24
                                                            |
 externe client                                             |
 (laptop/gsm/LABVM)                                         |
   bron: <client-IP>:<random poort>                         |
   doel: <EXTERN_IP>:50505                                  |
        |                                                   |
        v                                                   |
 +-------------------------- router-1 -------------------------+
 | Eth0/0  "ip nat outside"     <EXTERN_IP>                    |
 |   Static PAT:                                               |
 |   ip nat inside source static tcp 10.123.0.254 5050        |
 |                    interface Ethernet0/0 50505              |
 |   => doel wordt 10.123.0.254:5050                           |
 | Eth0/1  "ip nat inside"      10.123.0.1 (gateway server)    |
 +-------------------------------------------------------------+
        |
        v   (switch)
 +--------------------- Linux-server 10.123.0.254 ---------------------+
 |  poort 5050 op de server                                            |
 |  Docker "-p 5050:5050": iptables-regel (DNAT) / docker-proxy        |
 |  => doel wordt 172.17.0.x:5050 op de bridge docker0                 |
 |        |                                                            |
 |        v                                                            |
 |  +---------------- container flask-app ----------------+            |
 |  |  eigen IP 172.17.0.x, eigen netwerk-namespace       |            |
 |  |  Flask luistert op 0.0.0.0:5050  =>  antwoord HTML  |            |
 |  +-----------------------------------------------------+            |
 +---------------------------------------------------------------------+

 Login-app: identiek, maar <EXTERN_IP>:50506 -> 10.123.0.254:5051 -> container:5051
 Venv-versie: dezelfde weg tot 10.123.0.254:5050, maar daar luistert meteen het Python-proces (geen Docker-stap).
 Het antwoord gaat dezelfde weg terug; de router zet 10.123.0.254:5050 terug om naar <EXTERN_IP>:50505.
```

**Waarom 0.0.0.0 en niet 127.0.0.1?** `127.0.0.1` is "alleen ikzelf" (loopback). Een app op 127.0.0.1 is enkel bereikbaar vanop dezelfde machine. In een container is het nog strenger: 127.0.0.1 is de loopback **van de container zelf**; het verkeer dat Docker via `-p` binnenstuurt, komt binnen op het IP van de container (172.17.0.x) en vindt dan niemand. `0.0.0.0` betekent "luister op alle netwerkkaarten", dus ook op 10.123.0.254 en 172.17.0.x.

---

## 3. Elk script, blok per blok

### `labvm/config.sh` (LABVM, wordt ingelezen met `source`)
- **Variabelen**: `SERVER_IP=10.123.0.254`, `SERVER_USER=cisco`, `REPO_URL`, `BRANCH=main`, `REPO_DIR=infracloud`, poorten 5050/5051 en extern 50505/50506, namen van images/containers/volume. `${VAR:-standaard}` = neem de bestaande waarde, anders de standaard. Zo kan je bv. `SERVER_IP=10.123.0.10 bash labvm/deploy_docker.sh` doen.
- **SSH_OPTS**: `BatchMode=yes` (nooit om een wachtwoord vragen, anders hangt een script), `StrictHostKeyChecking=accept-new` (de eerste keer de serversleutel aanvaarden), `ConnectTimeout=5`.
- **op_server**: functie = `ssh $SSH_OPTS cisco@10.123.0.254 "commando"`.
- **titel**: drukt een duidelijke kop af.
- **haal_code**: installeert git als het ontbreekt; als `~/infracloud/.git` bestaat → `git fetch` + `git checkout` + `git pull --ff-only` (alleen "vooruitspoelen", nooit iets mengen), anders `git clone -b main …`.
- **controleer_ssh**: stopt meteen met uitleg als SSH of `sudo -n true` (sudo zonder wachtwoord) niet werkt.

### `labvm/setup_ssh.sh` (LABVM, eenmalig)
1. `ssh-keygen -t ed25519 -N "" -f ~/.ssh/id_ed25519` → sleutelpaar (privé blijft op LABVM, publiek gaat naar de server). Overgeslagen als het al bestaat.
2. `ssh-copy-id` → zet de publieke sleutel in `~/.ssh/authorized_keys` van cisco op de server (hier typ je **1x** het wachtwoord).
3. sudo zonder wachtwoord: schrijft `cisco ALL=(ALL) NOPASSWD:ALL` in `/etc/sudoers.d/cisco-nopasswd` (alleen als `sudo -n true` faalt). Nodig omdat een script via SSH geen wachtwoord kan typen.
4. Controle: `whoami`, `hostname`, `sudo -n true`.

### `server/prep_venv.sh` (server)
1. Voor `git python3 python3-pip python3-venv curl`: `dpkg -s PAKKET` controleert of het geïnstalleerd is. Alleen de ontbrekende worden met `sudo apt-get install -y` geïnstalleerd.
2. `mkdir -p ~/venvs ~/flask_data/login ~/flask_backups` (`-p`: geen fout als de map al bestaat).
3. `~/flask_data/secret.env` met `SECRET_KEY=<64 willekeurige hex-tekens>` als het nog niet bestaat, `chmod 600` (alleen cisco mag lezen). Niet overschrijven, anders zijn alle sessies ongeldig.
4. Per app: `python3 -m venv ~/venvs/<app>` alleen als `~/venvs/<app>/bin/python` nog niet bestaat.
5. `~/venvs/<app>/bin/python -m pip install -r requirements.txt` → installeert in **die** venv.

**Tweede uitvoering**: pakketten "al geïnstalleerd", mappen bestaan al (mkdir -p zegt niets), venv "wordt hergebruikt", pip zegt `Requirement already satisfied` en downloadt niets. Er gaat dus niets verloren en er komt geen fout.

### `server/start_venv.sh <app>` (server)
1. Bepaalt de poort (5050/5051) en gaat naar de app-map.
2. Draait de app al (`kill -0 $(cat app.pid)` lukt)? → melding, klaar (geen dubbel proces).
3. Is de poort al bezet (`ss -lnt`)? → fout + `sudo ss -lntp` toont wie er luistert.
4. Login-app: `export DATABASE_PATH=~/flask_data/login/users.db` en `source ~/flask_data/secret.env` (met `set -a` worden alle variabelen ge-exporteerd).
5. `nohup ~/venvs/<app>/bin/python -u <app>.py > app.log 2>&1 < /dev/null &` en `echo $! > app.pid`.
   - `nohup`: negeert het "ophangsignaal" (SIGHUP) als de SSH-sessie sluit.
   - `-u`: geen buffer, logregels komen meteen in app.log.
   - `> app.log`: standaard output (kanaal 1) naar het bestand; `2>&1`: foutmeldingen (kanaal 2) naar dezelfde plaats als kanaal 1.
   - `< /dev/null`: de app leest niets van SSH, zodat SSH meteen kan afsluiten.
   - `&`: op de achtergrond; `$!` = PID van het laatst gestarte achtergrondproces.
6. Na 2 s controle: leeft het proces nog? Zo niet: laatste 20 logregels tonen en fout (exit 1).

### `server/stop_venv.sh <app>` (server)
Leest `app.pid`; als dat proces leeft → `kill` (SIGTERM = vriendelijk vragen om te stoppen), maximaal 5 s wachten, eventueel `kill -9`. Verwijdert `app.pid`. Draait de app niet → melding, geen fout. Stopt alleen die ene app, de andere blijft draaien.

### `labvm/deploy_venv.sh` (LABVM)
| Stap | Waar draait het? | Wat |
|---|---|---|
| 0 | LABVM → server | `controleer_ssh` |
| 1 | server | `git clone` (eerste keer) of `git pull` |
| 2 | server | `bash ~/infracloud/devnet/server/prep_venv.sh` |
| 3 | server | backup `users.db` naar `~/flask_backups/users_venv_<datum>.db` |
| 4 | server | containers `flask-app` en `flask-app-login` stoppen als ze draaien (zelfde poort), daarna `stop_venv.sh` voor beide apps |
| 5 | server | `start_venv.sh flask_app` en `start_venv.sh flask_app_login` |
| 6 | server + LABVM | `ss -lntp`, `curl` op de server (localhost) en vanaf LABVM, `Versie` tonen, `git rev-parse HEAD` (server) vergelijken met `git ls-remote` (LABVM vraagt GitHub) |

Lokaal op LABVM draaien alleen: `ssh`, `scp`, `git ls-remote` en `curl` naar de server.

### `server/prep_docker.sh` (server, via scp naar /tmp)
1. Mappen + `secret.env` (zoals hierboven).
2. git installeren als het ontbreekt.
3. `command -v docker` → bestaat Docker? Zo niet: `sudo apt-get install -y docker.io`.
4. `sudo systemctl enable --now docker` → service nu starten **en** bij elke boot.
5. `sudo docker info` (praat de client met de daemon?) en `sudo docker run --rm hello-world` (kan Docker een image halen en een container draaien? `--rm` = daarna opruimen).

Waarom via `scp`? Het moet draaien **vóór** de clone, dus het staat nog niet op de server. LABVM stuurt zijn eigen kopie mee.

### `labvm/deploy_docker.sh` (LABVM)
| Stap | Wat |
|---|---|
| 0 | `controleer_ssh` |
| 1 | `scp server/prep_docker.sh` → `/tmp`, uitvoeren |
| 2 | `haal_code` (clone of pull) |
| 3 | `sudo docker build -t flask-app-image .` en `-t flask-app-login-image .` in de app-mappen. Vangnet: lukt het niet (bv. Docker Hub `429 Too Many Requests`), dan opnieuw met `DOCKER_BUILDKIT=0` (klassieke builder, gebruikt het lokale basis-image). |
| 4 | venv-apps stoppen (`stop_venv.sh`) want zelfde poorten |
| 5 | backup van de DB uit de container (`docker cp`) + bestaande containers `docker stop` + `docker rm`, **alleen als ze bestaan** (`docker ps -a --format '{{.Names}}' \| grep -qx naam`) |
| 6 | `docker run -d --restart unless-stopped --name flask-app -p 5050:5050 flask-app-image` en voor login extra `-v flask_login_data:/app/data -e DATABASE_PATH=/app/data/users.db --env-file ~/flask_data/secret.env` |
| 7 | `docker ps`, `docker port`, `docker volume ls`, curl, commit vergelijken |

Omdat stap 3 vóór stap 5 komt, blijven de oude containers draaien als de build mislukt (`set -e` stopt dan het script).

### `labvm/status.sh`, `labvm/show_db.sh`, `labvm/test_apps.sh`
- **status.sh** (geen `set -e`, want een overzicht moet alles tonen): 1) commit server vs GitHub, 2) `ps` + `sudo ss -lntp` + PID-bestanden, 3) `docker images`, `docker ps -a`, `docker port`, `docker volume ls`, 4) laatste 10 regels van `app.log` en `docker logs --tail 10`, 5) HTTP-statuscodes (000 = geen antwoord), 6) aantal gebruikers in beide databases.
- **show_db.sh**: stuurt een klein Python-programma naar `python3 -` (lees programma van stdin) op de server en naar `docker exec -i flask-app-login python3 -` in de container. De slim-image heeft geen `sqlite3`-programma, wel de Python-module `sqlite3`. Toont gebruikers, aanmaakdatum, laatste login, aantal logins en de **eerste 12 tekens** van de hash.
- **test_apps.sh <host> [poort_app] [poort_login]**: HTTP 200 voor beide apps, versie tonen, nieuwe testgebruiker, geldige login (200) en ongeldige login (401). Exitcode = aantal fouten.

**Wat is een hash?** Een wiskundige "vingerafdruk" van het wachtwoord: van wachtwoord naar hash is makkelijk, terug is (praktisch) onmogelijk. Bij inloggen hash je het ingetypte wachtwoord opnieuw (met dezelfde salt) en vergelijk je de hashes. Een **salt** is een willekeurige waarde per gebruiker, zodat twee gelijke wachtwoorden een andere hash krijgen (rainbow tables werken niet). PBKDF2 met 200 000 rondes maakt raden traag. Wachtwoorden in klare tekst (v1-tabel `USER_PLAIN`) zijn bij een datalek meteen bruikbaar — daarom is v1 "onveilig, educatief".

---

## 4. De Dockerfiles, regel per regel

| Regel | Wanneer? | Betekenis |
|---|---|---|
| `FROM python:3.12-slim` | build | basis-image: Debian slim met Python 3.12 |
| `WORKDIR /app` | build | werkmap in de container (wordt aangemaakt) |
| `COPY requirements.txt .` | build | alleen de lijst met pakketten kopiëren |
| `RUN pip install --no-cache-dir -r requirements.txt` | build | pakketten installeren in het image; `--no-cache-dir` = kleiner image |
| `COPY . .` | build | de rest van de code (min `.dockerignore`) |
| `ENV PYTHONUNBUFFERED=1` | build (geldt bij start) | logregels meteen in `docker logs` |
| `ENV DATABASE_PATH=/app/data/users.db` | idem, alleen login | waar de database komt (in het volume) |
| `EXPOSE 5050` / `5051` | documentatie | zegt "deze app luistert op 5050" — opent niets |
| `STOPSIGNAL SIGINT` | bij `docker stop` | stuur Ctrl+C i.p.v. SIGTERM: Python als PID 1 negeert SIGTERM (dan na 10 s SIGKILL, exitcode 137). Met SIGINT: stop in 0,25 s, exitcode 0 |
| `CMD ["python", "flask_app.py"]` | start (`docker run`) | het commando van de container |

**Waarom eerst requirements, dan de code?** Elke instructie is een **laag** met een cache. Wijzig je alleen de code (Versie 2), dan zijn `COPY requirements.txt` en `RUN pip install` ongewijzigd → `CACHED`, alleen `COPY . .` wordt opnieuw gedaan. Getest: rebuild in enkele seconden i.p.v. alle pakketten opnieuw downloaden.

**Bouwen vs starten**: `docker build` voert FROM/WORKDIR/COPY/RUN/ENV uit en maakt een **image** (een sjabloon, read-only). `docker run` maakt van dat image een **container** (een draaiend proces met een schrijfbare laag bovenop) en voert `CMD` uit, met de opties `-p`, `-v`, `-e`, `--name`, `--restart`.

**EXPOSE versus -p**: EXPOSE is een notitie in het image (zie `docker inspect`). `-p 5050:5050` maakt echt een koppeling: poort 5050 op de **server** (links) → poort 5050 in de **container** (rechts). Zonder `-p` is de container niet bereikbaar van buiten de server, ook met EXPOSE. Met `-p 5052:5050` kan je een andere hostpoort kiezen.

**Verschil tussen de twee Dockerfiles**: alleen de poort (5050/5051), de bestandsnaam in CMD, en de extra `ENV DATABASE_PATH` bij de login-app. Tonen met `diff flask_app/Dockerfile flask_app_login/Dockerfile`.

**.gitignore vs .dockerignore**: `.gitignore` = wat **niet in git/GitHub** komt (geldt voor `git add`). `.dockerignore` = wat **niet naar de Docker-build** gaat (geldt voor `COPY . .`). Beide bevatten `*.db data/ venv/ .venv/ __pycache__/ *.log *.pid .env`. `.dockerignore` sluit ook `.git/`, `Dockerfile` en `.dockerignore` zelf uit. Waarom beide? Een bestand dat op de server staat maar niet in git (bv. een `users.db` of `app.log` in de app-map na een venv-run) zou anders via `COPY . .` in het image belanden.

---

## 5. venv versus container

| | Python venv | Docker-container |
|---|---|---|
| Wat wordt geïsoleerd? | alleen Python-pakketten | bestandssysteem, processen, netwerk, pakketten, Python zelf |
| Python-versie | die van de server | die van het image (3.12), los van de server |
| Systeembibliotheken | van de server | in het image |
| Netwerk | luistert rechtstreeks op de server | eigen IP (172.17.0.x), `-p` nodig |
| Starten | `nohup python -u app.py &` + PID-bestand | `docker run -d` |
| Herstart na crash/reboot | niet automatisch | `--restart unless-stopped` |
| Logs | `app.log` | `docker logs` |
| Data | map buiten de repo | named volume |
| Software op de server | git, python3, python3-venv, python3-pip | git, docker.io |
| Reproduceerbaar | deels (OS-afhankelijk) | ja: overal hetzelfde image |
| Opstarttijd / grootte | snel / klein | snel / ~200 MB per image |
| Zelfde poort tegelijk? | nee | nee (hostpoort moet uniek zijn) |

---

## 6. De 5 reflectievragen

**1. Verschil tussen een virtual environment en een container?**
Een venv is een map met een eigen set Python-pakketten; het gebruikt de Python, de bibliotheken, het netwerk en het bestandssysteem van de server. Een container is een geïsoleerd proces met een eigen bestandssysteem (uit het image), eigen processen en een eigen netwerk (Linux namespaces), begrensd met cgroups; alleen de kernel wordt gedeeld. Een venv werkt alleen voor Python, een container voor elke software.

**2. Welke voordelen biedt Docker voor een reproduceerbare deployment?**
Het image bevat alles (OS-laag, Python 3.12, pakketten met vaste versies, code), dus het draait overal hetzelfde. Het Dockerfile beschrijft de omgeving als code in git. De build-cache maakt nieuwe versies snel. Containers vervang je in één keer (stop/rm/run), `--restart unless-stopped` herstart automatisch, en named volumes scheiden data van code.

**3. Welke software moet op de Linux-server staan?**
venv: `git`, `python3`, `python3-venv`, `python3-pip` (+ `curl` om te testen); Flask komt in de venv. Docker: `git` en `docker.io` (Docker Engine); Python en Flask zitten in het image. Bij beide: `openssh-server` (voor SSH vanaf LABVM) en `sudo`.

**4. Hoe loopt het verkeer van een externe client tot de Flask-app in een container?**
Client → `<EXTERN_IP>:50505` → router-1 Eth0/0 (ip nat outside) → Static PAT vertaalt naar `10.123.0.254:5050` → via Eth0/1 en de switch naar de server → Docker-regel van `-p 5050:5050` stuurt door naar `172.17.0.x:5050` op docker0 → Flask in de container luistert op `0.0.0.0:5050`. Het antwoord gaat terug en de router vertaalt het bronadres terug naar `<EXTERN_IP>:50505`.

**5. Welke methode voor meerdere apps op meerdere servers?**
Docker: één keer een image bouwen (of in een registry zetten) en op elke server hetzelfde image draaien, met een script dat via SSH per server `deploy_docker.sh` uitvoert (bv. een lus over een lijst IP's). Bij veel servers gebruikt men in de praktijk een orchestrator (Kubernetes) of automatiseringstool (Ansible), maar het principe blijft: container-images + automatisering. venv is minder geschikt omdat elke server dan dezelfde OS- en Python-versie moet hebben.

---

## 7. De 31 evaluatievragen

Voor elke vraag: **(a)** commando's · **(b)** wat je ziet · **(c)** uitleg · **(d)** mogelijke bijvraag + antwoord.

### Linux en serverbeheer

**1. Start flask_app en flask_app_login manueel in LABVM. Hoe toon je aan dat beide werken (ook de login)?**
(a)
```bash
cd ~/infracloud/devnet/flask_app
python3 -m venv ~/venvs/flask_app && source ~/venvs/flask_app/bin/activate
python -m pip install -r requirements.txt
nohup python -u flask_app.py > app.log 2>&1 &
deactivate
cd ../flask_app_login
python3 -m venv ~/venvs/flask_app_login && source ~/venvs/flask_app_login/bin/activate
python -m pip install -r requirements.txt
DATABASE_PATH=~/flask_data/login/users.db SECRET_KEY=test nohup python -u flask_app_login.py > app.log 2>&1 &
deactivate
curl -s localhost:5050 | grep Versie
curl -s -o /dev/null -w '%{http_code}\n' localhost:5051/
curl -F username=jan -F password=Geheim123 localhost:5051/signup/v2
curl -F username=jan -F password=Geheim123 localhost:5051/login/v2
curl -F username=jan -F password=FOUT localhost:5051/login/v2
```
(b) `Versie 1`, `200`, `V2 signup successful`, `V2 login successful (secure)`, `Invalid username or password`. In de browser: `http://localhost:5050` en `http://localhost:5051/signup`.
(c) Elke app krijgt een eigen venv met zijn eigen pakketten. Met `&` draait de app op de achtergrond zodat je terminal vrij blijft. De login toon je met een geldige én een ongeldige login: verschillend antwoord (200 vs 401).
(d) *"Waarom werkt de app nog na `deactivate`?"* — `deactivate` verandert alleen het PATH van je shell; het lopende proces gebruikt al de Python uit de venv (`~/venvs/…/bin/python`).

**2. Welk proces luistert op de poort van elke app? Waar vind je de foutmeldingen?**
(a)
```bash
ssh cisco@10.123.0.254 'sudo ss -lntp | grep -E ":505[01] "'
ssh cisco@10.123.0.254 'cat ~/infracloud/devnet/flask_app/app.pid; ps -fp $(cat ~/infracloud/devnet/flask_app/app.pid)'
ssh cisco@10.123.0.254 'tail -n 20 ~/infracloud/devnet/flask_app/app.log'
ssh cisco@10.123.0.254 'sudo docker logs --tail 20 flask-app'          # bij Docker
```
(b) venv: `LISTEN 0.0.0.0:5050 users:(("python",pid=3514,…))`, dezelfde PID als in app.pid. Docker: `docker-proxy` luistert op 5050.
(c) `ss -lntp` = sockets: **l**isten, **n**umeriek, **t**cp, **p**roces. De PID verbindt de poort met het proces. Fouten staan in `app.log` (door `2>&1`) of in `docker logs`.
(d) *"Waarom sudo bij ss -p?"* — om de procesnaam van processen van andere gebruikers (bv. root's docker-proxy) te zien.

**3. Waar staat je script en welke rechten heeft het? Hoe uitvoeren zonder uitvoerrecht? `./script.sh` vs `bash script.sh`?**
(a)
```bash
cd ~/infracloud/devnet && pwd && ls -l labvm/ server/
chmod -x labvm/status.sh && ./labvm/status.sh       # Permission denied
bash labvm/status.sh                                 # werkt wel
chmod +x labvm/status.sh && ./labvm/status.sh        # werkt weer
```
(b) `-rwxr-xr-x 1 … deploy_docker.sh`; na `chmod -x`: `-rw-r--r--` en `Permission denied`.
(c) `rwx` = lezen/schrijven/uitvoeren voor eigenaar, groep, anderen. `./script.sh` vraagt de kernel het bestand uit te voeren: dat vereist het x-recht en de eerste regel `#!/usr/bin/env bash` (shebang) kiest de interpreter. `bash script.sh` start bash en laat het bestand **lezen**: alleen r-recht nodig.
(d) *"Wat doet `source config.sh` anders?"* — het script draait in de **huidige** shell, dus de variabelen en functies blijven daarna bestaan; `bash config.sh` zou een nieuwe shell starten en alles vergeten.

**4. Hoe maak je de poort van een venv-app vrij voor Docker zonder de andere app te onderbreken? Daarna beginsituatie herstellen.**
(a)
```bash
ssh cisco@10.123.0.254 'bash ~/infracloud/devnet/server/stop_venv.sh flask_app'
ssh cisco@10.123.0.254 'sudo docker run -d --name flask-app -p 5050:5050 flask-app-image'
curl -s http://10.123.0.254:5050 | grep Versie ; curl -s -o /dev/null -w '%{http_code}\n' http://10.123.0.254:5051/
# herstellen
ssh cisco@10.123.0.254 'sudo docker stop flask-app && sudo docker rm flask-app'
ssh cisco@10.123.0.254 'bash ~/infracloud/devnet/server/start_venv.sh flask_app'
```
(b) `flask_app gestopt`, container-ID, `Versie 1` (nu uit Docker), login blijft `200`; daarna `flask_app gestart met PID …`.
(c) Twee programma's kunnen niet op dezelfde poort luisteren. `stop_venv.sh` stopt via het PID-bestand alleen die ene app. Zonder stoppen geeft Docker: `failed to bind host port 0.0.0.0:5050/tcp: address already in use`.
(d) *"Kan het ook zonder te stoppen?"* — ja, met een andere hostpoort: `-p 5052:5050`.

**5. Genereer een HTTP-aanvraag en zoek die terug in de serverlog. Hoe komen foutmeldingen in hetzelfde bestand?**
(a)
```bash
curl -s http://10.123.0.254:5050/demo-test > /dev/null
ssh cisco@10.123.0.254 'grep demo-test ~/infracloud/devnet/flask_app/app.log'
ssh cisco@10.123.0.254 'sudo docker logs flask-app 2>&1 | grep demo-test'      # bij Docker
```
(b) `10.123.0.x - - [16/Dec/2026 09:12:03] "GET /demo-test HTTP/1.1" 404 -` → IP client, tijd, methode + pad, statuscode 404.
(c) `> app.log` stuurt kanaal 1 (stdout) naar het bestand, `2>&1` stuurt kanaal 2 (stderr) naar "waar 1 nu heen gaat". Flask schrijft zijn toegangslog en Python-fouten (traceback) naar stderr, dus zonder `2>&1` zouden die verloren gaan. Volgorde is belangrijk: `2>&1 > app.log` werkt niet.
(d) *"Live meekijken?"* — `tail -f app.log` of `sudo docker logs -f flask-app`.

### GitHub en Python venv

**6. Welke bestanden heeft iemand nodig om je apps op een nieuwe server te installeren?**
(a) Toon in de browser `https://github.com/shyldr/infracloud/tree/main/devnet`, of `git ls-files devnet | head -40`.
(b) `README.md`, `flask_app/flask_app.py`, `flask_app/templates/*.html`, `flask_app/static/style.css`, `requirements.txt`, `Dockerfile`, `.dockerignore` (idem voor flask_app_login), de scripts in `labvm/` en `server/`.
(c) Code + templates + static = de app; requirements.txt = welke pakketten (vaste versies); Dockerfile = hoe het image gebouwd wordt; README = hoe installeren. Niet nodig/niet in git: venv, database, logs, secret.env — die worden op de server gemaakt.
(d) *"Waarom vaste versies (flask==3.1.3)?"* — zodat elke installatie exact dezelfde code krijgt; een nieuwe Flask-versie kan iets breken.

**7. Code de eerste keer ophalen versus een bestaande kopie bijwerken. Toon welke commit op de server staat en vergelijk met GitHub.**
(a)
```bash
ssh cisco@10.123.0.254 'git -C ~/infracloud rev-parse HEAD; git -C ~/infracloud log -1 --oneline'
git ls-remote https://github.com/shyldr/infracloud.git refs/heads/main
```
(b) Twee keer dezelfde hash (40 tekens) → server is up-to-date. `deploy_*.sh` toont "=> GELIJK".
(c) `git clone` maakt de map en haalt de hele repo (eerste keer). `git pull` haalt alleen de nieuwe commits en past ze toe op de bestaande map. `haal_code` kiest automatisch: bestaat `~/infracloud/.git`? dan pull, anders clone. `git ls-remote` vraagt GitHub welke commit de branch heeft, zonder iets te downloaden.
(d) *"Wat als iemand op de server een bestand wijzigde?"* — `git pull --ff-only` weigert en `set -e` stopt het script; oplossen met `git -C ~/infracloud status` en `git checkout -- <bestand>`.

**8. Maak een venv. Hoe bewijs je dat je de juiste Python gebruikt?**
(a)
```bash
python3 -m venv /tmp/testvenv
which python3 ; source /tmp/testvenv/bin/activate
which python ; python -c "import sys; print(sys.executable); print(sys.prefix)"
deactivate ; which python3
```
(b) Vóór: `/usr/bin/python3`. Na activate: `/tmp/testvenv/bin/python`, `sys.prefix` = `/tmp/testvenv`. Na deactivate weer `/usr/bin/python3`.
(c) `activate` zet de `bin`-map van de venv vooraan in je PATH, dus `python` en `pip` verwijzen naar de venv. Mijn scripts activeren niet, ze roepen meteen `~/venvs/flask_app/bin/python` aan: dat is altijd de venv-Python.
(d) *"Wat staat er in een venv?"* — `bin/` (python-link, pip, activate), `lib/python3.x/site-packages/` (pakketten), `pyvenv.cfg` (welke basis-Python).

**9. Hoe installeert je script de dependencies? Hoe herken je een ontbrekende module?**
(a)
```bash
grep -n "pip install" ~/infracloud/devnet/server/prep_venv.sh
cat ~/infracloud/devnet/flask_app/requirements.txt
/usr/bin/python3 -c "import flask"                        # zonder venv
~/venvs/flask_app/bin/python -c "import flask; print(flask.__version__)"
```
(b) `ModuleNotFoundError: No module named 'flask'` met de systeem-Python; `3.1.3` met de venv-Python.
(c) `prep_venv.sh` doet `~/venvs/<app>/bin/python -m pip install -r requirements.txt`. `python -m pip` garandeert dat pip in **die** Python installeert. Een ontbrekende module zie je als `ModuleNotFoundError` in `app.log`, en `start_venv.sh` meldt dan "is meteen gestopt" met de laatste logregels.
(d) *"Hoe los je dat op?"* — de juiste venv gebruiken of `pip install -r requirements.txt` opnieuw draaien (prep_venv.sh).

**10. Toon de installatie-instructies voor beide methodes. Welke bestanden laat je buiten de Docker-build?**
(a) `less README.md` (secties "Installatie met venv" en "Installatie met Docker"); `cat flask_app/.dockerignore`; `cat .gitignore`.
(b) `*.db data/ venv/ .venv/ __pycache__/ *.pyc *.log *.pid .env *.env .git/ Dockerfile .dockerignore`.
(c) `.dockerignore` houdt de build context klein en veilig: geen database (persoonlijke data), geen geheimen, geen venv (hoort niet in een image, Python zit er al in), geen logs. `.gitignore` geldt voor git, `.dockerignore` voor `docker build` — ze zijn onafhankelijk.
(d) *"Wat als je .dockerignore vergeet?"* — een `users.db` of `app.log` in de map komt via `COPY . .` in het image; iedereen met het image ziet die data.

### Scripting en automatisering

**11. Voer het prep-script opnieuw uit. Wat gebeurt er met mappen, venv en pakketten?**
(a) `ssh cisco@10.123.0.254 'bash ~/infracloud/devnet/server/prep_venv.sh'`
(b) "al geïnstalleerd" per pakket, `ls -ld` van de mappen, "bestaat al: secret.env", "bestaat al: ~/venvs/flask_app (wordt hergebruikt)", pip: `Requirement already satisfied`.
(c) Het script is **idempotent**: meerdere keren uitvoeren geeft hetzelfde resultaat zonder fouten. `dpkg -s` vermijdt onnodige apt, `mkdir -p` geeft geen fout, de venv wordt niet overschreven, pip installeert alleen wat ontbreekt.
(d) *"Wanneer zou pip toch iets doen?"* — als requirements.txt veranderde (nieuwe versie): dan installeert pip die.

**12. Start de deployment vanuit LABVM. Welke commando's draaien lokaal en welke op de server?**
(a) `bash labvm/deploy_docker.sh` (of deploy_venv.sh)
(b) De genummerde blokken 0 t/m 7 met titels.
(c) Lokaal: `source config.sh`, `ssh`, `scp`, `git ls-remote`, `curl` naar de server, de vergelijking. Op de server (alles na `op_server` / `ssh`): `git clone/pull`, prep-script, `docker build/stop/rm/run`, `curl localhost`. LABVM is de "regisseur", de server doet het werk.
(d) *"Waarom geen wachtwoord nodig?"* — SSH-sleutel in authorized_keys en sudo NOPASSWD, ingesteld door `setup_ssh.sh`.

**13. Waar stopt je script als een installatiecommando mislukt? Toon set -e.**
(a)
```bash
bash -c 'set -e; false; echo "dit zie je niet"'; echo "exitcode: $?"
bash -c 'false; echo "zonder set -e zie je dit wel"'
```
(b) Eerste: niets + `exitcode: 1`. Tweede: de tekst.
(c) `set -e` = stop het script bij het eerste commando dat faalt (exitcode ≠ 0). Als `pip install` faalt, mag de app niet starten: ze zou crashen met ModuleNotFoundError of een oude versie draaien terwijl het script "klaar" lijkt. Bij Docker: faalt de build, dan worden de oude containers niet verwijderd (build is stap 3, verwijderen stap 5). Opgelet: achter een pipe (`pip … | tail`) ziet `set -e` de fout niet — daarom staat er geen pipe achter pip.
(d) *"Is dat echt gebeurd?"* — ja, bij het testen: Docker Hub gaf `429 Too Many Requests`, het script stopte bij de build en liet alles intact.

**14. Hoe start je script de app op de achtergrond en bewaart het de PID? Wat gebeurt er na deactivate en na het sluiten van SSH?**
(a) `grep -n "nohup\|\$!" ~/infracloud/devnet/server/start_venv.sh`; `ssh cisco@10.123.0.254 'cat ~/infracloud/devnet/flask_app/app.pid; ps -o pid,ppid,cmd -p $(cat ~/infracloud/devnet/flask_app/app.pid)'`
(b) De regel met `nohup … &` en `echo $! > app.pid`; de PPID (ouderproces) is niet meer je SSH-shell maar 1 of `systemd --user`: het proces is "geadopteerd" omdat zijn ouder (de SSH-shell) al weg is.
(c) `&` start op de achtergrond, `$!` is de PID van dat proces, die we in `app.pid` schrijven om later gericht te kunnen stoppen. `deactivate` heeft geen effect op een lopend proces. Bij het sluiten van SSH stuurt Linux SIGHUP naar de processen van die sessie; `nohup` negeert dat, en `< /dev/null` + `> app.log` koppelen het los van de terminal, dus de app blijft draaien.
(d) *"Wat gebeurt er na een reboot?"* — de venv-app is weg (er is geen service); de containers komen terug dankzij `--restart unless-stopped` + `systemctl enable docker`.

**15. Hoe vervangt je script een bestaande container? Hoe voorkom je conflicten bij een tweede uitvoering?**
(a) `bash labvm/deploy_docker.sh` twee keer na elkaar; `grep -n "grep -qx" labvm/deploy_docker.sh`
(b) Eerste keer: "container flask-app bestaat niet (eerste keer)". Tweede: "container flask-app stoppen en verwijderen", nieuwe container-ID's, exit 0.
(c) Een containernaam is uniek: `docker run --name flask-app` geeft een fout als die naam al bestaat (ook gestopt). Daarom: als `docker ps -a` de naam toont → `docker stop` + `docker rm`, en dan pas `docker run`. Het image is intussen opnieuw gebouwd, dus de nieuwe container draait de nieuwe code. Het volume blijft, dus de data ook.
(d) *"Waarom niet `docker restart`?"* — restart gebruikt het **oude** image; een nieuwe versie vereist een nieuwe container.

### Netwerk en NAT/PAT

**16. Toon dat de server GitHub kan bereiken. Welke routerinstellingen maken dat mogelijk?**
(a) Server: `ping -c 3 8.8.8.8; curl -I https://github.com; ip route; resolvectl status | grep "DNS Servers"`. Router: `show ip interface brief`, `show ip route`, `show running-config | include nat`.
(b) `0% packet loss`, `HTTP/2 200`, `default via 10.123.0.1`, een DNS-server; op de router `ip nat inside`/`outside` en `ip nat inside source list 1 interface Ethernet0/0 overload`.
(c) Nodig: default gateway op de server (= router Eth0/1), een default route op de router naar buiten, DNS op de server (naam → IP), Eth0/1 `ip nat inside`, Eth0/0 `ip nat outside`, access-list 1 voor 10.123.0.0/24 en PAT overload zodat het private adres vervangen wordt door het IP van Eth0/0.
(d) *"Ping 8.8.8.8 werkt, github.com niet?"* — DNS-probleem: nameserver op de server ontbreekt.

**17. Genereer uitgaand verkeer op de server. Welke vertaling zie je?**
(a) Server: `curl -sI https://github.com`; router direct daarna: `show ip nat translations` en `show ip nat statistics`.
(b) `tcp <EXTERN_IP>:<poort> 10.123.0.254:<poort> 140.82.x.x:443 140.82.x.x:443` + de 2 vaste regels; statistics: aantal actieve vertalingen, hits, Inside/Outside interfaces.
(c) Inside local (10.123.0.254:poort) wordt Inside global (EXTERN_IP:poort). Bij overload maakt de router per verbinding een regel met een (eventueel andere) bronpoort. Dynamische regels verdwijnen na een time-out; de static regels blijven.
(d) *"Wat is het verschil tussen inside local en inside global?"* — local = echt intern adres, global = zoals de buitenwereld het ziet.

**18. Open beide apps vanaf een externe client. Waarom kunnen externe en interne poort verschillen?**
(a) Browser of `curl -s http://<EXTERN_IP>:50505 | grep Versie; curl -s -o /dev/null -w '%{http_code}\n' http://<EXTERN_IP>:50506/`; of `bash labvm/test_apps.sh <EXTERN_IP> 50505 50506`.
(b) `Versie 1`, `200`, test_apps: `0 fout(en)`.
(c) Static **PAT** vertaalt niet alleen het IP maar ook de poort: 50505 → 5050. Er is maar één extern IP, dus elke app (op welke server ook) krijgt een eigen externe poort. In CML is 5050 aan de buitenkant gereserveerd, daarom 50505.
(d) *"Waarom niet beide apps op extern 50505?"* — één externe poort kan maar naar één intern adres:poort gaan.

**19. Volg één externe aanvraag tot in de container. Welke adressen en poorten?**
(a) `curl http://<EXTERN_IP>:50505`; router `show ip nat translations`; server `sudo docker port flask-app`, `sudo docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' flask-app`, `sudo iptables -t nat -L DOCKER -n`, `sudo docker logs --tail 3 flask-app`.
(b) client:random → EXTERN_IP:50505 → 10.123.0.254:5050 → 172.17.0.2:5050; in de log het IP van de client (of van de router).
(c) Zie het schema in §2: router (Static PAT) wijzigt het doel, Docker (DNAT-regel in iptables) wijzigt het doel nog eens naar het container-IP, Flask luistert op 0.0.0.0:5050.
(d) *"Welk IP ziet de app?"* — het bron-IP van de client (Static PAT wijzigt het doel, niet de bron); staat op de pagina "Called via IP Gateway".

**20. Je wijzigt alleen de externe poort van één app. Welke instelling pas je aan?**
(a) Router:
```
configure terminal
no ip nat inside source static tcp 10.123.0.254 5050 interface Ethernet0/0 50505
ip nat inside source static tcp 10.123.0.254 5050 interface Ethernet0/0 50507
end
show ip nat translations
```
Test: `curl -s http://<EXTERN_IP>:50507 | grep Versie` en `curl -s -o /dev/null -w '%{http_code}\n' http://<EXTERN_IP>:50506/`.
(b) Nieuwe static regel met 50507; 50507 → Versie, 50506 → 200, 50505 werkt niet meer.
(c) Alleen de router weet van de externe poort; server, Docker en app blijven ongewijzigd. Daarna ook `EXT_PORT_APP` in `labvm/config.sh` en de documentatie aanpassen. Opnieuw "terugzetten" na de test.
(d) *"En als je de interne poort wijzigt?"* — dan `-p` in deploy_docker.sh (bv. `-p 6000:5050`) én de Static PAT-regel aanpassen.

### Docker en containerbeheer

**21. Vergelijk de twee Dockerfiles. Welke instructies lopen bij het bouwen, welk commando start de app?**
(a) `diff ~/infracloud/devnet/flask_app/Dockerfile ~/infracloud/devnet/flask_app_login/Dockerfile`
(b) Verschillen: EXPOSE 5050/5051, `ENV DATABASE_PATH` (alleen login), CMD-bestandsnaam.
(c) Bij build: FROM, WORKDIR, COPY, RUN, ENV (metadata). Bij start: CMD (`python flask_app.py`). EXPOSE en STOPSIGNAL zijn metadata.
(d) *"Wat is het verschil tussen RUN en CMD?"* — RUN draait één keer tijdens het bouwen en het resultaat komt in een laag; CMD draait telkens als een container start.

**22. Hoe controleert je script of Docker geïnstalleerd is en of de service werkt?**
(a) `grep -n "command -v docker\|systemctl\|docker info\|hello-world" server/prep_docker.sh`; server: `command -v docker; systemctl is-active docker; systemctl is-enabled docker; sudo docker info | head; sudo docker run --rm hello-world`
(b) `/usr/bin/docker`, `active`, `enabled`, `Hello from Docker!`.
(c) `command -v` geeft het pad of faalt → anders `apt-get install docker.io`. `systemctl enable --now` start nu en bij boot. `docker info` bewijst dat de client met de daemon praat; `hello-world` bewijst dat pull + run werkt.
(d) *"Docker client vs daemon?"* — `docker` is de client (commando), `dockerd` is de service die images en containers beheert; ze praten via `/var/run/docker.sock` (daarom sudo).

**23. Toon een image en de bijhorende container. Start uit hetzelfde image een tweede container.**
(a)
```bash
ssh cisco@10.123.0.254 'sudo docker images | grep flask-app; sudo docker ps'
ssh cisco@10.123.0.254 'sudo docker run -d --name flask-app-2 -p 5052:5050 flask-app-image'
ssh cisco@10.123.0.254 'curl -s localhost:5052 | grep Versie; sudo docker ps'
ssh cisco@10.123.0.254 'sudo docker rm -f flask-app-2'        # opruimen
```
(b) Twee containers uit `flask-app-image`: `0.0.0.0:5050->5050` en `0.0.0.0:5052->5050`.
(c) Eén image = sjabloon; je maakt er zoveel containers mee als je wil. Elke container heeft een unieke naam en een vrije **hostpoort** nodig; de containerpoort mag dezelfde zijn (elke container heeft een eigen netwerk).
(d) *"Extern bereikbaar?"* — pas na een extra Static PAT-regel naar 10.123.0.254:5052.

**24. Toon de poortkoppelingen (docker port). Verschil tussen EXPOSE 5050 en -p 5050:5050?**
(a) `ssh cisco@10.123.0.254 'sudo docker port flask-app; sudo docker port flask-app-login; sudo docker inspect -f "{{.Config.ExposedPorts}}" flask-app'`
(b) `5050/tcp -> 0.0.0.0:5050`, `5051/tcp -> 0.0.0.0:5051`, `map[5050/tcp:{}]`.
(c) EXPOSE = documentatie in het image. `-p host:container` = echte doorverwijzing van een serverpoort naar een containerpoort (iptables-regel + docker-proxy). Zonder `-p` niet bereikbaar van buiten de server.
(d) *"Wat betekent 0.0.0.0 in de uitvoer?"* — de hostpoort luistert op alle IP's van de server.

**25. Stop één container en start hem opnieuw. Hoe controleer je configuratie, logs en bereikbaarheid?**
(a)
```bash
ssh cisco@10.123.0.254 'sudo docker stop flask-app; sudo docker ps -a --filter name=flask-app'
curl -s -o /dev/null -w '%{http_code}\n' http://10.123.0.254:5051/          # andere app werkt nog
ssh cisco@10.123.0.254 'sudo docker start flask-app'
ssh cisco@10.123.0.254 'sudo docker inspect -f "{{.State.Status}} restart={{.HostConfig.RestartPolicy.Name}} ports={{.HostConfig.PortBindings}}" flask-app'
ssh cisco@10.123.0.254 'sudo docker logs --tail 5 flask-app'
curl -s http://10.123.0.254:5050 | grep Versie
```
(b) `Exited (0)`, login `200`, daarna iets als `running restart=unless-stopped ports=map[5050/tcp:[{ 5050}]]`, logregels, `Versie 1`.
(c) `docker stop` stuurt SIGINT (door STOPSIGNAL) → nette stop, exitcode 0. `docker start` start dezelfde container met dezelfde configuratie. `inspect` toont alle instellingen als JSON.
(d) *"Komt een gestopte container terug na een reboot?"* — nee: `unless-stopped` respecteert jouw manuele stop.

### Testen en technisch inzicht

**26. Een app werkt via localhost maar niet extern. Hoe vind je waar het verkeer vastloopt?**
(a) Laag per laag, van binnen naar buiten:
```bash
# 1. luisteradres en poort (server)
sudo ss -lntp | grep 5050                 # 0.0.0.0:5050? of 127.0.0.1:5050 (fout)?
# 2. vanaf een ander toestel in het LAN (Alpine)
wget -qO- http://10.123.0.254:5050 | grep Versie
# 3. firewall op de server
sudo ufw status ; sudo iptables -L INPUT -n | head
# 4. route/gateway op de server
ip route                                   # default via 10.123.0.1?
# 5. router
show ip nat translations ; show running-config | include nat ; show ip interface brief
```
(b) Op de laag waar het eerst faalt zit het probleem.
(c) Luistert de app op 127.0.0.1 → alleen lokaal. Werkt het van Alpine maar niet extern → router (static PAT-regel, inside/outside verwisseld, verkeerde poort). Werkt niet van Alpine → firewall of luisteradres. Geen default route op de server → antwoorden komen niet terug.
(d) *"Hoe test je zonder browser?"* — `curl -v` toont of de TCP-verbinding lukt (connection refused = niemand luistert, timeout = gefilterd/route).

**27. Een container staat niet in docker ps. Gestopt, nooit aangemaakt of meteen gecrasht?**
(a)
```bash
ssh cisco@10.123.0.254 'sudo docker ps -a --filter name=flask-app'
ssh cisco@10.123.0.254 'sudo docker inspect -f "status={{.State.Status}} exit={{.State.ExitCode}} fout={{.State.Error}}" flask-app'
ssh cisco@10.123.0.254 'sudo docker logs --tail 20 flask-app'
```
(b) Niet in `ps -a` → nooit aangemaakt (of verwijderd). `Exited (0)` → netjes gestopt (docker stop). `Exited (1)` + traceback in de logs → gecrasht (Python-fout). `Exited (137)` → hard gedood (SIGKILL/geheugen). `Created` met een fout zoals `address already in use` → kon niet starten (poortconflict).
(c) `docker ps` toont alleen draaiende containers; `-a` ook gestopte. De exitcode en de logs vertellen waarom.
(d) *"Hoe veroorzaak je zelf een crash om te testen?"* — bv. een container starten met een fout commando: `sudo docker run --name crash flask-app-image python bestaat_niet.py` → Exited (2).

**28. Toon een zichtbare wijziging die je via GitHub hebt uitgerold.**
(a) LABVM:
```bash
cd ~/infracloud/devnet
sed -i 's/VERSIE = "Versie 1"/VERSIE = "Versie 2"/' flask_app/flask_app.py
git diff
git commit -am "Versie 2" && git push
bash labvm/deploy_docker.sh
curl -s http://<EXTERN_IP>:50505 | grep Versie
```
(b) `git diff` toont de regel, deploy toont `[5/5] COPY . .` (pip CACHED), "Commit op de server = GitHub → GELIJK", extern `Versie 2`.
(c) Bewijs: dezelfde commit-hash op GitHub en op de server, én de externe client ziet de nieuwe tekst. De login-app werkt nog en de accounts zijn er nog (volume).
(d) *"Hoe ga je terug naar Versie 1?"* — `git revert HEAD && git push` en opnieuw deployen.

**29. Toon met testresultaten dat beide apps intern en extern werken. Hoe controleer je de login?**
(a) `bash labvm/test_apps.sh 10.123.0.254` (intern) en `bash labvm/test_apps.sh <EXTERN_IP> 50505 50506` (extern); toon `docs/TESTRESULTATEN.md`.
(b) 5x `OK`, `Resultaat: 0 fout(en)`.
(c) Geldig: signup v2 + login met hetzelfde wachtwoord → 200 "login successful". Ongeldig: fout wachtwoord → 401 "Invalid". Verschillende statuscode = de app controleert echt de hash.
(d) *"Webformulier?"* — in de browser `/signup`, `/login` → `/account` toont aantal logins.

**30. Vergelijk venv en container. Welke aanpak voor tien servers?**
(a) `bash labvm/status.sh` (beide zichtbaar), tabel §5.
(b) —
(c) Voor tien servers: Docker. Hetzelfde image draait overal identiek, onafhankelijk van de Python-versie van elke server; alleen git + Docker nodig. Mijn deploy-script kan in een lus over tien IP's lopen (`for IP in …; do SERVER_IP=$IP bash labvm/deploy_docker.sh; done`). Nog beter: één keer bouwen, in een registry zetten en op elke server `docker pull`.
(d) *"Nadeel van Docker?"* — grotere images (~200 MB), extra laag (netwerk, volumes) om te begrijpen, Docker moet geïnstalleerd zijn.

### Extra: persistente data

**31. Waar staat de login-database bij venv en bij Docker? Toon dat een account blijft bestaan. Wat gebeurt er bij docker rm en docker volume rm?**
(a)
```bash
bash labvm/show_db.sh
ssh cisco@10.123.0.254 'ls -l ~/flask_data/login/; sudo docker volume ls; sudo docker volume inspect flask_login_data'
curl -F username=demo -F password=Demo12345 http://10.123.0.254:5051/signup/v2
bash labvm/deploy_docker.sh
curl -F username=demo -F password=Demo12345 http://10.123.0.254:5051/login/v2
```
(b) venv: `/home/cisco/flask_data/login/users.db`. Docker: volume `flask_login_data`, Mountpoint `/var/lib/docker/volumes/flask_login_data/_data`, in de container `/app/data/users.db`. Na de deploy: `V2 login successful`.
(c) Bij een deployment wordt de code opnieuw opgehaald en de container verwijderd; de schrijfbare laag van een container verdwijnt met `docker rm`. Daarom staat de database **buiten**: een map buiten de repo (venv) of een named volume (Docker). `docker rm` → volume blijft, data blijft. `docker volume rm` → data weg (getest: login gaf 401), daarom eerst backup met `docker cp` en terugzetten met `docker cp` + `docker restart` (getest: 200).
(d) *"Zijn venv- en Docker-accounts dezelfde?"* — nee, het zijn twee aparte databases (map vs volume). Wil je dezelfde, dan kan je een bind mount gebruiken: `-v ~/flask_data/login:/app/data`.
