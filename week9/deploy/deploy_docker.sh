#!/bin/bash
#
# deploy_docker.sh - bouwt de images en start beide applicaties als
# containers. Draai dit opnieuw na elke wijziging in de code.

set -e

BASE_DIR="$HOME/dockerdeploy"
DATA_DIR="$BASE_DIR/data"
APP_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo "=== 1. Controle vooraf ==="
# Eerst nagaan of we uberhaupt kunnen deployen. Zonder deze controle
# zouden we verderop de draaiende versie stoppen en pas daarna ontdekken
# dat er niets in de plaats kan komen.
if ! command -v docker > /dev/null 2>&1; then
    echo "FOUT: docker staat niet op deze server."
    echo "Draai eerst: bash $(dirname "$0")/prep_docker.sh"
    exit 1
fi

# Vlak na de installatie is het groepslidmaatschap nog niet actief in deze
# shell. Dan werkt docker alleen met sudo; we kiezen hier wat werkt.
if docker info > /dev/null 2>&1; then
    DOCKER="docker"
elif sudo docker info > /dev/null 2>&1; then
    DOCKER="sudo docker"
else
    echo "FOUT: de docker-daemon antwoordt niet."
    echo "Probeer: sudo systemctl start docker"
    exit 1
fi
echo "  docker is bruikbaar via: $DOCKER"

echo "=== 2. Mappen en geheime sleutel ==="
mkdir -p "$DATA_DIR"

# De sleutel waarmee Flask de session-cookie ondertekent. Een nieuwe sleutel
# bij elke deployment zou iedereen uitloggen, dus bewaren we hem eenmalig in
# een bestand dat alleen deze gebruiker kan lezen.
SECRET_FILE="$BASE_DIR/flask_secret.env"
if [ ! -f "$SECRET_FILE" ]; then
    (umask 077 && head -c 32 /dev/urandom | base64 > "$SECRET_FILE")
    echo "  nieuwe sleutel aangemaakt"
fi
SECRET_KEY=$(cat "$SECRET_FILE")

echo "=== 3. Images bouwen ==="
# Bouwen gebeurt bewust voor het opruimen. Mislukt de build, dan draait de
# vorige versie gewoon door en is er niets kapot. Pas als we zeker weten
# dat er een werkende image klaarstaat, halen we de oude eruit.
$DOCKER build -t flask-app:latest "$APP_ROOT/flask_app"
$DOCKER build -t flask-app-login:latest "$APP_ROOT/flask_app_login"

echo "=== 4. Vorige versie opruimen ==="
# De venv-versie uit week 8 luistert op dezelfde poorten 5000 en 5001.
# Draait die nog, dan kan Docker die poorten niet publiceren.
for pidfile in "$HOME"/flaskdeploy/run/*.pid; do
    [ -e "$pidfile" ] || continue
    pid=$(cat "$pidfile")
    if kill -0 "$pid" 2> /dev/null; then
        echo "  venv-versie uit week 8 stoppen (PID $pid)"
        kill "$pid"
    fi
    rm -f "$pidfile"
done

for naam in flask-app flask-app-login; do
    if [ -n "$($DOCKER ps -aq -f name="^${naam}$")" ]; then
        echo "  container $naam stoppen en verwijderen"
        $DOCKER rm -f "$naam" > /dev/null
    fi
done

echo "=== 5. Containers starten ==="
# --restart unless-stopped laat Docker de container na een herstart van de
# server vanzelf weer opstarten. Dat is precies wat de nohup-aanpak uit
# week 8 niet kon.
$DOCKER run -d \
    --name flask-app \
    --restart unless-stopped \
    -p 5000:5000 \
    flask-app:latest > /dev/null
echo "  flask-app draait op poort 5000"

# De databank staat in een volume op de host, buiten de container. Zo
# overleven de accounts het herbouwen of verwijderen van de container.
# --user laat de container schrijven als jouw eigen gebruiker, zodat de
# bestanden op de host van jou blijven en de rechten altijd kloppen.
$DOCKER run -d \
    --name flask-app-login \
    --restart unless-stopped \
    --user "$(id -u):$(id -g)" \
    -p 5001:5001 \
    -v "$DATA_DIR:/data" \
    -e FLASK_DB=/data/users.db \
    -e FLASK_SECRET_KEY="$SECRET_KEY" \
    flask-app-login:latest > /dev/null
echo "  flask-app-login draait op poort 5001"

echo "=== 6. Controle ==="
sleep 3
$DOCKER ps --filter name=flask-app --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}'
for poort in 5000 5001; do
    code=$(curl -s -L -o /dev/null -w '%{http_code}' "http://localhost:$poort/" || echo "geen antwoord")
    echo "  poort $poort -> HTTP $code"
done
