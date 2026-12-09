#!/bin/bash
#
# remote_deploy.sh - draait OP DE LABVM en voert de deployment uit
# op de CML Linux-server via SSH.
#
#   ./remote_deploy.sh                              (standaard: cisco@10.123.0.254)
#   ./remote_deploy.sh cisco@10.123.0.254           (rechtstreeks, binnen het CML-netwerk)
#   ./remote_deploy.sh cisco@10.10.20.5 2222        (van buiten, via Static PAT op de router)

set -e

SERVER="${1:-cisco@10.123.0.254}"
POORT="${2:-22}"
REPO_URL="https://github.com/milan-vt/infracloud2627.git"

echo "Deployment naar $SERVER (ssh-poort $POORT)"

ssh -p "$POORT" "$SERVER" bash -s <<EOF
set -e
mkdir -p ~/flaskdeploy
if [ -d ~/flaskdeploy/infracloud2627/.git ]; then
    git -C ~/flaskdeploy/infracloud2627 pull -q
else
    git clone -q $REPO_URL ~/flaskdeploy/infracloud2627
fi
bash ~/flaskdeploy/infracloud2627/Week8/deploy/deploy_flask_apps.sh
EOF

echo
echo "Bereikbaarheid vanuit de LABVM:"
SERVER_IP="${SERVER#*@}"
for poort in 5000 5001; do
    curl -s -o /dev/null -m 5 "http://$SERVER_IP:$poort/" \
        && echo "poort $poort : bereikbaar" \
        || echo "poort $poort : niet bereikbaar"
done
