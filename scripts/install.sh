#!/usr/bin/env bash
# Fetch everything the museum needs: Go, the gno v1.8.0 toolchain, and the
# GNOROOT the gno CLI requires. Nothing is installed system-wide.
#
#   ./scripts/install.sh
#   source ~/.cutpurse/env.sh
#   gno test ./realms/e2e -v
set -euo pipefail

ROOT="${CUTPURSE_HOME:-$HOME/.cutpurse}"
GO_VERSION="${GO_VERSION:-1.25.14}"
GO_SHA256="${GO_SHA256:-a21ae5633a269bcd7e90cf767e48225633795e99d831742cbf3397064fee7712}"
GNO_VERSION="${GNO_VERSION:-v1.8.0}"

mkdir -p "$ROOT/bin"

if ! command -v go >/dev/null 2>&1 && [ ! -x "$ROOT/go/bin/go" ]; then
  echo "==> go $GO_VERSION"
  curl -sSL -o "$ROOT/go.tar.gz" "https://go.dev/dl/go${GO_VERSION}.linux-amd64.tar.gz"
  echo "${GO_SHA256}  $ROOT/go.tar.gz" | sha256sum -c -
  tar -C "$ROOT" -xzf "$ROOT/go.tar.gz"
  rm -f "$ROOT/go.tar.gz"
fi

if [ ! -d "$ROOT/gno/.git" ]; then
  echo "==> gno $GNO_VERSION"
  git clone -q --depth 1 --branch "$GNO_VERSION" https://github.com/gnolang/gno "$ROOT/gno"
fi

export PATH="$ROOT/go/bin:$ROOT/bin:$PATH"

echo "==> gno, gnokey"
(cd "$ROOT/gno" && go build -trimpath -o "$ROOT/bin/gno" ./gnovm/cmd/gno)
(cd "$ROOT/gno" && go build -trimpath -o "$ROOT/bin/gnokey" ./gno.land/cmd/gnokey)

echo "==> gnodev (needs a C compiler; optional)"
if (cd "$ROOT/gno/contribs/gnodev" && go build -trimpath -o "$ROOT/bin/gnodev" .); then
  echo "    built"
else
  echo "    skipped: gnodev needs cgo, the test suite does not"
fi

cat >"$ROOT/env.sh" <<EOF
export PATH="$ROOT/bin:\$PATH"
export GNOROOT="$ROOT/gno"
EOF

echo
echo "Done. Now run:"
echo "  source $ROOT/env.sh"
echo "  gno test ./realms/e2e -v"
