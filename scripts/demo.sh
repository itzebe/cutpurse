#!/usr/bin/env bash
# Run the museum against a live chain: fund each exhibit as a patron, rob it as
# an unprivileged thief, then aim the same intent at the patched twin.
#
#   ADDR=g1... PATRON=g1... ./scripts/demo.sh
set -uo pipefail

REMOTE="${REMOTE:-tcp://127.0.0.1:26657}"
CHAINID="${CHAINID:-dev}"
ADDR="${ADDR:?ADDR must be the deployer address in every package path}"
PATRON="${PATRON:?PATRON must be the patron address}"
THIEF_KEY="${THIEF_KEY:-cutpurse}"
PATRON_KEY="${PATRON_KEY:-patron}"
HOME_KEYS="${GNOKEY_HOME:-/workspace/toolchain/keys/gnokey}"
PASS_FILE="${KEYPASS_FILE:-/workspace/toolchain/keys/keypass}"
LOOT=5000000

B="gno.land/r/$ADDR"
PASS="$(cat "$PASS_FILE")"

addr_of() {
  gnokey list -home "$HOME_KEYS" 2>/dev/null |
    sed -n "s/.*\b$1 (local) - addr: \(g1[a-z0-9]*\).*/\1/p" | head -1
}
THIEF="$(addr_of "$THIEF_KEY")"

q() {
  gnokey query -remote "$REMOTE" vm/qeval -data "$1" 2>/dev/null | sed -n 's/^data: //p'
}

# qcall <pkg> <func> [args...] builds "pkg.func(\"arg\", ...)" and evaluates it.
qcall() {
  local pkg="$1" fn="$2" e a sep=""
  shift 2
  e="$B/$pkg.$fn("
  for a in "$@"; do e="$e$sep\"$a\""; sep=","; done
  q "$e)"
}

bal() {
  gnokey query -remote "$REMOTE" "auth/accounts/$1" 2>/dev/null |
    grep -o '"coins": "[0-9]*ugnot"' | sed 's/[^0-9]//g' | head -1
}

# tx <key> <pkg> <func> <send-ugnot-or-0> [args...]
tx() {
  local key="$1" pkg="$2" fn="$3" send="$4"
  shift 4
  local args=() s=() x
  for x in "$@"; do args+=(-args "$x"); done
  if [ "$send" != "0" ]; then s=(-send "${send}ugnot"); fi
  printf '%s\n' "$PASS" | gnokey maketx call \
    -insecure-password-stdin -home "$HOME_KEYS" -remote "$REMOTE" -chainid "$CHAINID" \
    -gas-fee 1000000ugnot -gas-wanted 20000000 \
    -pkgpath "$B/$pkg" -func "$fn" ${s[@]+"${s[@]}"} ${args[@]+"${args[@]}"} "$key" \
    >/dev/null 2>&1
}

refused() {
  if "$@"; then echo "   ACCEPTED THE CALL (bad)"; else echo "   refused the same intent"; fi
}

echo "patron $PATRON"
echo "thief  $THIEF"
echo "thief balance before: $(bal "$THIEF")"
echo

echo "== 1. the forged claim: the caller names the patron =="
tx "$PATRON_KEY" tavern Deposit "$LOOT"
echo "   patron tab  before : $(qcall tavern TabOf "$PATRON")"
echo "   tavern till before : $(qcall tavern Till)"
tx "$THIEF_KEY" attacker Rob 0 "$PATRON" "$LOOT"
echo "   patron tab  after  : $(qcall tavern TabOf "$PATRON")"
echo "   tavern till after  : $(qcall tavern Till)"
echo -n "   tavernfix          : "; refused tx "$THIEF_KEY" attacker TryPatched 0 "$LOOT"
echo

echo "== 2. the borrowed key: a pointer into live state =="
tx "$PATRON_KEY" ledger Deposit "$LOOT"
echo "   patron balance before : $(qcall ledger BalanceOf "$PATRON")"
echo "   ledger till    before : $(qcall ledger Till)"
tx "$THIEF_KEY" attacker RobPointer 0 "$PATRON" "$LOOT"
echo "   patron balance after  : $(qcall ledger BalanceOf "$PATRON")"
echo "   ledger till    after  : $(qcall ledger Till)"
echo -n "   ledgerfix             : "; refused tx "$THIEF_KEY" attacker TryPointer 0 "$LOOT"
echo

echo "== 3. the helpful hook: the vault runs the caller's code =="
tx "$PATRON_KEY" hook Deposit "$LOOT"
echo "   vault owner before : $(qcall hook Owner)"
tx "$THIEF_KEY" attacker RobHook 0 "$THIEF"
echo "   vault owner after  : $(qcall hook Owner)"
echo -n "   hookfix            : "; refused tx "$THIEF_KEY" attacker TryHook 0
echo

echo "== 4. the fake teller: an interface without a canonical check =="
tx "$PATRON_KEY" teller Fund "$LOOT"
echo "   desk till before : $(qcall teller Till)"
tx "$THIEF_KEY" attacker RobTeller 0 "$LOOT"
echo "   desk till after  : $(qcall teller Till)"
echo "   thief credit after cash-out : $(qcall teller CreditOf "$THIEF")"
echo -n "   tellerfix                   : "; refused tx "$THIEF_KEY" attacker TryTeller 0 "$LOOT"
echo

echo "thief balance after: $(bal "$THIEF")"
