# The checker

`./scripts/check.sh <path>` finds, in any Gno realm tree, the four anti-patterns
the museum demonstrates. It names the guide section, the function, the line, and
the exhibit that proves the finding is real.

```
$ ./scripts/check.sh ./realms
realms/tavern/tavern.gno:49  §5.6  caller identity taken from an argument
    PayTab(cur realm, patron address, keeper address, amount int64)
    tabs[patron] is debited from an address argument, and cur.Previous() never appears in the body
    demonstrated by: the tavern exhibit (docs/EXHIBITS.md)

realms/ledger/ledger.gno:49  §5.1  pointer into mutable state
    AccountOf(addr address)
    returns accounts[…], live realm state, and *Account has an exported method that writes through it
    demonstrated by: the ledger exhibit (docs/EXHIBITS.md)

realms/hook/hook.gno:40  §5.3  attacker callback run under the realm's authority
    ApplyHook(cur realm, fn func(…))
    calls fn(), a function value the caller supplied, inside the realm's own frame
    demonstrated by: the hook exhibit (docs/EXHIBITS.md)

realms/teller/teller.gno:43  §5.4  interface value trusted without a canonical-type check
    Draw(cur realm, t Teller, amount int64)
    calls methods on t (Teller) with no t.(*T) assertion in the body
    demonstrated by: the teller exhibit (docs/EXHIBITS.md)

4 findings across 4 realm(s), 13 files scanned
```

Exit `0` clean, `1` findings, `2` the checker could not run. `-json` emits
`{"files_scanned": n, "findings": [...]}` for a pipeline.

## What it detects

| Rule | Guide | Shape |
|---|---|---|
| `§5.6` | caller identity from an argument | a package-level map keyed by an `address` **parameter** is debited, and `cur.Previous()` appears nowhere in the body |
| `§5.1` | pointer into mutable state | an exported function returns a pointer into package state (`return accounts[…]`, `&vault`) and the pointed-to type has an exported method taking `cur realm` |
| `§5.3` | attacker callback | an exported function with `cur realm` invokes a `func(…)` parameter |
| `§5.4` | interface without a canonical check | an exported function with `cur realm` calls methods on an interface-typed parameter with no `x.(*T)` assertion in the body |

Every rule keys on the **presence of the realm frame** (`cur realm` as the first
parameter). A helper with no realm parameter cannot move coins, so it is not
reported — the checker asks "can this be reached and does it trust the caller",
not "does this look odd".

## How it is falsified

The museum is the checker's test set, in the same way the patched twins are the
exploits' control:

- each of the four vulnerable realms must fire the rule it demonstrates;
- each of the four patched twins must produce **zero** findings;
- the whole tree must yield exactly four findings, so a false positive anywhere
  in the repository breaks the build.

`tools/checker/main_test.go` pins all three. It was itself mutation-tested:
blinding the `§5.6` rule fails the suite, and removing the `§5.4` assertion guard
makes the `tellerfix` twin fire and fails the suite.

## Honest limits

- **It is a lead generator, not a proof.** A finding says the shape is present;
  whether it is exploitable depends on what else can reach the function. A clean
  run is not a security review.
- **It recognises four shapes**, the ones the museum can demonstrate. The guide
  lists eight; §5.2, §5.5, §5.7 and §5.8 are not covered.
- **Single-package analysis.** It does not resolve `/p/` types across packages,
  so an interface declared elsewhere is not matched. It does not track dataflow
  through local variables: `p := cur.Previous().Address(); tabs[p] -= amount` is
  correctly *not* flagged, but the same aliasing in the other direction would be
  missed.
- **No fix is generated.** It points at the exhibit whose patch shows the
  decision; it does not rewrite the realm.
