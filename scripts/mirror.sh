#!/usr/bin/env bash
set -euo pipefail

[[ $GITHUB_REPOSITORY == iUser-eX/mihomo && $GITHUB_REF == refs/heads/main ]]
[[ $ALPHA =~ ^[0-9a-f]{40}$ && $CHANNEL == Prerelease-Alpha ]]
branch=refs/heads/Alpha
tag="refs/tags/$CHANNEL"
upstream=https://github.com/MetaCubeX/mihomo.git

check_release() {
  local body
  body=$(gh api "repos/$GITHUB_REPOSITORY/releases/tags/$CHANNEL" --jq '.body')
  if [[ $body != *"(https://github.com/MetaCubeX/mihomo/commit/$ALPHA)"* ]]; then
    echo '::error::The release now points to a different Alpha revision.'
    exit 1
  fi
}

check_release
refs=$(git ls-remote origin "$branch" "$tag")
old_branch=$(awk -v ref="$branch" '$2 == ref {print $1}' <<< "$refs")
old_tag=$(awk -v ref="$tag" '$2 == ref {print $1}' <<< "$refs")
if [[ $old_branch == "$ALPHA" && $old_tag == "$ALPHA" ]]; then
  echo "Alpha and $CHANNEL already point to $ALPHA." >> "$GITHUB_STEP_SUMMARY"
  exit 0
fi

gh auth setup-git
git fetch --no-tags "$upstream" "$branch"
test "$(git rev-parse FETCH_HEAD)" = "$ALPHA"
for previous in "$old_branch" "$old_tag"; do
  if [[ -n $previous ]] && ! git merge-base --is-ancestor "$previous" "$ALPHA"; then
    echo "::error::Review divergent mirror revision $previous before updating Alpha."
    exit 1
  fi
done

# Authorize changed workflow files on an isolated branch. Only GITHUB_TOKEN
# pushes Alpha, so upstream push workflows cannot publish over our packages.
if [[ $old_branch != "$ALPHA" ]] &&
    { [[ -z $old_branch ]] || ! git diff --quiet "$old_branch" "$ALPHA" -- .github/workflows; }; then
  if [[ -z $WORKFLOW_TOKEN ]]; then
    echo '::error::Upstream workflows changed. Configure ALPHA_WORKFLOW_TOKEN in alpha-mirror and retry the mirror job.'
    exit 1
  fi
  staging="refs/heads/alpha-workflows-$GITHUB_RUN_ID-$GITHUB_RUN_ATTEMPT"
  commit=$(git -c user.name='github-actions[bot]' -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
    commit-tree "$ALPHA^{tree}" -p "$ALPHA" -m 'Stage upstream workflows for Alpha [skip ci]')
  GH_TOKEN="$WORKFLOW_TOKEN" git push --force-with-lease="$staging:" origin "$commit:$staging"
  trap 'git push --force-with-lease="$staging:$commit" origin ":$staging"' EXIT
fi

check_release
git push --atomic --force-with-lease="$branch:$old_branch" --force-with-lease="$tag:$old_tag" \
  origin "$ALPHA:$branch" "$ALPHA:$tag"
refs=$(git ls-remote origin "$branch" "$tag")
test "$(grep -c "^$ALPHA[[:space:]]" <<< "$refs")" = 2
echo "Synced Alpha and $CHANNEL to $ALPHA." >> "$GITHUB_STEP_SUMMARY"
