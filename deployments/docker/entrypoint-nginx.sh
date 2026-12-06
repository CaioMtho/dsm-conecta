#!/bin/sh
set -eu

TLS_ENABLED="${TLS_ENABLED:-false}"
DUCKDNS_DOMAIN="${DUCKDNS_DOMAIN:-localhost}"
export DUCKDNS_DOMAIN

if [ "$TLS_ENABLED" = "true" ]; then
    TEMPLATE="/etc/nginx/templates-custom/https.conf.template"
else
    TEMPLATE="/etc/nginx/templates-custom/http.conf.template"
fi

# Substitui apenas ${DUCKDNS_DOMAIN} para preservar variáveis nativas do Nginx ($host, $scheme, etc.).
envsubst '${DUCKDNS_DOMAIN}' < "$TEMPLATE" > /etc/nginx/nginx.conf

exec nginx -g 'daemon off;'
