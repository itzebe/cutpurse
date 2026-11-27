#!/usr/bin/env bash
# Materialise the realms for one deployer address.
#
# A Gno package path carries the deployer's address, so the sources cannot be
# deployed unchanged from a second key. Every source keeps the literal
# __DEPLOYER__ where that address belongs; this script copies the tree into
# .build/tree and substitutes the address you are actually deploying from.
#
#   ./scripts/build.sh                  # test tree, fixed address, no keys needed
#   ./scripts/build.sh g1...            # a tree for that deployer
#   ADDR=g1... ./scripts/build.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# A fixed address for `gno test`, which never touches a chain and never signs.
DEFAULT_ADDR="${DEFAULT_ADDR:-g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq}"
ADDR="${1:-${ADDR:-$DEFAULT_ADDR}}"

if [ -z "$ADDR" ]; then
  echo "build: an address is required" >&2
  exit 2
fi

OUT="${CUTPURSE_BUILD:-$ROOT/.build}/tree"
rm -rf "$OUT"
mkdir -p "$OUT"

cp "$ROOT/gnowork.toml" "$OUT/gnowork.toml"
cp -R "$ROOT/realms" "$OUT/realms"

# Substitute only the placeholder, and fail loudly if a path was missed.
grep -rl "__DEPLOYER__" "$OUT/realms" | while read -r f; do
  sed -i "s/__DEPLOYER__/$ADDR/g" "$f"
done

if grep -rq "__DEPLOYER__" "$OUT/realms"; then
  echo "build: placeholder left in $OUT; substitution incomplete" >&2
  exit 2
fi

echo "$OUT"
