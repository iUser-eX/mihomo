#!/usr/bin/env bash
set -euo pipefail
test "$(git -C local-ss2022 rev-parse HEAD)" = "$SS2022_COMMIT"
module=github.com/metacubex/sing-shadowsocks2
version=$(go list -mod=readonly -m -f '{{.Version}}' "$module")
if [[ $version != v0.2.8 ]]; then
  echo "::error::Review the SS2022 backport against $module $version before publishing."
  exit 1
fi
go mod edit -replace="$module@$version=./local-ss2022"
test "$(go list -m -f '{{.Replace.Dir}}' "$module")" = "$PWD/local-ss2022"
go version
cp /etc/ssl/certs/ca-certificates.crt component/ca/ca-certificates.crt
package=github.com/metacubex/mihomo/constant
built=$(date -u)
if [[ $GOARCH == amd64 ]]; then export GOAMD64=v3; fi
if [[ $GOOS == android ]]; then
  export CC="$NDK_PATH/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android34-clang"
  export CGO_ENABLED=1
  link_flags=''
else
  export CGO_ENABLED=0
  link_flags='-extldflags --static'
fi
go build -mod=readonly -tags with_gvisor -trimpath -o "$BINARY" \
  -ldflags "$link_flags -X '$package.Version=$VERSION' -X '$package.BuildTime=$built' -w -s -buildid=" .
go mod verify
go version -m "$BINARY" > build-info.txt
grep -F "GOOS=$GOOS" build-info.txt
grep -F "GOARCH=$GOARCH" build-info.txt
grep -F "CGO_ENABLED=$CGO_ENABLED" build-info.txt
if [[ $GOARCH == amd64 ]]; then grep -F 'GOAMD64=v3' build-info.txt; fi
grep -F 'github.com/vernesong/leaves' build-info.txt
grep -F './local-ss2022' build-info.txt
if [[ $GOOS == linux && $GOARCH == amd64 ]]; then
  go test -mod=readonly -tags with_gvisor ./component/proxydialer ./config
  go test -mod=readonly -tags with_gvisor ./component/updater -run '^TestAlphaManifest$'
  "./$BINARY" -v | grep -F "Mihomo Meta $VERSION linux amd64"
fi
sha256sum "$BINARY" > "$BINARY.sha256"
