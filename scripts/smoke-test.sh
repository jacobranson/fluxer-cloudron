#!/bin/bash
# Starts an image the way Cloudron would and checks that Fluxer comes up healthy.
#
# Usage: scripts/smoke-test.sh <image> [previous-image]
#
# With a previous image, tests an update instead of a fresh install: starts the
# previous image first, then replaces it with <image> on the same data folder
# and database, as a Cloudron update does.
#
# Mimics Cloudron: read-only root, writable /app/data, /tmp and /run, an
# external PostgreSQL owned by a non-superuser, and the CLOUDRON_* variables
# the addons provide. Email, TURN and single sign-on point at dummy hosts;
# Fluxer only contacts them on use, so startup still proves the wiring.
set -euo pipefail

image="$1"
previous="${2:-}"
name="fluxer-smoke-$$"
domain="fluxer.smoke.test"
port="${SMOKE_PORT:-18080}"
timeout_s="${SMOKE_TIMEOUT:-420}"

cleanup() {
    docker rm -f "$name" "$name-pg" >/dev/null 2>&1 || true
    docker volume rm "$name-data" >/dev/null 2>&1 || true
    docker network rm "$name-net" >/dev/null 2>&1 || true
}
fail() {
    echo "::error::$1"
    echo "---- last 80 log lines ----"
    docker logs --tail 80 "$name" 2>&1 || true
    exit 1
}

# Starts an image on the test data and waits until Fluxer is healthy.
start_app() {
    echo "==> Starting $1"
    docker run -d --name "$name" --network "$name-net" --platform "${SMOKE_PLATFORM:-linux/amd64}" \
        --read-only --tmpfs /tmp:exec,mode=1777 --tmpfs /run:exec \
        -v "$name-data:/app/data" -p "127.0.0.1:${port}:8080" \
        -e CLOUDRON_APP_DOMAIN="$domain" \
        -e CLOUDRON_APP_ORIGIN="https://$domain" \
        -e CLOUDRON_POSTGRESQL_URL=postgres://app:apppw@postgresql:5432/appdb \
        -e CLOUDRON_MAIL_SMTP_SERVER=mail.smoke.test -e CLOUDRON_MAIL_SMTP_PORT=2525 \
        -e CLOUDRON_MAIL_SMTP_USERNAME=user -e CLOUDRON_MAIL_SMTP_PASSWORD=pass \
        -e CLOUDRON_MAIL_FROM="fluxer@$domain" -e CLOUDRON_MAIL_FROM_DISPLAY_NAME=Fluxer \
        -e CLOUDRON_TURN_SERVER=turn.smoke.test -e CLOUDRON_TURN_PORT=3478 \
        -e CLOUDRON_TURN_TLS_PORT=5349 -e CLOUDRON_TURN_SECRET=smoke-test-secret \
        -e CLOUDRON_OIDC_ISSUER=https://auth.smoke.test/openid \
        -e CLOUDRON_OIDC_CLIENT_ID=smoke -e CLOUDRON_OIDC_CLIENT_SECRET=smoke-secret \
        -e CLOUDRON_OIDC_PROVIDER_NAME=Cloudron \
        -e VOICE_TCP_PORT=7881 -e VOICE_UDP_PORT=7882 \
        "$1" >/dev/null

    echo "==> Waiting for Fluxer (up to ${timeout_s}s)"
    deadline=$((SECONDS + timeout_s))
    until docker exec "$name" fluxerd health >/dev/null 2>&1; do
        if [[ "$(docker inspect -f '{{.State.Running}}' "$name")" != "true" ]]; then
            fail "container exited during startup"
        fi
        if ((SECONDS > deadline)); then
            fail "Fluxer was not healthy after ${timeout_s}s"
        fi
        sleep 5
    done
}

# Calls the Fluxer API as the app's domain: api <path> [curl options]
api() {
    curl -sS --fail-with-body -H "Host: $domain" -H "Content-Type: application/json" \
        "http://127.0.0.1:${port}/api$1" "${@:2}"
}

trap cleanup EXIT

docker network create "$name-net" >/dev/null
docker volume create "$name-data" >/dev/null

echo "==> Starting PostgreSQL"
docker run -d --name "$name-pg" --network "$name-net" --network-alias postgresql \
    -e POSTGRES_PASSWORD=root postgres:18 >/dev/null
