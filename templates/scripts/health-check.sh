#!/usr/bin/env bash
#
# Loads the key pages after a deploy and fails if one does not end on a 200 or shows a
# PHP error. The pages are loaded on the server itself, through the "server" ssh entry
# that ssh-tunnel-setup.sh wrote, because Cloudflare blocks GitHub's runners on some sites.
#
# Inputs (environment): SITE_URL, HEALTH_PATHS (separated by spaces), RETRY_WAIT (seconds)

set -euo pipefail

host=${SITE_URL#https://}
[[ $host =~ ^[A-Za-z0-9.-]+$ ]] || { echo "::error::SITE_URL must look like https://www.example.com"; exit 1; }
[[ $HEALTH_PATHS =~ ^/[A-Za-z0-9._/\ -]*$ ]] || { echo "::error::HEALTH_PATHS must be paths separated by spaces"; exit 1; }

# shellcheck disable=SC2029 # the values are filled in here, on the runner
if ssh server "bash -s -- $host ${RETRY_WAIT:-10} $HEALTH_PATHS" >health.txt <<'EOF'
host=$1; wait=$2; shift 2
errors='Fatal error|Parse error|critical error on this website|Error establishing a database connection'
body=$(mktemp)
trap 'rm -f "$body"' EXIT
fail=0
for path in "$@"; do
    ok=false
    for attempt in 1 2 3; do
        status=$(curl -sS -k -L --max-redirs 5 --max-time 30 -o "$body" -w '%{http_code}' \
            --resolve "$host:443:127.0.0.1" --resolve "$host:80:127.0.0.1" -H 'Cache-Control: no-cache' \
            -A 'Deploy health check' "https://$host$path?deploy-check=$(date +%s)")
        if [ "$status" = 200 ] && ! grep -qE "$errors" "$body"; then
            ok=true
            break
        fi
        [ "$attempt" = 3 ] || sleep "$wait"
    done
    if $ok; then
        echo "- $path: OK"
    else
        echo "- $path: FAILED, HTTP ${status:-000} $(grep -oE "$errors" "$body" | head -n 1)"
        fail=1
    fi
done
exit $fail
EOF
then
    tee -a "$GITHUB_STEP_SUMMARY" <health.txt
else
    cat health.txt
    echo "::error::$SITE_URL is unhealthy after the deploy."
    exit 1
fi
