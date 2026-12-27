#!/usr/bin/env bash
set -euo pipefail

git init -q
git fetch --no-tags https://github.com/MetaCubeX/mihomo.git "$ALPHA"
git checkout --detach "$ALPHA"
git fetch --no-tags https://github.com/vernesong/mihomo.git "$SMART"
git -c user.name=builder -c user.email=builder@localhost merge --no-commit --no-ff "$SMART"

# Smart f84b908 uses the earlier one-argument TLS API.
if grep -Fq 'tls.BuildWebsocketHandshakeState(uConn)' adapter/adapter.go; then
  git apply .ci/patches/smart.patch
fi
git apply .ci/patches/updater.patch
git apply .ci/patches/dialer-provider.patch
cp -R .ci/overlay/. .
