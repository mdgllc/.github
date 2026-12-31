#!/usr/bin/env bash
#
# Installs WordPress on the empty database in .env, then loads real pages.
# Set THEME, and add the pages that use the site's own templates.

set -uo pipefail
cd "$(dirname "$0")/../.."

THEME=example
wp() { php -d error_reporting=22527 vendor/wp-cli/wp-cli/php/boot-fs.php "$@"; }
tmp=$(mktemp -d)

set -e
wp core install --url=http://localhost --title=CI --admin_user=ci --admin_email=ci@example.com \
  --admin_password="$(openssl rand -hex 16)" --skip-email
wp plugin activate --all
wp theme activate "$THEME"
wp rewrite structure '/%postname%/'
set +e

php -S 127.0.0.1:8080 -t web .github/scripts/router.php > "$tmp/server.log" 2>&1 &
server=$!
trap 'kill $server; rm -rf "$tmp"' EXIT
sleep 3

fail=0
check() { # check <expected code> <path>
  local code
  code=$(curl -s -o "$tmp/page.html" -w '%{http_code}' -H 'Host: localhost' "http://127.0.0.1:8080$2")
  echo "$2 -> $code (expected $1)"
  if [ "$code" != "$1" ] || grep -qiE 'Fatal error|Parse error|critical error' "$tmp/page.html"; then
    echo "::error::$2 returned $code, expected $1 (or the page shows a PHP error)"
    fail=1
  fi
}

check 200 /
check 200 /hello-world/
check 404 /this-page-does-not-exist/
check 200 /wp-login.php

if grep -hE 'PHP (Fatal|Parse) error' "$tmp/server.log" logs/debug.log 2>/dev/null; then
  echo "::error::PHP fatal error while serving pages"
  fail=1
fi
[ "$fail" = 0 ] || tail -40 "$tmp/server.log"
exit $fail
