#!/usr/bin/env bash
#
# Runs on the server as the site user, from the site directory, through
# .github/scripts/remote-run.sh. DEPLOY_REF is set only by a rollback.

set -Eeuo pipefail

cd "$FORGE_SITE_PATH"

if [ ! -f .env ]; then
    echo "No .env in $FORGE_SITE_PATH: set the site up first." >&2
    exit 1
fi

if [ -n "${DEPLOY_REF:-}" ]; then
    git diff --quiet HEAD || { echo "Tracked files were changed on the server; not rolling back over them." >&2; exit 1; }
    git fetch origin "$FORGE_SITE_BRANCH"
    git reset --hard "$DEPLOY_REF"
else
    git pull --ff-only origin "$FORGE_SITE_BRANCH"
fi

$FORGE_COMPOSER install --no-dev --no-interaction --prefer-dist --optimize-autoloader
