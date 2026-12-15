# flask_app_login - Lab 6.5.10 "Explore the Evolution of Password Methods", uitgebreid.
# Gebaseerd op: https://github.com/yroosel/PythonExperiments/blob/main/flask_app/flask_app_login.py
#
#   V1  /signup/v1  /login/v1   wachtwoord in plaintext   (INSECURE, educatief)
#   V2  /signup/v2  /login/v2   wachtwoord als salted hash (PBKDF2-HMAC-SHA256)
#   WEB /signup /login /account /password /logout
#       registratie- en loginformulier, accountpagina (account_created,
#       last_login, num_logins) en pagina om het wachtwoord te wijzigen.
#   TEST /delete/all            alle testrecords wissen
#
# Draait via HTTP op poort 5051 (PORT=... om te wijzigen; SSL=adhoc voor HTTPS).
#
# Omgevingsvariabelen (niets geheims in git!):
#   SECRET_KEY     sleutel om de sessie-cookie te ondertekenen
#   DATABASE_PATH  pad naar de SQLite-database (standaard: data/users.db naast dit bestand)
#                  venv  : ~/flask_data/login/users.db  (buiten de repo-map)
#                  Docker: /app/data/users.db           (named volume flask_login_data)
import datetime
import hashlib
import hmac
import os
import secrets
import sqlite3
from functools import wraps

from flask import (Flask, flash, redirect, render_template, request, session,
                   url_for)

app = Flask(__name__)
# Zonder SECRET_KEY: willekeurige sleutel (werkt, maar na een herstart is iedereen uitgelogd).
app.config["SECRET_KEY"] = os.environ.get("SECRET_KEY") or secrets.token_hex(32)
app.config["SESSION_COOKIE_HTTPONLY"] = True
app.config["SESSION_COOKIE_SAMESITE"] = "Lax"

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DB_NAME = os.environ.get("DATABASE_PATH", os.path.join(BASE_DIR, "data", "users.db"))
PBKDF2_ITERATIONS = 200_000


# --------------------------------------------------
# DATABASE
# --------------------------------------------------
def get_db():
    db = sqlite3.connect(DB_NAME)
    db.row_factory = sqlite3.Row
    return db


def init_db():
    """Maakt de database en tabellen aan als ze nog niet bestaan
    (eerste start, Docker-container, CI/CD ...)."""
    os.makedirs(os.path.dirname(DB_NAME), exist_ok=True)
    db = get_db()
    db.execute("""
        CREATE TABLE IF NOT EXISTS USER_PLAIN (
            USERNAME TEXT PRIMARY KEY,
            PASSWORD TEXT NOT NULL)""")
    db.execute("""
        CREATE TABLE IF NOT EXISTS USER_HASH (
            USERNAME        TEXT PRIMARY KEY,
            SALT            TEXT NOT NULL,
            HASH            TEXT NOT NULL,
            ACCOUNT_CREATED TEXT NOT NULL,
            LAST_LOGIN      TEXT,
            NUM_LOGINS      INTEGER NOT NULL DEFAULT 0)""")
    db.commit()
    db.close()


def now():
    return datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")


# --------------------------------------------------
# PASSWORD HASHING (salt + key stretching)
# --------------------------------------------------
def hash_password(password, salt=None):
    """Geeft (salt, hash) terug. Elke gebruiker krijgt een eigen random salt,
    zodat identieke wachtwoorden een verschillende hash krijgen en
    rainbow tables nutteloos zijn."""
    salt = salt or secrets.token_hex(16)
    digest = hashlib.pbkdf2_hmac("sha256", password.encode(), bytes.fromhex(salt),
                                 PBKDF2_ITERATIONS).hex()
    return salt, digest


def create_user_v2(username, password):
    """True als aangemaakt, False als de gebruikersnaam al bestaat."""
    salt, digest = hash_password(password)
    db = get_db()
    try:
        # Geparametriseerde query (?): beschermt tegen SQL-injectie
        db.execute(
            "INSERT INTO USER_HASH (USERNAME, SALT, HASH, ACCOUNT_CREATED) VALUES (?, ?, ?, ?)",
            (username, salt, digest, now()))
        db.commit()
        return True
    except sqlite3.IntegrityError:
        return False
    finally:
        db.close()


def verify_v2(username, password, count_login=True):
    db = get_db()
    row = db.execute("SELECT SALT, HASH FROM USER_HASH WHERE USERNAME = ?",
                     (username,)).fetchone()
    ok = row is not None and hmac.compare_digest(
        hash_password(password, row["SALT"])[1], row["HASH"])
    if ok and count_login:
        db.execute("UPDATE USER_HASH SET LAST_LOGIN = ?, NUM_LOGINS = NUM_LOGINS + 1 "
                   "WHERE USERNAME = ?", (now(), username))
        db.commit()
    db.close()
    return ok


def form_fields():
    return request.form.get("username", "").strip(), request.form.get("password", "")


# --------------------------------------------------
# RESET DATABASE (TEST ONLY)
# --------------------------------------------------
@app.route("/delete/all", methods=["GET", "POST", "DELETE"])
def delete_all():
    # GET voor een destructieve actie is niet RESTful/onveilig,
    # maar wordt hier bewust toegelaten om te testen.
    db = get_db()
    db.execute("DELETE FROM USER_PLAIN")
    db.execute("DELETE FROM USER_HASH")
    db.commit()
    db.close()
    session.clear()
    return "All test records deleted\n"


