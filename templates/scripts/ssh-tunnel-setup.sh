#!/usr/bin/env bash
#
# Prepares a GitHub-hosted runner to reach the server's sshd through that server's
# Cloudflare Tunnel: installs a pinned, checksum-verified cloudflared, writes the
# deploy key, the pinned host keys and an ssh config entry "server" whose
# ProxyCommand is `cloudflared access ssh` with the Access service token.
#
# Inputs (environment, all required):
#   SSH_TUNNEL_HOSTNAME     public hostname of the server's Access SSH application
#   SSH_KNOWN_HOSTS         known_hosts lines for that hostname (the server's real host keys)
#   SSH_USER                the Forge site user (e.g. prd-example)
#   SSH_PRIVATE_KEY         that site user's deploy key (OpenSSH format)
#   CF_ACCESS_CLIENT_ID     Access service token client id
#   CF_ACCESS_CLIENT_SECRET Access service token client secret
#   CLOUDFLARED_VERSION, CLOUDFLARED_SHA256   pinned release and its linux-amd64 digest
#
# Secrets go to files under $HOME with mode 0600, never to a command line, and are
# removed by ssh-tunnel-cleanup.sh. StrictHostKeyChecking is on: a host key that is
# not in SSH_KNOWN_HOSTS stops the connection.

set -Eeuo pipefail

fail() {
    echo "ssh-tunnel-setup: $*" >&2
    exit 1
}

for name in SSH_TUNNEL_HOSTNAME SSH_KNOWN_HOSTS SSH_USER SSH_PRIVATE_KEY \
    CF_ACCESS_CLIENT_ID CF_ACCESS_CLIENT_SECRET CLOUDFLARED_VERSION CLOUDFLARED_SHA256; do
    [ -n "${!name:-}" ] || fail "${name} is empty (set it as a secret or variable of this environment)"
done
[[ $SSH_TUNNEL_HOSTNAME =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$ ]] || fail "SSH_TUNNEL_HOSTNAME is not a host name"
[[ $SSH_USER =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || fail "SSH_USER is not a user name"
[[ $CLOUDFLARED_VERSION =~ ^[0-9]{4}\.[0-9]{1,2}\.[0-9]{1,3}$ ]] || fail "CLOUDFLARED_VERSION must look like 2026.10.7"
[[ $CLOUDFLARED_SHA256 =~ ^[0-9a-f]{64}$ ]] || fail "CLOUDFLARED_SHA256 must be 64 hex characters"

bin="${HOME}/.local/bin"
conf="${HOME}/.config/forge-deploy"
mkdir -p "$bin" "$conf" "${HOME}/.ssh"
chmod 0700 "$conf" "${HOME}/.ssh"

# cloudflared: one pinned binary from the official release, verified before use.
url="https://github.com/cloudflare/cloudflared/releases/download/${CLOUDFLARED_VERSION}/cloudflared-linux-amd64"
curl -fsSL --retry 3 --retry-delay 2 -o "${bin}/cloudflared.download" "$url"
echo "${CLOUDFLARED_SHA256}  ${bin}/cloudflared.download" | sha256sum -c --quiet - ||
    fail "cloudflared ${CLOUDFLARED_VERSION} does not match the pinned sha256"
mv -f "${bin}/cloudflared.download" "${bin}/cloudflared"
chmod 0755 "${bin}/cloudflared"
"${bin}/cloudflared" --version >&2

# Access service token: read by the proxy wrapper from a 0600 file. cloudflared
# takes TUNNEL_SERVICE_TOKEN_ID / TUNNEL_SERVICE_TOKEN_SECRET from the environment.
(
    umask 077
    {
        printf 'export TUNNEL_SERVICE_TOKEN_ID=%q\n' "$CF_ACCESS_CLIENT_ID"
        printf 'export TUNNEL_SERVICE_TOKEN_SECRET=%q\n' "$CF_ACCESS_CLIENT_SECRET"
    } >"${conf}/access.env"
    printf '%s\n' "$SSH_PRIVATE_KEY" | tr -d '\r' >"${HOME}/.ssh/deploy_key"
)
chmod 0600 "${conf}/access.env" "${HOME}/.ssh/deploy_key"
ssh-keygen -y -P "" -f "${HOME}/.ssh/deploy_key" >/dev/null 2>&1 || fail "SSH_PRIVATE_KEY is not a readable, passphrase-less OpenSSH private key"

cat >"${bin}/access-proxy" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
# shellcheck disable=SC1091
. "${HOME}/.config/forge-deploy/access.env"
exec "${HOME}/.local/bin/cloudflared" access ssh --hostname "$1"
EOF
chmod 0755 "${bin}/access-proxy"

# Host keys: only lines for the tunnel hostname are kept.
printf '%s\n' "$SSH_KNOWN_HOSTS" | tr -d '\r' |
    awk -v h="$SSH_TUNNEL_HOSTNAME" '$1 == h || index("," $1 ",", "," h ",") { print }' >"${HOME}/.ssh/known_hosts_server"
[ -s "${HOME}/.ssh/known_hosts_server" ] || fail "SSH_KNOWN_HOSTS has no line for ${SSH_TUNNEL_HOSTNAME}"
chmod 0644 "${HOME}/.ssh/known_hosts_server"

cat >>"${HOME}/.ssh/config" <<EOF

Host server
    HostName ${SSH_TUNNEL_HOSTNAME}
    HostKeyAlias ${SSH_TUNNEL_HOSTNAME}
    User ${SSH_USER}
    IdentityFile ${HOME}/.ssh/deploy_key
    IdentitiesOnly yes
    UserKnownHostsFile ${HOME}/.ssh/known_hosts_server
    GlobalKnownHostsFile /dev/null
    StrictHostKeyChecking yes
    UpdateHostKeys no
    CheckHostIP no
    BatchMode yes
    PasswordAuthentication no
    KbdInteractiveAuthentication no
    ForwardAgent no
    ConnectTimeout 30
    ServerAliveInterval 15
    ServerAliveCountMax 8
    LogLevel ERROR
    ProxyCommand ${bin}/access-proxy %h
    # remote-run.sh opens several short sessions; they share one tunnelled connection.
    ControlMaster auto
    ControlPath ${HOME}/.ssh/cm-server-%C
    ControlPersist 120
EOF
chmod 0600 "${HOME}/.ssh/config"

# The tunnel can take a moment after a cold start; three tries.
for attempt in 1 2 3; do
    if ssh server true; then
        echo "server reachable as ${SSH_USER} through ${SSH_TUNNEL_HOSTNAME}" >&2
        exit 0
    fi
    echo "ssh attempt ${attempt} failed; retrying" >&2
    sleep $((attempt * 5))
done
fail "could not reach the server through the tunnel (Access service token, deploy key or host key)"
