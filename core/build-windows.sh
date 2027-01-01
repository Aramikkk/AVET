#!/usr/bin/env bash
# Builds AVET's core for Windows: the same patched sing-box as on the phone, as a program of its own
# (core/bin/avet-core.exe), run by the Windows app.
set -euo pipefail
if [[ -f /c/dev/tools/env.sh ]]; then
  . /c/dev/tools/env.sh
  export PATH="/c/dev/tools/go/bin:$PATH"
  export GOPATH="C:/dev/tools/gopath" GOMODCACHE="C:/dev/tools/gopath/pkg/mod" GOCACHE="C:/dev/tools/gocache"
  export GOTOOLCHAIN=go1.27.3
fi
export GOFLAGS="${GOFLAGS:--mod=mod}" CGO_ENABLED=0 GOOS=windows GOARCH=amd64
TAGS=with_gvisor,with_quic,with_wireguard,with_utls,with_clash_api,badlinkname,tfogo_checklinkname0,grpcnotrace
cd "$(dirname "$0")"
bash ./patch-singbox.sh
mkdir -p bin
( cd patched/sing-box && go build -tags="$TAGS" -trimpath -ldflags="-w -s -checklinkname=0 -buildid=" \
    -o ../../bin/avet-core.exe ./cmd/sing-box )
ls -la bin/avet-core.exe
