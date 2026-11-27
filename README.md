# Cutpurse

An executed-attack security museum for Gno realms.

Static scanners print line numbers. **Cutpurse runs the attack.**

Four small realms, each built around one anti-pattern from the official
[Gno security guide](https://github.com/gnolang/gno/blob/master/docs/resources/gno-security-guide.md).
Each exhibit ships twice: a **vulnerable** realm and a **patched twin** that
refuses the identical call. A fifth realm is the unprivileged attacker. The
test suite executes every exploit for real and asserts the money moved.

```
$ ./scripts/test.sh -v
--- PASS: TestForgedClaimDrainsTheTab
--- PASS: TestPatchedTavernRefuses
--- PASS: TestBorrowedPointerDrainsAccount
--- PASS: TestPatchedLedgerRefuses
--- PASS: TestCallbackLaundersAuthority
--- PASS: TestPatchedHookRefuses
--- PASS: TestForgedTellerMintsCredit
--- PASS: TestPatchedTellerRefuses
```

## Why

Gno's authorization model is not Solidity's. `msg.sender` is not `cur`; a
pointer into another realm's state is not a pointer you can write; a callback
is not always your own code. The guide names the classes, but a realm author
still has to answer one question by hand: *does my realm actually refuse this?*

Cutpurse turns that question into a command. Every exhibit is a working
exploit, and every exploit is paired with the patch that stops it, so the
difference is executable rather than argued.

## The four exhibits

| # | Realm | Class (guide §) | Exploit | Patched twin |
|---|-------|-----------------|---------|--------------|
| 1 | `tavern` | §5.6 caller identity from an argument | `PayTab(patron, keeper)` settles **somebody else's** tab into your pocket | `tavernfix.PayTab(keeper)` reads the patron from the call frame |
| 2 | `ledger` | §5.1 pointer into mutable state | `AccountOf(victim).Transfer(to, amount)` moves the victim's balance | `ledgerfix.AccountOf` returns a copy; `Send` acts on the caller only |
| 3 | `hook` | §5.3 callback under your own authority | a top-level `/p/` callback rewrites the vault's owner box | `hookfix` has no hook; its internal setter refuses outside calls |
| 4 | `teller` | §5.4 interface without a canonical-type check | a forged `Teller` reports unlimited funds and charges nothing | `tellerfix` accepts only its own unexported teller type |

Each row is a real execution, not a description. See [`docs/EXHIBITS.md`](docs/EXHIBITS.md)
for the call trace of each exploit and the exact guard that stops it, or open
[`docs/museum/index.html`](docs/museum/index.html) — the museum as a page, rendered
from the recorded run.

## The checker

A museum you visit once is a curiosity. `./scripts/check.sh` is the part you run
again: it finds the same four shapes in **any** realm tree and points at the
exhibit that proves each one.

```
$ ./scripts/check.sh ./realms
realms/tavern/tavern.gno:49  §5.6  caller identity taken from an argument
    PayTab(cur realm, patron address, keeper address, amount int64)
    tabs[patron] is debited from an address argument, and cur.Previous() never appears in the body
    demonstrated by: the tavern exhibit (docs/EXHIBITS.md)
...
4 findings across 4 realm(s), 13 files scanned
```

Exit `0` clean, `1` findings, `2` could not run; `-json` for a pipeline. Drop it
in CI with one line:

```sh
./scripts/check.sh -json ./realms > cutpurse.json || true
```

Its test set is the museum itself: each exhibit must fire the rule it
demonstrates, each patched twin must stay silent, and the whole tree must yield
exactly four findings. See [`docs/CHECKER.md`](docs/CHECKER.md) for the rules and
their honest limits — it is a lead generator, not a proof.

## Run it

Requires the Gno toolchain (`gno`, `gnokey`) built from the gno v1.8.0 tag, and
`GNOROOT` pointing at that checkout — the `gno` CLI refuses to run without it.

```sh
git clone https://github.com/itzebe/cutpurse && cd cutpurse
./scripts/install.sh            # Go + gno v1.8.0 into ~/.cutpurse, nothing system-wide
source ~/.cutpurse/env.sh
./scripts/test.sh -v            # eight tests: four attacks, four refusals
```

If you already have a gno checkout, skip the script and set
`GNOROOT=/path/to/gno` with `gno` on `PATH`.

A Gno package path carries the deployer's address, so the sources keep the
literal `__DEPLOYER__` where that address belongs and `scripts/build.sh`
materialises a tree for the address you are actually using. `scripts/test.sh`
does that with a fixed address and runs `gno test` on the result — no keys, no
chain, no network.

The suite funds each exhibit through its own
deposit path, switches identity with `testing.SetRealm`, calls the attacker
realm, and asserts the thief's balance, the exhibit's balance and the ledger.
The patched twin is then attacked with the same intent and must panic.

## Deploy

`scripts/deploy.sh` submits every package to a Gno chain in dependency order
and waits for each one to become active. `scripts/demo.sh` then runs the four
exhibits end to end with signed transactions: a patron funds each realm, a thief
robs it, and the patched twin is handed the same intent and refuses. The
recorded transcript is [`docs/DEMO.md`](docs/DEMO.md).

```sh
./scripts/keys.sh                         # two throwaway keys in ~/.cutpurse/keys
export ADDR=$(gnokey list -home ~/.cutpurse/keys/gnokey \
  | sed -n 's/.*cutpurse (local) - addr: \(g1[a-z0-9]*\).*/\1/p')

./scripts/deploy.sh                       # local chain (tcp://127.0.0.1:26657)
./scripts/demo.sh                         # four attacks, four refusals
REMOTE=https://rpc.onyx.testnets.gno.land:443 CHAINID=onyx-1 \
  ./scripts/deploy.sh                     # or a public chain
```

On chains with `code_submission_policy = inert` (Onyx is one), a submitted
package is stored but not executed until the chain's package approver enables
it. The script polls `vm/qfile` until the package is active and reports the
ones still waiting. That is a property of the chain, not of this repo.

## Honest limits

- **Four classes, not all of them.** The guide lists more (ephemeral-realm
  payment guards, `/p/` embedding, storage collisions). Cutpurse covers four and
  says so.
- **The patched twins are hand-written**, not generated. The museum proves a
  guard works; it does not synthesise the guard.
- **The checker covers four shapes**, the ones the museum can demonstrate. The
  guide lists eight; §5.2, §5.5, §5.7 and §5.8 are not covered.
- **The attacker is a realm**, not an EOA with a wallet UI. It is exactly as
  privileged as any deployed realm: no keys, no roles, no trusted peer.
- **Two execution paths, both real.** `gno test` runs the real VM with real
  realm frames and is the fastest way to see every exploit; `scripts/demo.sh`
  runs the same attacks as signed transactions against a running chain and
  records what moved. Neither is a static report.

## Layout

```
realms/tavern      exhibit 1, vulnerable          realms/tavernfix   patched twin
realms/ledger      exhibit 2, vulnerable          realms/ledgerfix   patched twin
realms/hook        exhibit 3, vulnerable          realms/hookfix     patched twin
realms/teller      exhibit 4, vulnerable          realms/tellerfix   patched twin
realms/vaultbox    /p/ box type shared by exhibit 3
realms/evil        /p/ attacker callback for exhibit 3
realms/attacker    the unprivileged attacker realm
realms/e2e         the scenario suite that executes every exploit
tools/checker      the checker, falsified against the eight museum realms
scripts/report.py  renders docs/museum/index.html from the recorded run
```

Built on Gno.land. Not affiliated with the Gno project.
