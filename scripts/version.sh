#!/usr/bin/env bash
set -euo pipefail

# Identify the source recipe shared by all targets, independently of the Actions run.
cd "$(dirname "$0")/.."
for revision in "$ALPHA" "$SMART" "$SS2022_COMMIT"; do
  [[ $revision =~ ^[0-9a-f]{40}$ ]]
done
{
  printf 'Alpha=%s\nSmart=%s\nSS2022=%s\n' "$ALPHA" "$SMART" "$SS2022_COMMIT"
  printf 'Go=%s\nNDK=%s\n' "$GO_VERSION" "$NDK_VERSION"
  git ls-tree -r HEAD -- overlay patches scripts/prepare.sh scripts/build.sh
} | sha256sum | cut -c1-12 | sed 's/^/alpha-/'
