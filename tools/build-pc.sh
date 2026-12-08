#!/usr/bin/env bash
# AVET for Windows: the program, its core and the installer, with the version of app/pubspec.yaml.
#   bash tools/build-pc.sh <folder for the installer>
# The program must be closed (Windows cannot overwrite a running one).
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
out="${1:?the folder for the installer}"
mkdir -p "$out"
version="$(grep -m1 '^version:' "$here/app/pubspec.yaml" | sed -E 's/version:[[:space:]]*([0-9.]+)\+([0-9]+).*/\1/')"
build="$(grep -m1 '^version:' "$here/app/pubspec.yaml" | sed -E 's/version:[[:space:]]*([0-9.]+)\+([0-9]+).*/\2/')"
[ -f "$here/core/bin/avet-core.exe" ] || bash "$here/core/build-windows.sh"
(cd "$here/app" && flutter build windows --release -t lib/main_windows.dart \
  --dart-define=AVET_VERSION="$version" --dart-define=AVET_BUILD="$build")
release="$here/app/build/windows/x64/runner/Release"
cp "$here/core/bin/avet-core.exe" "$release/avet-core.exe"
crt="$(ls -d /d/VS/BuildTools/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT | tail -1)"
iscc="${ISCC:-$LOCALAPPDATA/Programs/Inno Setup 6/ISCC.exe}"
MSYS_NO_PATHCONV=1 "$iscc" /Qp \
  /DVersion="$version" /DRelease="$(cygpath -w "$release")" /DCrt="$(cygpath -w "$crt")" \
  /DOut="$(cygpath -w "$out")" "$(cygpath -w "$here/tools/windows/avet.iss")"
ls -l "$out/AVET-Setup-$version.exe"
