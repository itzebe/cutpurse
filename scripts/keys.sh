#!/usr/bin/env bash
# Create the two throwaway keys the museum needs: the thief/deployer and the
# patron, in one keystore, guarded by one password file.
#
#   ./scripts/keys.sh
#   gnokey list -home ~/.cutpurse/keys/gnokey
#
# These are local-chain keys. The mnemonic is deliberately discarded: nothing
# here is meant to hold value, and a recoverable key on a dev machine is a
# liability, not a feature. Do not reuse these keys on a public chain.
set -euo pipefail

CUTPURSE_HOME="${CUTPURSE_HOME:-$HOME/.cutpurse}"
KEYS="$CUTPURSE_HOME/keys"
HOME_KEYS="${GNOKEY_HOME:-$KEYS/gnokey}"
PASS_FILE="${KEYPASS_FILE:-$KEYS/keypass}"

if ! command -v gnokey >/dev/null 2>&1; then
  echo "keys: no gnokey in PATH; run scripts/install.sh and source ~/.cutpurse/env.sh" >&2
  exit 2
fi

mkdir -p "$KEYS"
chmod 700 "$KEYS"

if [ ! -f "$PASS_FILE" ]; then
  head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n' >"$PASS_FILE"
  chmod 600 "$PASS_FILE"
  echo "==> wrote $PASS_FILE"
fi

# gnokey add asks for the passphrase twice.
pass="$(cat "$PASS_FILE")"

for name in cutpurse patron; do
  if gnokey list -home "$HOME_KEYS" 2>/dev/null | grep -q " $name (local)"; then
    echo "==> $name exists"
    continue
  fi
  # The mnemonic goes to /dev/null on purpose; it is not a recoverable key.
  printf '%s\n%s\n' "$pass" "$pass" |
    gnokey add "$name" -home "$HOME_KEYS" -insecure-password-stdin >/dev/null 2>&1
  echo "==> created $name"
done

echo
gnokey list -home "$HOME_KEYS"
echo
echo "the deployer address is the one named cutpurse; export it:"
echo "  export ADDR=\$(gnokey list -home $HOME_KEYS | sed -n 's/.*cutpurse (local) - addr: \\(g1[a-z0-9]*\\).*/\\1/p')"
