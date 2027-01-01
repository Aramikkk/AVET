#!/usr/bin/env bash
# Builds AVET's core for Android: sing-box's libbox plus our avcore layer, as one AAR.
# On the author's machine the tools under C:/dev/tools are used; elsewhere the usual environment (ANDROID_HOME, Go and
# gomobile on PATH; ANDROID_NDK_HOME, or the newest NDK under ANDROID_HOME/ndk).
set -euo pipefail
if [[ -f /c/dev/tools/env.sh ]]; then
  . /c/dev/tools/env.sh
  export PATH="/c/dev/tools/go/bin:/c/dev/tools/gopath/bin:$PATH"
  export GOPATH="C:/dev/tools/gopath" GOMODCACHE="C:/dev/tools/gopath/pkg/mod" GOCACHE="C:/dev/tools/gocache"
  export GOTOOLCHAIN=go1.27.3
  export ANDROID_NDK_HOME="$ANDROID_HOME/ndk/28.2.13676358"
fi
export ANDROID_HOME="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [[ -z "${ANDROID_HOME}" ]]; then
  echo "Error: ANDROID_HOME (or ANDROID_SDK_ROOT) is not set." >&2
  exit 1
fi
if [[ -z "${ANDROID_NDK_HOME:-}" && -d "${ANDROID_HOME}/ndk" ]]; then
  ANDROID_NDK_HOME="$(ls -d "${ANDROID_HOME}"/ndk/* 2>/dev/null | sort -V | tail -n 1 || true)"
fi
if [[ -z "${ANDROID_NDK_HOME:-}" || ! -d "${ANDROID_NDK_HOME}" ]]; then
  echo "Error: ANDROID_NDK_HOME is not set or does not exist." >&2
  exit 1
fi
export ANDROID_NDK_HOME
export GOFLAGS="${GOFLAGS:--mod=mod}"
export CGO_LDFLAGS="-O2 -g -s -w -Wl,-z,max-page-size=16384"
TAGS=with_gvisor,with_quic,with_wireguard,with_utls,with_clash_api,badlinkname,tfogo_checklinkname0,grpcnotrace
cd "$(dirname "$0")"
# bin/avcore.aar is for arm64; "ABI=arm bash build-android.sh" makes bin/avcore-arm.aar for 32-bit phones (AVET Mini).
ABI="${ABI:-arm64}"
OUT=bin/avcore.aar
if [[ "$ABI" != arm64 ]]; then OUT="bin/avcore-$ABI.aar"; fi
bash ./patch-singbox.sh
mkdir -p bin
gomobile bind -v -androidapi=24 -javapkg=app.avet -libname=avcore \
  -tags="$TAGS" -trimpath -ldflags="-w -s -checklinkname=0 -buildid=" \
  -target="android/$ABI" \
  -o "$OUT" github.com/sagernet/sing-box/experimental/libbox ./avcore
ls -la "$OUT"
