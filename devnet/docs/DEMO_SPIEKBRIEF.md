# DEMO-SPIEKBRIEF (evaluatie)

## A. Vanavond / vóór de evaluatie klaarzetten

1. **Branch samenvoegen**: de scripts halen standaard `main` op. Merge `claude/cool-faraday-luhza4` naar `main` op GitHub (Pull request → Merge), of zet `BRANCH=` in `labvm/config.sh`.
2. **LABVM**: `git clone https://github.com/shyldr/infracloud.git ~/infracloud` (of `git -C ~/infracloud pull`), dan `cd ~/infracloud/devnet`.
3. **config.sh nakijken**: `SERVER_IP`, `SERVER_USER` (en eventueel `BRANCH`).
4. **CML**: lab gestart, router-1 geconfigureerd met `router/router-1_nat.txt`, `show ip interface brief` → noteer **EXTERN_IP**: ____________
5. **Server**: `ping -c 3 8.8.8.8` en `curl -I https://github.com` werken.
6. **SSH**: `bash labvm/setup_ssh.sh` → "sudo zonder wachtwoord: OK".
7. **Alles één keer draaien** (images al gebouwd, base image al gedownload → geen Docker Hub-limiet tijdens de demo):
   ```bash
   bash labvm/deploy_venv.sh      # werkt venv?
   bash labvm/deploy_docker.sh    # eindsituatie: Docker draait
   bash labvm/deploy_docker.sh    # 2de keer: geen fouten
   curl -F username=demo -F password=Demo12345 http://10.123.0.254:5051/signup/v2   # demo-account
   bash labvm/status.sh
   bash labvm/test_apps.sh <EXTERN_IP> 50505 50506
   ```
8. **Check**: `flask_app` toont **Versie 1** (voor de update-demo).

## B. Terminals open op het moment van de evaluatie

| Venster | Waar | Start in |
|---|---|---|
| T1 | LABVM | `cd ~/infracloud/devnet` (scripts, git, curl) |
| T2 | LABVM → server | `ssh cisco@10.123.0.254` (`cd ~/infracloud/devnet`) |
| T3 | router-1 console | `enable` |
| T4 | Alpine-client console | (interne client) |
| Browser | LABVM/laptop | tabbladen `http://<EXTERN_IP>:50505` en `http://<EXTERN_IP>:50506/signup` |
| Editor | | `docs/UITLEG.md` (antwoorden per vraag) |

## C. Volgorde van de demo (± 10 min als je alles mag tonen)

1. **Overzicht** — T1: `bash labvm/status.sh` → commit = GitHub, containers Up, poorten, volume, aantal gebruikers.
2. **Apps werken** — browser extern + T1: `bash labvm/test_apps.sh <EXTERN_IP> 50505 50506` → 0 fouten. T4 (Alpine): `wget -qO- http://10.123.0.254:5050 | grep Versie`.
3. **Login geldig/ongeldig** — T1: `curl -F username=demo -F password=Demo12345 http://10.123.0.254:5051/login/v2` (200) en met `password=fout` (401).
4. **Automatisering** — T1: `bash labvm/deploy_docker.sh` → vertel de stappen 0-7 terwijl het loopt (clone/pull, build met CACHED, stop/rm alleen als ze bestaan, run met `-p`, `-v`, `--env-file`).
5. **Update via GitHub** — T1: `sed -i 's/Versie 1/Versie 2/' flask_app/flask_app.py && git commit -am "Versie 2" && git push && bash labvm/deploy_docker.sh` → browser F5 → **Versie 2**; login demo werkt nog.
6. **Persistentie** — T1: `bash labvm/show_db.sh` (demo staat er nog), T2: `sudo docker volume inspect flask_login_data`.
7. **NAT** — T3: `show ip nat translations`, `show ip nat statistics`, `show running-config | include nat`.
8. **venv-versie** (indien gevraagd) — T1: `bash labvm/deploy_venv.sh` (stopt de containers, start venv-apps) → `bash labvm/status.sh` → terug: `bash labvm/deploy_docker.sh`.

## D. Snelle commando's (server, T2)

```bash
sudo docker ps -a ; sudo docker port flask-app ; sudo docker logs --tail 10 flask-app-login
sudo docker inspect -f '{{.State.Status}} exit={{.State.ExitCode}}' flask-app
sudo ss -lntp | grep -E ':505[01] '
cat ~/infracloud/devnet/flask_app/app.pid ; tail ~/infracloud/devnet/flask_app/app.log
bash ~/infracloud/devnet/server/stop_venv.sh flask_app   # één venv-app stoppen
bash ~/infracloud/devnet/server/start_venv.sh flask_app  # en weer starten
git -C ~/infracloud log -1 --oneline
```

## E. Als er iets misgaat

| Symptoom | Oorzaak | Oplossing |
|---|---|---|
| `address already in use` | venv-app en container op dezelfde poort | `bash server/stop_venv.sh flask_app` of `sudo docker stop flask-app` |
| `Conflict. The container name "/flask-app" is already in use` | oude container bestaat nog | `sudo docker rm -f flask-app` (of gewoon `deploy_docker.sh`) |
| `429 Too Many Requests` bij build | Docker Hub-limiet | script probeert zelf `DOCKER_BUILDKIT=0`; anders 10 min wachten — images van gisteren draaien nog |
| container `Exited (1)` | Python-fout | `sudo docker logs flask-app` |
| extern 000 / timeout, intern OK | router | `show ip nat translations`, `show run \| include nat`, inside/outside juist? |
| `Permission denied (publickey)` | SSH-sleutel | `bash labvm/setup_ssh.sh` |
| `sudo vraagt een wachtwoord` | sudo NOPASSWD ontbreekt | `bash labvm/setup_ssh.sh` |
| commit VERSCHILLEND | niet gepusht of andere branch | `git push`; `BRANCH` in config.sh |

**Na de demo**: terug naar Versie 1? `git revert HEAD && git push && bash labvm/deploy_docker.sh`.
**Nooit** tijdens de demo `/delete/all` of `test_script_flask_app_login.sh` draaien: die wissen alle accounts (ook demo).
