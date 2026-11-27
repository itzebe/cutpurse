# Running the museum on a chain

`realms/e2e` proves the exploits inside the Gno VM. This page records the same
attacks executed against a **running chain** with ordinary signed transactions:
a patron funds each exhibit, an unprivileged thief robs it, and the patched twin
is handed the same intent.

Everything below was produced by `scripts/deploy.sh` and `scripts/demo.sh`
against a local `gnodev` chain built from the gno v1.8.0 tag. It is a
transcript, not an illustration: no line was typed by hand.

## Reproduce it

```sh
# 1. a chain with two funded accounts
gnodev local -home ~/.config/gno \
  -add-account cutpurse=100000000000ugnot \
  -add-account patron=100000000ugnot \
  -deploy-key cutpurse -no-examples -no-watch -no-web

# 2. eleven packages, dependency order, skipped if already live
ADDR=<deployer-address> ./scripts/deploy.sh

# 3. the four exhibits and their four patched twins
ADDR=<deployer-address> PATRON=<patron-address> ./scripts/demo.sh
```

`deploy.sh` refuses to submit a package twice, raises the gas limit for the
`attacker` package (it imports all eight realm packages and needs ~11.1M gas),
and reports a package as `active` only after `vm/qfile` answers for it.

## The transcript

```
patron g1txfv8fxpge9cfc795xcxre6ps7802kc3jspf6z
thief  g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq
thief balance before: 99981684800

== 1. the forged claim: the caller names the patron ==
   patron tab  before : (5000000 int64)
   tavern till before : (5000000 int64)
   patron tab  after  : (0 int64)
   tavern till after  : (0 int64)
   tavernfix          :    refused the same intent

== 2. the borrowed key: a pointer into live state ==
   patron balance before : (5000000 int64)
   ledger till    before : (5000000 int64)
   patron balance after  : (0 int64)
   ledger till    after  : (0 int64)
   ledgerfix             :    refused the same intent

== 3. the helpful hook: the vault runs the caller's code ==
   vault owner before : ("g1txfv8fxpge9cfc795xcxre6ps7802kc3jspf6z" .uverse.address)
   vault owner after  : ("g12av79fy0v8wk8t8su7v39d7nhnm22a0x33rcyz" .uverse.address)
   hookfix            :    refused the same intent

== 4. the fake teller: an interface without a canonical check ==
   desk till before : (5000000 int64)
   desk till after  : (0 int64)
   thief credit after cash-out : (0 int64)
   tellerfix                   :    refused the same intent

thief balance after: 99997667400
```

## What each line means

| Exhibit | The theft, in one line | The patched twin |
| --- | --- | --- |
| 1. tavern | The thief calls `PayTab(patron, keeper, amount)`; the tavern debits the patron's tab and pays the keeper, and the caller names both. The patron's tab goes to zero and the till is emptied. | `tavernfix` takes the patron from `cur.Previous()`, so a caller can only spend their own tab. |
| 2. ledger | `AccountOf` returns a `*Account` into the realm's own map. The thief keeps the pointer across the call boundary and moves the patron's balance from outside. | `ledgerfix` returns a value, not a pointer into live state. |
| 3. hook | `ApplyHook` runs the caller's function **under the vault's authority**, so the caller's function can call `Withdraw`. The vault owner becomes the attacker realm `g12av79fy…` and the balance leaves with it. | `hookfix` stores data and never executes a caller-supplied function. |
| 4. teller | `Draw` accepts any value that implements `Teller`; the thief passes one that reports an unlimited balance, then `CashOut` pays it from the desk's real coins. The till goes to zero. | `tellerfix` accepts only its own unexported canonical type, which no external package can construct. |

The thief's balance rises by ~16 GNOT: four 5 GNOT hauls, less the fees of the
four calls that landed. The four `Try*` calls against the patched twins are
rejected before they can move anything, and `demo.sh` prints the refusal rather
than a balance it cannot attribute.

## Honest limits

- This is a **local** chain (`gnodev`), not a testnet. The same packages and the
  same transactions run on any Gno chain; the addresses differ per deployer.
- `gnodev` pre-funds both accounts, so the transcript shows the theft without a
  faucet step. On a public chain the same two accounts are funded from a faucet.
- The gas figures are gnodev's. A public chain's gas table differs.
- The exhibits are deliberately vulnerable code. Do not deploy `tavern`,
  `ledger`, `hook` or `teller` for anything but the museum; deploy the `*fix`
  twins.
