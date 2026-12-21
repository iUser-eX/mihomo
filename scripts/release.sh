#!/usr/bin/env bash
set -euo pipefail
test "$VERSION" = "$(bash ../.ci/scripts/version.sh)"
binaries=(mihomo-windows-amd64-v3.exe mihomo-linux-amd64-v3 mihomo-linux-arm64 mihomo-android-arm64-v8)
archives=()
printf '%s\n' "$VERSION" > version.txt
for binary in "${binaries[@]}"; do
  test "$(sha256sum "$binary")" = "$(cat "$binary.sha256")"
  if [[ $binary == *.exe ]]; then
    archive="${binary%.exe}-$VERSION.zip"
    zip -j "$archive" "$binary"
    unzip -p "$archive" | cmp - "$binary"
  else
    archive="$binary-$VERSION.gz"
    # The native updater looks up the extracted file by its original basename.
    gzip -N -c "$binary" > "$archive"
    test "$(gzip -N -l "$archive" | awk 'NR==2 {print $4}')" = "$binary"
    gzip -dc "$archive" | cmp - "$binary"
  fi
  archives+=("$archive")
done
printf '# %s %s\n' "$VERSION" "$BUILD_ID" > SHA256SUMS
sha256sum "${binaries[@]}" "${archives[@]}" >> SHA256SUMS
sha256sum --check SHA256SUMS
git init -q
git remote add origin "https://github.com/$GITHUB_REPOSITORY.git"
gh auth setup-git
git fetch --no-tags https://github.com/MetaCubeX/mihomo.git refs/heads/Alpha
# Only publish the current upstream tip, even when retrying a previous run.
test "$(git rev-parse FETCH_HEAD)" = "$ALPHA"
test "$(git ls-remote https://github.com/vernesong/mihomo.git refs/heads/Alpha | cut -f1)" = "$SMART"
test "$(git ls-remote origin refs/heads/main | cut -f1)" = "$GITHUB_SHA"
test "$(git ls-remote origin refs/heads/build | cut -f1)" = "$SOURCE_SHA"
old=$(git ls-remote origin "refs/tags/$CHANNEL" | cut -f1)
if [[ -n $old ]] && ! git merge-base --is-ancestor "$old" "$ALPHA" 2>/dev/null; then
  # A rewritten upstream commit may be absent from the new history.
  git fetch --no-tags origin refs/heads/Alpha
  test "$(git rev-parse FETCH_HEAD)" = "$old"
  previous=$(gh release view "$CHANNEL" --json body --jq .body)
  [[ $previous == *"github.com/MetaCubeX/mihomo/commit/$old)"* ]]
  git merge-base "$old" "$ALPHA" > /dev/null
  if git merge-base --is-ancestor "$ALPHA" "$old"; then
    echo '::error::Refusing to roll Alpha back to an earlier ancestor.'
    exit 1
  fi
fi
repo="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY"
notes="Windows amd64-v3 · Linux amd64-v3 / arm64 · Android arm64-v8

[Alpha ${ALPHA:0:7}](https://github.com/MetaCubeX/mihomo/commit/$ALPHA) · [Smart ${SMART:0:7}](https://github.com/vernesong/mihomo/commit/$SMART) · [SS2022 ${SS2022_COMMIT:0:7}](https://github.com/iUser-eX/sing-shadowsocks2/commit/$SS2022_COMMIT) · [Patches ${SOURCE_SHA:0:7}]($repo/commit/$SOURCE_SHA)

[Trigger]($repo/blob/$GITHUB_SHA/.github/workflows/build.yml) · [Workflow]($repo/blob/$SOURCE_SHA/.github/workflows/alpha.yml) · [Build]($repo/actions/runs/$GITHUB_RUN_ID/attempts/${BUILD_ID#*.})"
OLD_ALPHA="$old" NOTES="$notes" python3 ../.ci/scripts/publish.py
printf '### %s\n\n%s\n' "$VERSION" "$notes" >> "$GITHUB_STEP_SUMMARY"
