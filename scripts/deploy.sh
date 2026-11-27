#!/usr/bin/env bash
# Submit every Cutpurse package to a Gno chain in dependency order.
#
#   ADDR=g1... ./scripts/deploy.sh                      # local chain
#   REMOTE=https://rpc.onyx.testnets.gno.land:443 CHAINID=onyx-1 ADDR=g1... \
#     ./scripts/deploy.sh                               # Onyx
#
# On a chain with code_submission_policy=inert (Onyx), a package is stored but
# stays inert until the chain's approver enables it. This script waits for the
# package to answer a qfile query, and reports anything still pending.
set -uo pipefail

CUTPURSE_HOME="${CUTPURSE_HOME:-$HOME/.cutpurse}"
REMOTE="${REMOTE:-tcp://127.0.0.1:26657}"
CHAINID="${CHAINID:-dev}"
KEY="${KEY:-cutpurse}"
GNOKEY_HOME="${GNOKEY_HOME:-$CUTPURSE_HOME/keys/gnokey}"
KEYPASS_FILE="${KEYPASS_FILE:-$CUTPURSE_HOME/keys/keypass}"
GAS_FEE="${GAS_FEE:-1000000ugnot}"
GAS_WANTED="${GAS_WANTED:-100000000}"
MAX_DEPOSIT="${MAX_DEPOSIT:-100000000ugnot}"
WAIT_SECS="${WAIT_SECS:-90}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

if [ -z "${ADDR:-}" ]; then
  echo "ADDR is required: the deployer address used in every package path" >&2
  exit 2
fi

# Package paths carry the deployer address; materialise the tree for this one.
TREE="$("$ROOT/scripts/build.sh" "$ADDR")" || exit 2

PKGS=(
  "p vaultbox"
  "p evil"
  "r tavern"
  "r tavernfix"
  "r ledger"
  "r ledgerfix"
  "r hook"
  "r hookfix"
  "r teller"
  "r tellerfix"
  "r attacker"
)

if [ ! -f "$KEYPASS_FILE" ]; then
  echo "no password file at $KEYPASS_FILE; run scripts/keys.sh first" >&2
  exit 2
fi
pass="$(cat "$KEYPASS_FILE")"

active() {
  gnokey query -remote "$REMOTE" vm/qfile -data "$1" >/dev/null 2>&1
}

for entry in "${PKGS[@]}"; do
  kind="${entry%% *}"
  name="${entry##* }"
  path="gno.land/${kind}/${ADDR}/${name}"
  dir="$TREE/realms/$name"

  echo "==> $path"
  if active "$path"; then
    echo "    already active, skipping"
    continue
  fi
  printf '%s\n' "$pass" | gnokey maketx addpkg \
    -insecure-password-stdin \
    -home "$GNOKEY_HOME" \
    -remote "$REMOTE" \
    -chainid "$CHAINID" \
    -gas-fee "$GAS_FEE" \
    -gas-wanted "$GAS_WANTED" \
    -max-deposit "$MAX_DEPOSIT" \
    -pkgpath "$path" \
    -pkgdir "$dir" \
    "$KEY" || { echo "addpkg failed for $path" >&2; exit 1; }

  waited=0
  until active "$path"; do
    if [ "$waited" -ge "$WAIT_SECS" ]; then
      echo "    still inert after ${WAIT_SECS}s; approver has not enabled it yet"
      break
    fi
    sleep 5
    waited=$((waited + 5))
  done
  if active "$path"; then echo "    active"; fi
done

echo "done"
