#!/bin/bash
# Maps Cloudron's addon settings onto Fluxer's settings, then hands over to fluxerd.
# fluxerd starts as root, fixes ownership of the data folder and drops to the
# fluxer user (65532) for every service it runs.
set -eu

echo "==> Preparing folders"
mkdir -p /run/fluxer /app/data
chown 65532:65532 /app/data /run/fluxer

# --- Core -------------------------------------------------------------------
export FLUXER_DATA_DIR=/app/data
export FLUXER_DOMAIN="${CLOUDRON_APP_DOMAIN}"
export FLUXER_PUBLIC_SCHEME=https
export FLUXER_INSTALL_METHOD=docker

# Cloudron's nginx terminates TLS and proxies plain HTTP to port 8080.
export FLUXER_EDGE_MODE=proxy
export FLUXER_EDGE_BIND=0.0.0.0:8080
if [[ -n "${CLOUDRON_PROXY_IP:-}" ]]; then
    export FLUXER_EDGE_TRUSTED_PROXIES="${CLOUDRON_PROXY_IP}/32"
fi

# Cloudron backs the app up before every update, so Fluxer's own copies would
# only add weight to /app/data.
export FLUXER_BACKUP_SCHEDULE=off
export FLUXER_BACKUP_ON_UPGRADE=false

# --- Database (Cloudron postgresql addon) -------------------------------------
export FLUXER_POSTGRES_URL="${CLOUDRON_POSTGRESQL_URL}"
export FLUXER_POSTGRES_SSL=false

# --- Email (Cloudron sendmail addon; plain SMTP inside the Cloudron network) ---
if [[ -n "${CLOUDRON_MAIL_SMTP_SERVER:-}" ]]; then
    export FLUXER_EMAIL_DELIVERY=smtp
    export FLUXER_EMAIL_SMTP_HOST="${CLOUDRON_MAIL_SMTP_SERVER}"
    export FLUXER_EMAIL_SMTP_PORT="${CLOUDRON_MAIL_SMTP_PORT}"
    export FLUXER_EMAIL_SMTP_USERNAME="${CLOUDRON_MAIL_SMTP_USERNAME}"
    export FLUXER_EMAIL_SMTP_PASSWORD="${CLOUDRON_MAIL_SMTP_PASSWORD}"
    export FLUXER_EMAIL_SMTP_TLS_MODE=none
    export FLUXER_EMAIL_FROM_EMAIL="${CLOUDRON_MAIL_FROM}"
    export FLUXER_EMAIL_FROM_NAME="${CLOUDRON_MAIL_FROM_DISPLAY_NAME:-Fluxer}"
fi

# --- Single sign-on (Cloudron oidc addon, optional) ----------------------------
if [[ -n "${CLOUDRON_OIDC_ISSUER:-}" ]]; then
    export FLUXER_SSO_ENABLED=true
    export FLUXER_SSO_ISSUER="${CLOUDRON_OIDC_ISSUER}"
    export FLUXER_SSO_CLIENT_ID="${CLOUDRON_OIDC_CLIENT_ID}"
    export FLUXER_SSO_CLIENT_SECRET="${CLOUDRON_OIDC_CLIENT_SECRET}"
    export FLUXER_SSO_DISPLAY_NAME="${CLOUDRON_OIDC_PROVIDER_NAME:-Cloudron}"
    export FLUXER_SSO_AUTO_PROVISION=true
    # The issuer can resolve to an address inside the Cloudron network.
    export FLUXER_SSO_ALLOW_PRIVATE_ADDRESSES=true
fi

# --- Voice and video (LiveKit inside the container) -----------------------------
# Cloudron maps each port to the same number inside the container, so LiveKit
# listens on, and advertises, whatever host port was chosen at install.
if [[ -n "${VOICE_TCP_PORT:-}" || -n "${VOICE_UDP_PORT:-}" ]]; then
    if [[ -n "${VOICE_TCP_PORT:-}" ]]; then export FLUXER_LIVEKIT_TCP_PORT="${VOICE_TCP_PORT}"; fi
    if [[ -n "${VOICE_UDP_PORT:-}" ]]; then export FLUXER_LIVEKIT_UDP_PORT="${VOICE_UDP_PORT}"; fi
else
    echo "==> No voice ports enabled; turning voice and video off"
    export FLUXER_LIVEKIT_ENABLED=false
fi

# Cloudron's TURN server uses coturn's shared-secret auth, which Fluxer supports.
if [[ -n "${CLOUDRON_TURN_SERVER:-}" && -n "${CLOUDRON_TURN_SECRET:-}" ]]; then
    turn="{\"host\":\"${CLOUDRON_TURN_SERVER}\",\"port\":${CLOUDRON_TURN_PORT},\"protocol\":\"udp\",\"secret\":\"${CLOUDRON_TURN_SECRET}\"}"
    turn="${turn},{\"host\":\"${CLOUDRON_TURN_SERVER}\",\"port\":${CLOUDRON_TURN_PORT},\"protocol\":\"tcp\",\"secret\":\"${CLOUDRON_TURN_SECRET}\"}"
    if [[ -n "${CLOUDRON_TURN_TLS_PORT:-}" ]]; then
        turn="${turn},{\"host\":\"${CLOUDRON_TURN_SERVER}\",\"port\":${CLOUDRON_TURN_TLS_PORT},\"protocol\":\"tls\",\"secret\":\"${CLOUDRON_TURN_SECRET}\"}"
    fi
    export FLUXER_LIVEKIT_TURN_SERVERS="[${turn}]"
fi

# --- Local overrides --------------------------------------------------------------
# Any Fluxer setting can be added to /app/data/cloudron.env (KEY=value lines);
# it is read last, so it wins over everything above. Fluxer's own user can write
# to /app/data and this script runs as root, so the file is read as plain text,
# never run, and only Fluxer's settings are accepted (`fluxerd print-env --catalog`).
load_overrides() {
    local line key value n=0
    while IFS= read -r line || [[ -n "$line" ]]; do
        n=$((n + 1))
        line="${line%$'\r'}"
        [[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
        if [[ ! "$line" =~ ^[[:space:]]*(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]]; then
            echo "    Line $n ignored: not KEY=value"
            continue
        fi
        key="${BASH_REMATCH[2]}"
        value="${BASH_REMATCH[3]}"
        case "$key" in
            FLUXER_* | LIVEKIT_API_KEY | LIVEKIT_API_SECRET | MEILI_MASTER_KEY | \
                HTTP_PROXY | HTTPS_PROXY | NO_PROXY | LOG_LEVEL | LOGGER_LEVEL | RUST_LOG | \
                DISCOVERY_REFRESH_INTERVAL_MS) ;;
            *)
                echo "    Line $n ignored: $key is not a Fluxer setting"
                continue
                ;;
        esac
        # Trim trailing spaces, then one pair of surrounding quotes.
        value="${value%"${value##*[![:space:]]}"}"
        if [[ "$value" =~ ^\"(.*)\"$ || "$value" =~ ^\'(.*)\'$ ]]; then
            value="${BASH_REMATCH[1]}"
        fi
        export "$key=$value"
    done <"$1"
}
if [[ -f /app/data/cloudron.env ]]; then
    echo "==> Loading /app/data/cloudron.env"
    load_overrides /app/data/cloudron.env
fi

echo "==> Starting Fluxer"
exec /opt/fluxer/current/bin/fluxerd run
