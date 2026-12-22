#!/usr/bin/env bash
# Makes a patched copy of sing-box (core/patched/sing-box) for the build: the groups of the multi-server mode
# ("site-*" and "ai-*") keep a latency history of their own. Stock sing-box has one history for every group, keyed by
# the server: a site group's test of a page overwrote what the main Auto chose by (and the main Auto's results were
# taken as the site's), so Auto jumped from server to server.
set -euo pipefail
cd "$(dirname "$0")"
SINGBOX=v1.14.10
if [[ -d C:/dev/tools/gopath/pkg/mod ]]; then
  MODCACHE="${GOMODCACHE:-C:/dev/tools/gopath/pkg/mod}"
else
  MODCACHE="${GOMODCACHE:-$(go env GOMODCACHE)}"
fi
SRC="$MODCACHE/github.com/sagernet/sing-box@$SINGBOX"
# (elsewhere than the author's machine the module may not be fetched yet)
if [[ ! -d "$SRC" ]]; then
  go mod download "github.com/sagernet/sing-box@$SINGBOX"
fi
PY_BIN=python
command -v python >/dev/null 2>&1 || PY_BIN=python3
rm -rf patched
mkdir -p patched
cp -r "$SRC" patched/sing-box
chmod -R u+w patched/sing-box
"$PY_BIN" - <<'PY'
p='patched/sing-box/protocol/group/urltest.go'
s=open(p,encoding='utf8').read()
assert '\t"net"\n' in s
s=s.replace('\t"net"\n','\t"net"\n\t"strings"\n',1)
a="\t\ts.group = group\n"
assert a in s
s=s.replace(a,a+'\t\tif strings.HasPrefix(s.Tag(), "site-") || strings.HasPrefix(s.Tag(), "ai-") {\n\t\t\tgroup.history = urltest.NewHistoryStorage()\n\t\t}\n',1)
open(p,'w',encoding='utf8').write(s)
PY
cp smart/urltest_smart.go patched/sing-box/protocol/group/urltest_smart.go
cp smart/urltest_smart_test.go patched/sing-box/protocol/group/urltest_smart_test.go
"$PY_BIN" smart/apply.py
"$PY_BIN" xhttp/apply.py
"$PY_BIN" timeout/apply.py
"$PY_BIN" pin/apply.py
"$PY_BIN" tcpping/apply.py
echo patched
