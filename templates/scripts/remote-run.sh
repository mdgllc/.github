#!/usr/bin/env bash
#
# Runs one deploy script from THIS commit on the server, as the site user, through
# the "server" ssh entry that ssh-tunnel-setup.sh wrote.
#
#   remote-run.sh <path of the deploy script in this repository>
#
# Inputs (environment): SITE_PATH, SITE_BRANCH, PHP_VERSION (e.g. php8.3), and
# DEPLOY_REF, the commit to go back to (rollback only).
#
# The script runs with the same variables Forge gave it (FORGE_SITE_PATH,
# FORGE_SITE_BRANCH, FORGE_PHP, FORGE_COMPOSER, FORGE_PHP_FPM, FORGE_SITE_USER) and
# from the site directory, as Forge's "cd $FORGE_SITE_PATH && ..." did, so the
# Forge-era scripts run unchanged. It is copied to a private folder in the site
# user's home and run from there with stdin closed: nothing in it can read the
# rest of the script as input (sudo -S, composer, npm), and a `git reset` that
# rewrites the checkout cannot change the copy that is running. No secret is sent
# to the server.

# The single-quoted $ expressions and the ssh command strings are built here on purpose to
# expand on the server, not on the runner.
# shellcheck disable=SC2016,SC2029

set -Eeuo pipefail

fail() {
    echo "remote-run: $*" >&2
    exit 1
}

script=${1:?usage: remote-run.sh <deploy script>}
[ -f "$script" ] || fail "${script} does not exist in this commit"
for name in SITE_PATH SITE_BRANCH PHP_VERSION GITHUB_RUN_ID GITHUB_RUN_ATTEMPT; do
    [ -n "${!name:-}" ] || fail "${name} is empty"
done
[[ $SITE_PATH =~ ^/home/[a-z_][a-z0-9_-]*/[A-Za-z0-9._-]+$ ]] || fail "SITE_PATH must look like /home/<user>/<site>"
[[ $SITE_BRANCH =~ ^[A-Za-z0-9._/-]+$ ]] || fail "SITE_BRANCH is not a branch name"
[[ $PHP_VERSION =~ ^php[0-9]\.[0-9]$ ]] || fail "PHP_VERSION must look like php8.3"

[[ ${DEPLOY_REF:-} =~ ^([0-9a-f]{40})?$ ]] || fail "DEPLOY_REF must be a full commit sha"

run=".deploy-run-${GITHUB_RUN_ID}-${GITHUB_RUN_ATTEMPT}"
main=$(mktemp)
{
    echo 'set -uo pipefail'
    printf 'export FORGE_SITE_PATH=%q\n' "$SITE_PATH"
    printf 'export FORGE_SITE_BRANCH=%q\n' "$SITE_BRANCH"
    printf 'export DEPLOY_REF=%q\n' "${DEPLOY_REF:-}"
    printf 'export FORGE_PHP=%q\n' "$PHP_VERSION"
    printf 'export FORGE_COMPOSER=%q\n' "$PHP_VERSION /usr/local/bin/composer"
    printf 'export FORGE_PHP_FPM=%q\n' "${PHP_VERSION}-fpm"
    echo 'export FORGE_SITE_USER="$(id -un)"'
    printf 'D="$HOME/%s"\n' "$run"
    echo 'trap '\''rm -rf "$D"'\'' EXIT'
    echo 'cd "$FORGE_SITE_PATH" || exit 1'
    echo 'bash "$D/script.sh" </dev/null'
} >"$main"

ssh server "umask 077 && mkdir -p ~/${run}" </dev/null
ssh server "cat > ~/${run}/script.sh" <"$script"
ssh server "cat > ~/${run}/main.sh" <"$main"
rm -f "$main"

echo "Running ${script} on ${SITE_PATH} (${SITE_BRANCH}, ${PHP_VERSION})"
ssh server "bash ~/${run}/main.sh" </dev/null
