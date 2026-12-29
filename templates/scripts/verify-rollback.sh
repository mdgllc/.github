#!/usr/bin/env bash
#
# Refuses a rollback to anything but a full commit sha that is on the branch checked out here.

set -euo pipefail

[[ ${COMMIT:-} =~ ^[0-9a-f]{40}$ ]] || { echo "::error::Give the full 40-character commit sha."; exit 1; }
git merge-base --is-ancestor "$COMMIT" HEAD 2>/dev/null ||
    { echo "::error::$COMMIT is not on ${GITHUB_REF_NAME}, so it was never deployed there."; exit 1; }
git --no-pager log -1 --format='Rolling back to %h: %s' "$COMMIT"