# ==================================================
# V1 - PLAINTEXT PASSWORDS (INSECURE, EDUCATIONAL)
# ==================================================
@app.route("/signup/v1", methods=["GET", "POST"])
def signup_v1():
    if request.method == "GET":
        return render_template("api_form.html", title="Signup v1 (plaintext)", action="/signup/v1")
    username, password = form_fields()
    if not username or not password:
        return "Missing username or password\n", 400
    db = get_db()
    try:
        db.execute("INSERT INTO USER_PLAIN (USERNAME, PASSWORD) VALUES (?, ?)",
                   (username, password))
        db.commit()
        return "V1 signup successful (plaintext password)\n"
    except sqlite3.IntegrityError:
        return "Username already exists\n"
    finally:
        db.close()


@app.route("/login/v1", methods=["GET", "POST"])
def login_v1():
    if request.method == "GET":
        return render_template("api_form.html", title="Login v1 (plaintext)", action="/login/v1")
    username, password = form_fields()
    db = get_db()
    row = db.execute("SELECT PASSWORD FROM USER_PLAIN WHERE USERNAME = ?",
                     (username,)).fetchone()
    db.close()
    if row is not None and row["PASSWORD"] == password:
        return "V1 login successful (insecure)\n"
    return "Invalid username or password\n", 401


# ==================================================
# V2 - SALTED HASHED PASSWORDS (SECURE)
# ==================================================
@app.route("/signup/v2", methods=["GET", "POST"])
def signup_v2():
    if request.method == "GET":
        return render_template("api_form.html", title="Signup v2 (salted hash)", action="/signup/v2")
    username, password = form_fields()
    if not username or not password:
        return "Missing username or password\n", 400
    if create_user_v2(username, password):
        return "V2 signup successful (salted hashed password)\n"
    return "Username already exists\n"


@app.route("/login/v2", methods=["GET", "POST"])
def login_v2():
    if request.method == "GET":
        return render_template("api_form.html", title="Login v2 (salted hash)", action="/login/v2")
    username, password = form_fields()
    if verify_v2(username, password):
        return "V2 login successful (secure)\n"
    return "Invalid username or password\n", 401


# ==================================================
# WEB APPLICATIE - formulieren + sessies
# ==================================================
def login_required(view):
    @wraps(view)
    def wrapped(*args, **kwargs):
        if "username" not in session:
            flash("Log eerst in.")
            return redirect(url_for("login"))
        return view(*args, **kwargs)
    return wrapped


@app.route("/")
def home():
    return render_template("index.html")


@app.route("/signup", methods=["GET", "POST"])
def signup():
    if request.method == "POST":
        username, password = form_fields()
        if len(username) < 3:
            flash("Gebruikersnaam moet minstens 3 tekens hebben.")
        elif len(password) < 8:
            flash("Wachtwoord moet minstens 8 tekens hebben.")
        elif password != request.form.get("confirm", ""):
            flash("Wachtwoorden komen niet overeen.")
        elif not create_user_v2(username, password):
            flash("Gebruikersnaam bestaat al.")
        else:
            flash("Account aangemaakt. Je kunt nu inloggen.")
            return redirect(url_for("login"))
    return render_template("signup.html")


@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        username, password = form_fields()
        if verify_v2(username, password):
            session.clear()
            session["username"] = username
            return redirect(url_for("account"))
        flash("Ongeldige gebruikersnaam of wachtwoord.")
    return render_template("login.html")


@app.route("/account")
@login_required
def account():
    db = get_db()
    user = db.execute("SELECT USERNAME, ACCOUNT_CREATED, LAST_LOGIN, NUM_LOGINS "
                      "FROM USER_HASH WHERE USERNAME = ?", (session["username"],)).fetchone()
    db.close()
    if user is None:          # bv. na /delete/all
        session.clear()
        return redirect(url_for("login"))
    return render_template("account.html", user=user)


@app.route("/password", methods=["GET", "POST"])
@login_required
def password():
    if request.method == "POST":
        old = request.form.get("old_password", "")
        new = request.form.get("new_password", "")
        if not verify_v2(session["username"], old, count_login=False):
            flash("Huidig wachtwoord is fout.")
        elif len(new) < 8:
            flash("Nieuw wachtwoord moet minstens 8 tekens hebben.")
        elif new != request.form.get("confirm", ""):
            flash("Nieuwe wachtwoorden komen niet overeen.")
        else:
            salt, digest = hash_password(new)       # nieuwe salt bij elke wijziging
            db = get_db()
            db.execute("UPDATE USER_HASH SET SALT = ?, HASH = ? WHERE USERNAME = ?",
                       (salt, digest, session["username"]))
            db.commit()
            db.close()
            flash("Wachtwoord gewijzigd.")
            return redirect(url_for("account"))
    return render_template("password.html")


@app.route("/logout")
def logout():
    session.clear()
    flash("Je bent uitgelogd.")
    return redirect(url_for("login"))


@app.route("/health")
def health():
    return {"status": "ok"}


init_db()

# --------------------------------------------------
# MAIN
# --------------------------------------------------
if __name__ == "__main__":
    # Standaard gewone HTTP. SSL=adhoc => HTTPS met self-signed certificaat (zoals Lab 6.5.10).
    ssl = "adhoc" if os.environ.get("SSL") == "adhoc" else None
    # 0.0.0.0 = luisteren op alle netwerkkaarten; debug=False (geen reloader => PID klopt).
    print(f"Database: {DB_NAME}", flush=True)
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", 5051)), ssl_context=ssl, debug=False)