for _ in $(seq 1 30); do
    docker exec "$name-pg" pg_isready -U postgres >/dev/null 2>&1 && break
    sleep 2
done
docker exec "$name-pg" psql -qU postgres \
    -c "CREATE USER app WITH PASSWORD 'apppw';" \
    -c "CREATE DATABASE appdb OWNER app;" >/dev/null

if [[ -n "$previous" ]]; then
    start_app "$previous"

    echo "==> Creating an account to carry through the update"
    link=$(docker exec "$name" fluxerd users create smoketest --email "smoketest@$domain" --admin) \
        || fail "could not create an account on the previous version"
    session=$(api /auth/reset -d "{\"token\":\"${link##*token=}\",\"password\":\"smoke-$(openssl rand -hex 12)\"}") \
        || fail "could not sign in on the previous version: $session"
    session=$(python3 -c 'import json, sys; print(json.loads(sys.argv[1])["token"])' "$session") \
        || fail "signing in on the previous version returned no session"

    echo "==> Updating to $image"
    docker stop -t 60 "$name" >/dev/null
    docker rm "$name" >/dev/null
fi

# Settings a shell would choke on or expand, and one that must not get through.
docker run --rm -i -v "$name-data:/app/data" --entrypoint sh "$image" -c 'cat > /app/data/cloudron.env' <<'EOF'
# Smoke test
FLUXER_EMAIL_FROM_NAME=Smoke $HOME $(id) & Test
FLUXER_SSO_DISPLAY_NAME="Two words"
SMOKE_NOT_A_SETTING=1
EOF
start_app "$image"

echo "==> Checking endpoints"
code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${port}/_health")
[[ "$code" == 200 ]] || fail "/_health returned $code"

info=$(curl -fsS -H "Host: $domain" "http://127.0.0.1:${port}/.well-known/fluxer") \
    || fail "/.well-known/fluxer did not answer"
python3 - "$info" <<'EOF' || fail "instance settings do not match the Cloudron wiring"
import json, sys
info = json.loads(sys.argv[1])
checks = {
    "voice enabled": info["features"]["voice_enabled"],
    "email enabled": info["features"]["emails_enabled"],
    "API on app domain": info["endpoints"]["api"] == "https://fluxer.smoke.test/api",
}
for label, ok in checks.items():
    print(f"    {'ok  ' if ok else 'FAIL'} {label}")
sys.exit(0 if all(checks.values()) else 1)
EOF

# The dummy issuer can't be reached, so Fluxer reports SSO as unavailable;
# check that start.sh handed the settings to fluxerd instead.
app_env=$(docker exec -u 65532:65532 "$name" sh -c 'for f in /proc/[0-9]*/environ; do { tr "\0" "\n" < "$f"; } 2>/dev/null; done; true' | sort -u)
for want in FLUXER_SSO_ENABLED=true FLUXER_SSO_ISSUER=https://auth.smoke.test/openid; do
    grep -qx "$want" <<<"$app_env" || fail "fluxerd did not get $want"
done
echo "    ok   single sign-on settings passed to fluxerd"

for want in 'FLUXER_EMAIL_FROM_NAME=Smoke $HOME $(id) & Test' 'FLUXER_SSO_DISPLAY_NAME=Two words'; do
    grep -qxF "$want" <<<"$app_env" || fail "cloudron.env was not read as plain text: no $want"
done
[[ "$(docker logs "$name" 2>&1)" == *"SMOKE_NOT_A_SETTING is not a Fluxer setting"* ]] \
    || fail "cloudron.env accepted something that is not a Fluxer setting"
echo "    ok   cloudron.env read as plain text"

if docker exec "$name" sh -c 'test -d /app/data/postgres'; then
    fail "bundled PostgreSQL started instead of the addon database"
fi
tables=$(docker exec "$name-pg" psql -U postgres -d appdb -Atc \
    "select count(*) from pg_tables where schemaname not in ('pg_catalog','information_schema')")
((tables > 0)) || fail "no tables were created in the addon database"

if [[ -n "$previous" ]]; then
    account=$(api /users/@me -H "Authorization: $session") \
        || fail "the account or its session did not survive the update: $account"
    [[ "$account" == *'"username":"smoketest"'* ]] || fail "the account changed in the update: $account"
    echo "    ok   account and session survived the update"
fi

echo "==> Smoke test passed"
