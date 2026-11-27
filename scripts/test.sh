#!/usr/bin/env bash
# Run the scenario suite: four attacks that move money, four twins that refuse.
#
#   ./scripts/test.sh          # 8 tests
#   ./scripts/test.sh -v       # with the trace
#
# The tree is materialised for a fixed address first (see scripts/build.sh), so
# this needs no keys, no chain and no network.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
for env in "$HOME/.cutpurse/env.sh" "$ROOT/../toolchain/env.sh"; do
  [ -f "$env" ] && . "$env" && break
done

if ! command -v gno >/dev/null 2>&1; then
  echo "test: no gno in PATH; run scripts/install.sh and source ~/.cutpurse/env.sh" >&2
  exit 2
fi

tree="$("$ROOT/scripts/build.sh" "${ADDR:-}")" || exit 2
cd "$tree" && exec gno test ./realms/e2e "$@"
