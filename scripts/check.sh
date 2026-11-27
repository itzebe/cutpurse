#!/usr/bin/env bash
# Run the museum's checker over a realm tree.
#
#   ./scripts/check.sh              # the four exhibits: 4 findings, exit 1
#   ./scripts/check.sh ./realms/x   # any realm, any tree
#   ./scripts/check.sh -json ./src  # machine-readable, for CI
#
# Exit 0 clean, 1 findings, 2 the checker could not run.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
for env in "$HOME/.cutpurse/env.sh" "$here/../toolchain/env.sh"; do
  [ -f "$env" ] && . "$env" && break
done

if ! command -v go >/dev/null 2>&1; then
  echo "check: no go in PATH; run scripts/install.sh first" >&2
  exit 2
fi

bin="$here/tools/checker/.build/cutpurse-check"
mkdir -p "$(dirname "$bin")"
if ! (cd "$here/tools/checker" && go build -o "$bin" .); then
  echo "check: build failed" >&2
  exit 2
fi

target="${1:-$here/realms}"
case "$target" in
  -json) exec "$bin" -json "${2:-$here/realms}" ;;
  *)     exec "$bin" "$target" ;;
esac
