# Docker image voor flask_app_login (HTTPS op 5555)
# Bouwen:  docker build -t flask_app_login:latest .
# Starten: docker run -d -p 5555:5555 -v login_data:/home/flask_app_login/data --name flask_app_login flask_app_login:latest
FROM python:3.12-slim

ENV PYTHONUNBUFFERED=1 \
    DB_PATH=/home/flask_app_login/data/user.db
WORKDIR /home/flask_app_login

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY ./static    ./static/
COPY ./templates ./templates/
COPY ./flask_app_login.py .

# Niet als root draaien; data-map voor de SQLite-database (volume)
RUN useradd --create-home appuser && mkdir -p data && chown appuser data
USER appuser
VOLUME ["/home/flask_app_login/data"]

EXPOSE 5555
HEALTHCHECK CMD python -c "import ssl,urllib.request; urllib.request.urlopen('https://127.0.0.1:5555/health', context=ssl._create_unverified_context())" || exit 1
CMD ["python", "flask_app_login.py"]
