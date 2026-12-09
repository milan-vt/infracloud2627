#!/bin/bash
#
# deploy_flask_apps.sh - deployt beide Flask-apps op de Linux-server:
# vorige versie stoppen, laatste versie uit GitHub halen, server voorbereiden,
# apps starten in de achtergrond. Mag zo vaak uitgevoerd worden als nodig.

set -e

REPO_URL="https://github.com/milan-vt/infracloud2627.git"
BASE_DIR="$HOME/flaskdeploy"
REPO_DIR="$BASE_DIR/infracloud2627"
APP_ROOT="$REPO_DIR/Week8"

echo "=== 1. Vorige versie stoppen ==="
for app in flask_app flask_app_login; do
    pid_bestand="$BASE_DIR/run/$app.pid"
    if [ -f "$pid_bestand" ]; then
        kill "$(cat "$pid_bestand")" 2>/dev/null && echo "$app gestopt" || true
        rm -f "$pid_bestand"
    fi
done

echo "=== 2. Laatste versie ophalen ==="
mkdir -p "$BASE_DIR"
if [ -d "$REPO_DIR/.git" ]; then
    git -C "$REPO_DIR" pull -q
else
    git clone -q "$REPO_URL" "$REPO_DIR"
fi
git -C "$REPO_DIR" log -1 --format='versie: %h %s'

echo "=== 3. Server voorbereiden ==="
bash "$APP_ROOT/deploy/prep_server.sh"

echo "=== 4. Apps starten ==="
# Secret key eenmalig aanmaken en daarna hergebruiken, anders is iedereen
# na elke deployment uitgelogd.
secret="$BASE_DIR/flask_secret.env"
if [ ! -f "$secret" ]; then
    echo "FLASK_SECRET_KEY=$(python3 -c 'import secrets; print(secrets.token_hex(32))')" > "$secret"
    chmod 600 "$secret"
fi
source "$secret"
export FLASK_SECRET_KEY
# De databank buiten de repository houden.
export FLASK_DB="$BASE_DIR/data/users.db"

start_app() {   # $1 = mapnaam, $2 = poort
    cd "$APP_ROOT/$1"
    nohup "$BASE_DIR/venvs/$1/bin/python" app.py > "$BASE_DIR/logs/$1.log" 2>&1 &
    echo $! > "$BASE_DIR/run/$1.pid"
    echo "$1 gestart op poort $2 (PID $!)"
}

start_app flask_app 5000
start_app flask_app_login 5001

echo "=== 5. Controle ==="
sleep 3
for poort in 5000 5001; do
    if curl -s -o /dev/null -m 5 "http://localhost:$poort/"; then
        echo "poort $poort : bereikbaar"
    else
        echo "poort $poort : FOUT - zie $BASE_DIR/logs/"
    fi
done

echo "Klaar. Stoppen kan met: kill \$(cat $BASE_DIR/run/flask_app.pid)"
