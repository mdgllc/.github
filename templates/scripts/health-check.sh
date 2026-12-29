#!/usr/bin/env bash
#
# Loads the key pages after a deploy and fails if one does not answer 200 or shows a
# PHP error. When Cloudflare challenges the runner, the page is loaded on the server
# itself, through the "server" ssh entry that ssh-tunnel-setup.sh wrote.
#
# Inputs (environment): SITE_URL, HEALTH_PATHS (separated by spaces), RETRY_WAIT (seconds)

set -uo pipefail

host=${SITE_URL#https://}
errors='Fatal error|Parse error|critical error on this website|Error establishing a database connection'
body=$(mktemp)
headers=$(mktemp)
trap 'rm -f "$body" "$headers"' EXIT

load() { # load <path>: sets status, fills $body
    local url="$SITE_URL$1?deploy-check=${GITHUB_SHA:0:12}-$GITHUB_RUN_ID-$attempt"
    status=$(curl -sS -L --max-redirs 5 -o "$body" -D "$headers" -w '%{http_code}' --max-time 30 \
        -H 'Cache-Control: no-cache' -A "Deploy health check (GitHub Actions; $GITHUB_REPOSITORY)" "$url")
    if grep -qi '^cf-mitigated: challenge' "$headers"; then
        echo "Cloudflare challenged this runner; loading $1 on the server."
        ssh server "curl -sSkL --max-redirs 5 --max-time 30 -w '\n%{http_code}' --resolve '$host:443:127.0.0.1' '$url'" </dev/null >"$body"
        status=$(tail -n 1 "$body")
    fi
}

read -r -a paths <<<"$HEALTH_PATHS"
fail=0
for path in "${paths[@]}"; do
    ok=false
    for attempt in 1 2 3; do
        load "$path"
        if [ "$status" = 200 ] && ! grep -qE "$errors" "$body"; then
            ok=true
            break
        fi
        echo "$path attempt $attempt: HTTP ${status:-000}"
        sleep "${RETRY_WAIT:-15}"
    done
    if $ok; then
        echo "- $path: OK" | tee -a "$GITHUB_STEP_SUMMARY"
    else
        echo "::error::$SITE_URL$path is unhealthy after the deploy (HTTP ${status:-000} or PHP error text)."
        fail=1
    fi
done
exit $fail
