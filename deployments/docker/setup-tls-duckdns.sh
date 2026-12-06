#!/usr/bin/env bash
set -euo pipefail

if [ -z "${DUCKDNS_SUBDOMAIN:-}" ]; then
    echo "Erro: variável DUCKDNS_SUBDOMAIN não definida." >&2
    exit 1
fi

if [ -z "${DUCKDNS_TOKEN:-}" ]; then
    echo "Erro: variável DUCKDNS_TOKEN não definida." >&2
    exit 1
fi

if [ -z "${CERTBOT_EMAIL:-}" ]; then
    echo "Erro: variável CERTBOT_EMAIL não definida." >&2
    exit 1
fi

if [ "${EUID:-$(id -u)}" -ne 0 ]; then
    echo "Erro: execute como root (ex: sudo -E $0) para gerenciar /etc/letsencrypt e /var/www/certbot." >&2
    exit 1
fi

DUCKDNS_SUBDOMAIN="${DUCKDNS_SUBDOMAIN%.duckdns.org}"
DUCKDNS_DOMAIN="${DUCKDNS_SUBDOMAIN}.duckdns.org"
DUCKDNS_URL="https://www.duckdns.org/update?domains=${DUCKDNS_SUBDOMAIN}&token=${DUCKDNS_TOKEN}&ip="

echo "Atualizando DNS no DuckDNS para ${DUCKDNS_DOMAIN}..."
DUCKDNS_RESPONSE="$(curl -fsS "${DUCKDNS_URL}")"
if [ "${DUCKDNS_RESPONSE}" != "OK" ]; then
    echo "Erro ao atualizar DuckDNS: resposta='${DUCKDNS_RESPONSE}'" >&2
    exit 1
fi

mkdir -p /etc/letsencrypt /var/www/certbot

echo "Emitindo/validando certificado Let's Encrypt para ${DUCKDNS_DOMAIN}..."
docker run --rm \
    -v /etc/letsencrypt:/etc/letsencrypt \
    -v /var/www/certbot:/var/www/certbot \
    certbot/certbot certonly --webroot -w /var/www/certbot \
    -d "${DUCKDNS_DOMAIN}" \
    --email "${CERTBOT_EMAIL}" \
    --agree-tos \
    --non-interactive \
    --keep-until-expiring

DUCKDNS_CRON="*/15 * * * * curl -fsS \"${DUCKDNS_URL}\" > /dev/null 2>&1 # dsm-conecta-duckdns"
CERTBOT_CRON="0 3 * * * (docker run --rm -v /etc/letsencrypt:/etc/letsencrypt -v /var/www/certbot:/var/www/certbot certbot/certbot renew --quiet && docker exec dsm_nginx nginx -s reload) > /dev/null 2>&1 # dsm-conecta-certbot"

echo "Registrando entradas idempotentes no crontab..."
EXISTING_CRON="$(crontab -l 2>/dev/null || true)"
FILTERED_CRON="$(printf '%s\n' "${EXISTING_CRON}" | grep -v '# dsm-conecta-duckdns' | grep -v '# dsm-conecta-certbot' || true)"

{
    if [ -n "${FILTERED_CRON}" ]; then
        printf '%s\n' "${FILTERED_CRON}"
    fi
    printf '%s\n' "${DUCKDNS_CRON}"
    printf '%s\n' "${CERTBOT_CRON}"
} | crontab -

echo "TLS/DuckDNS configurado com sucesso para ${DUCKDNS_DOMAIN}."
