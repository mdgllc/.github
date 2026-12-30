#!/usr/bin/env bash
#
# Refuses a rollback to anything but a full commit sha that was itself on the branch checked out
# here and has the files the deploy needs (REQUIRED_FILES, separated by spaces).

set -euo pipefail

[[ ${COMMIT:-} =~ ^[0-9a-f]{40}$ ]] || { echo "::error::Give the full 40-character commit sha."; exit 1; }
# --first-parent leaves out the commits inside a merged branch, which were never deployed on their own
[[ $(git rev-list --first-parent HEAD) == *"$COMMIT"* ]] ||
    { echo "::error::$COMMIT was never deployed from ${GITHUB_REF_NAME}. Pick a commit or merge made on that branch itself."; exit 1; }
for file in ${REQUIRED_FILES:?}; do
    git cat-file -e "$COMMIT:$file" 2>/dev/null ||
        { echo "::error::$COMMIT has no $file, so this deploy cannot put it back."; exit 1; }
done
git --no-pager log -1 --format='Rolling back to %h: %s' "$COMMIT"
