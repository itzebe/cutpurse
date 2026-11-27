#!/usr/bin/env bash
# Run the museum against a live chain: fund each exhibit as a patron, rob it as
# an unprivileged thief, then aim the same intent at the patched twin.
#
#   ADDR=g1... PATRON=g1... ./scripts/demo.sh
#
# Every number printed here is also written to $DEMO_JSON (default
# docs/demo.json), so the museum page is rendered from the run and not from prose.
set -uo pipefail

REMOTE="${REMOTE:-tcp://127.0.0.1:26657}"
CHAINID="${CHAINID:-dev}"
ADDR="${ADDR:?ADDR must be the deployer address in every package path}"
THIEF_KEY="${THIEF_KEY:-cutpurse}"
PATRON_KEY="${PATRON_KEY:-patron}"
CUTPURSE_HOME="${CUTPURSE_HOME:-$HOME/.cutpurse}"
HOME_KEYS="${GNOKEY_HOME:-$CUTPURSE_HOME/keys/gnokey}"
PASS_FILE="${KEYPASS_FILE:-$CUTPURSE_HOME/keys/keypass}"
DEMO_JSON="${DEMO_JSON:-docs/demo.json}"
LOOT=5000000

B="gno.land/r/$ADDR"
PASS="$(cat "$PASS_FILE")"
ROWS=()

addr_of() {
  gnokey list -home "$HOME_KEYS" 2>/dev/null |
    sed -n "s/.*\b$1 (local) - addr: \(g1[a-z0-9]*\).*/\1/p" | head -1
}
THIEF="$(addr_of "$THIEF_KEY")"
PATRON="${PATRON:-$(addr_of "$PATRON_KEY")}"
if [ -z "$THIEF" ] || [ -z "$PATRON" ]; then
  echo "no key for $THIEF_KEY / $PATRON_KEY in $HOME_KEYS; run scripts/keys.sh first" >&2
  exit 2
fi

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

# num "(\"5000000 int64\")" -> 5000000
num() { sed -n 's/.*(\(-\{0,1\}[0-9][0-9]*\) int64).*/\1/p'; }

# addrval "(\"g1abc...\" .uverse.address)" -> g1abc...
addrval() { sed -n 's/^.*"\(g1[^"]*\)".*$/\1/p'; }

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
  if "$@"; then echo "   ACCEPTED THE CALL (bad)"; REFUSED=false; else echo "   refused the same intent"; REFUSED=true; fi
}

# row <id> <realm> <class> <label> <before> <after> <note> [quoted-values]
row() {
  local id="$1" realm="$2" class="$3" label="$4" before="$5" after="$6" note="$7" q="${8:-}"
  if [ "$q" = "str" ]; then
    before="\"$before\""; after="\"$after\""
  fi
  ROWS+=("{\"id\": $id, \"realm\": \"$realm\", \"class\": \"$class\", \"label\": \"$label\", \"before\": $before, \"after\": $after, \"note\": \"$note\", \"patch_refused\": ${REFUSED:-false}}")
}

echo "patron $PATRON"
echo "thief  $THIEF"
echo "thief balance before: $(bal "$THIEF")"
echo

echo "== 1. the forged claim: the caller names the patron =="
tx "$PATRON_KEY" tavern Deposit "$LOOT"
t1="$(qcall tavern TabOf "$PATRON" | num)"; v1="$(qcall tavern Till | num)"
echo "   patron tab  before : $t1"
echo "   tavern till before : $v1"
tx "$THIEF_KEY" attacker Rob 0 "$PATRON" "$LOOT"
t1b="$(qcall tavern TabOf "$PATRON" | num)"; v1b="$(qcall tavern Till | num)"
echo "   patron tab  after  : $t1b"
echo "   tavern till after  : $v1b"
echo -n "   tavernfix          : "; refused tx "$THIEF_KEY" attacker TryPatched 0 "$LOOT"
row 1 tavern "caller identity taken from an argument" "patron tab" "${t1:-0}" "${t1b:-0}" "tavern till ${v1:-0} -> ${v1b:-0}"
echo

echo "== 2. the borrowed key: a pointer into live state =="
tx "$PATRON_KEY" ledger Deposit "$LOOT"
p2="$(qcall ledger BalanceOf "$PATRON" | num)"; l2="$(qcall ledger Till | num)"
echo "   patron balance before : $p2"
echo "   ledger till    before : $l2"
tx "$THIEF_KEY" attacker RobPointer 0 "$PATRON" "$LOOT"
p2b="$(qcall ledger BalanceOf "$PATRON" | num)"; l2b="$(qcall ledger Till | num)"
echo "   patron balance after  : $p2b"
echo "   ledger till    after  : $l2b"
echo -n "   ledgerfix             : "; refused tx "$THIEF_KEY" attacker TryPointer 0 "$LOOT"
row 2 ledger "a pointer into live realm state" "patron balance" "${p2:-0}" "${p2b:-0}" "ledger till ${l2:-0} -> ${l2b:-0}"
echo

echo "== 3. the helpful hook: the vault runs the caller's code =="
tx "$PATRON_KEY" hook Deposit "$LOOT"
o3="$(qcall hook Owner | addrval)"
echo "   vault owner before : $o3"
tx "$THIEF_KEY" attacker RobHook 0 "$THIEF"
o3b="$(qcall hook Owner | addrval)"
echo "   vault owner after  : $o3b"
echo -n "   hookfix            : "; refused tx "$THIEF_KEY" attacker TryHook 0
row 3 hook "a caller-supplied callback run under the realm's authority" "vault owner" "${o3:-none}" "${o3b:-none}" "the thief's own realm, not a key it holds" str
echo

echo "== 4. the fake teller: an interface without a canonical check =="
tx "$PATRON_KEY" teller Fund "$LOOT"
d4="$(qcall teller Till | num)"
echo "   desk till before : $d4"
tx "$THIEF_KEY" attacker RobTeller 0 "$LOOT"
d4b="$(qcall teller Till | num)"
echo "   desk till after  : $d4b"
echo "   thief credit after cash-out : $(qcall teller CreditOf "$THIEF")"
echo -n "   tellerfix                   : "; refused tx "$THIEF_KEY" attacker TryTeller 0 "$LOOT"
row 4 teller "an interface accepted without a canonical-type check" "desk till" "${d4:-0}" "${d4b:-0}" "credit minted against a forged balance, then cashed out"
echo

echo "thief balance after: $(bal "$THIEF")"

joined=""
for r in "${ROWS[@]}"; do
  joined="$joined${joined:+,}
    $r"
done

mkdir -p "$(dirname "$DEMO_JSON")"
cat >"$DEMO_JSON" <<EOF
{
  "chain_id": "$CHAINID",
  "deployer": "$ADDR",
  "patron": "$PATRON",
  "thief": "$THIEF",
  "loot_ugnot": $LOOT,
  "exhibits": [$joined
  ]
}
EOF
echo "wrote $DEMO_JSON"
