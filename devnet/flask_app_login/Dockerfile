# Dockerfile voor flask_app_login (signup/login met SQLite-database)
# Waar: wordt gebouwd op de CML-server (of LABVM) door labvm/deploy_docker.sh
# Manueel bouwen : sudo docker build -t flask-app-login-image .
# Manueel starten: sudo docker run -d --name flask-app-login -p 5051:5051 \
#                    -v flask_login_data:/app/data --env-file ~/flask_data/secret.env flask-app-login-image

# Basis-image: Debian "slim" met Python 3.12 (sqlite3 zit in Python zelf, het sqlite3-programma niet)
FROM python:3.12-slim

# Werkmap in de container
WORKDIR /app

# Eerst alleen requirements.txt => deze laag blijft gecachet zolang de pakketten niet wijzigen
COPY requirements.txt .
# Pakketten installeren zonder pip-cache (kleiner image)
RUN pip install --no-cache-dir -r requirements.txt

# Daarna de code; .dockerignore zorgt dat data/, *.db en .env NIET in het image komen
COPY . .

# Logs meteen zichtbaar in "docker logs" (geen output-buffer)
ENV PYTHONUNBUFFERED=1
# Database in /app/data: daar mounten we het named volume flask_login_data (-v flask_login_data:/app/data)
# zodat de accounts een nieuwe container overleven.
ENV DATABASE_PATH=/app/data/users.db

# Documentatie: de app luistert in de container op poort 5051 (pas "-p" maakt hem bereikbaar)
EXPOSE 5051

# Startcommando van de container
# "docker stop" stuurt standaard SIGTERM; Python als PID 1 negeert dat => na 10 s SIGKILL (exitcode 137).
# SIGINT (= Ctrl+C) stopt Flask meteen en netjes (exitcode 0).
STOPSIGNAL SIGINT

CMD ["python", "flask_app_login.py"]
