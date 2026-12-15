import os
import sqlite3

from flask import Flask, render_template, request, redirect, url_for, session, flash
from werkzeug.security import generate_password_hash, check_password_hash

app = Flask(__name__)
# De sleutel waarmee Flask de session-cookie ondertekent.
# Nooit hardgecodeerd in de repository: wie hem kent, kan een cookie
# vervalsen en als eender welke gebruiker inloggen.
# Zet FLASK_SECRET_KEY in de omgeving; zonder die variabele wordt een
# willekeurige sleutel gebruikt (sessies gaan dan verloren bij herstart).
app.secret_key = os.environ.get("FLASK_SECRET_KEY") or os.urandom(32)

# Pad naar de SQLite-databank. Bij de deployment op de server wijst
# FLASK_DB naar een map BUITEN de gekloonde repository: die map wordt
# bij elke deployment weggegooid, en dan zouden alle accounts verdwijnen.
DATABASE = os.environ.get("FLASK_DB", "users.db")


def get_db():
    conn = sqlite3.connect(DATABASE)
    conn.row_factory = sqlite3.Row
    return conn


def init_db():
    conn = get_db()
    conn.execute("""
        CREATE TABLE IF NOT EXISTS users (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            username TEXT UNIQUE NOT NULL,
            password TEXT NOT NULL
        )
    """)
    conn.commit()
    conn.close()


# Database klaarzetten bij het starten van de applicatie,
# ook wanneer die via een WSGI-server (gunicorn) wordt geladen.
init_db()


@app.route("/")
def index():
    if "username" in session:
        return redirect(url_for("dashboard"))
    return redirect(url_for("login"))


@app.route("/signup", methods=["GET", "POST"])
def signup():
    if request.method == "POST":
        username = request.form["username"].strip()
        password = request.form["password"]

        if not username or not password:
            flash("Vul een gebruikersnaam en wachtwoord in.")
            return redirect(url_for("signup"))

        conn = get_db()
        try:
            conn.execute("INSERT INTO users (username, password) VALUES (?, ?)",
                         (username, generate_password_hash(password)))
            conn.commit()
        except sqlite3.IntegrityError:
            flash("Deze gebruikersnaam bestaat al.")
            return redirect(url_for("signup"))
        finally:
            conn.close()

        flash("Account aangemaakt! Je kunt nu inloggen.")
        return redirect(url_for("login"))

    return render_template("signup.html")


@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        username = request.form["username"].strip()
        password = request.form["password"]

        conn = get_db()
        user = conn.execute("SELECT * FROM users WHERE username = ?", (username,)).fetchone()
        conn.close()

        if user and check_password_hash(user["password"], password):
            session["username"] = user["username"]
            return redirect(url_for("dashboard"))

        flash("Foute gebruikersnaam of wachtwoord.")
        return redirect(url_for("login"))

    return render_template("login.html")


@app.route("/dashboard")
def dashboard():
    if "username" not in session:
        flash("Log eerst in.")
        return redirect(url_for("login"))
    return render_template("dashboard.html", username=session["username"])


@app.route("/logout")
def logout():
    session.clear()
    flash("Je bent uitgelogd.")
    return redirect(url_for("login"))


if __name__ == "__main__":
    # Debugmodus staat standaard UIT. De Werkzeug-debugger toont bij een
    # fout een console waarin willekeurige Python-code uitgevoerd kan
    # worden - levensgevaarlijk op een server die via Static PAT van
    # buiten het netwerk bereikbaar is. Lokaal aanzetten met FLASK_DEBUG=1.
    debug = os.environ.get("FLASK_DEBUG", "0") == "1"
    app.run(host="0.0.0.0", port=5001, debug=debug)