#!/bin/sh
# Certificat HTTPS du proxy, dans /etc/nginx/certs (dossier monté depuis le VPS) :
# - origin.pem + origin.key présents (certificat d'origine Cloudflare) : utilisés ;
# - sinon : certificat auto-signé généré une fois (Cloudflare en mode SSL « Full »).
set -eu
dir=/etc/nginx/certs
mkdir -p "$dir"
if [ -s "$dir/origin.pem" ] && [ -s "$dir/origin.key" ]; then
    cp "$dir/origin.pem" "$dir/server.crt"
    cp "$dir/origin.key" "$dir/server.key"
    echo "certificat : origine Cloudflare"
elif [ ! -s "$dir/server.crt" ] || [ ! -s "$dir/server.key" ]; then
    openssl req -x509 -nodes -newkey rsa:2048 -days 3650 \
        -keyout "$dir/server.key" -out "$dir/server.crt" \
        -subj "/CN=${SITE_HOST:-senici}" \
        -addext "subjectAltName=DNS:${SITE_HOST:-senici},DNS:${BACK_HOST:-senici-back}" >/dev/null 2>&1
    echo "certificat : auto-signé généré"
fi
chmod 600 "$dir/server.key"
