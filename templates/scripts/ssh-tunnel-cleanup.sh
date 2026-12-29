#!/usr/bin/env bash
#
# Removes what ssh-tunnel-setup.sh wrote (deploy key, Access token file, ssh config).
# GitHub-hosted runners are discarded after the job; this is for the case where
# they are not, and it runs with `if: always()`.

set -uo pipefail

ssh -O exit server >/dev/null 2>&1 || true

rm -f "${HOME}/.ssh/deploy_key" "${HOME}/.ssh/known_hosts_server" \
    "${HOME}/.config/forge-deploy/access.env" "${HOME}/.local/bin/access-proxy"
if [ -f "${HOME}/.ssh/config" ]; then
    awk 'BEGIN { skip = 0 } /^Host / { skip = ($2 == "server") } !skip { print }' "${HOME}/.ssh/config" >"${HOME}/.ssh/config.tmp" &&
        mv -f "${HOME}/.ssh/config.tmp" "${HOME}/.ssh/config"
fi
exit 0
