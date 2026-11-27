# Cutpurse — DoraHacks submission (Gnome Tavern Hackathon, Gno.land)

Paste-ready text for the submission form. Everything claimed here is backed by
a command in the repo; nothing is aspirational.

---

## Name

Cutpurse

## Tagline (one line)

An executed-attack security museum for Gno realms: every exploit runs, every
patch is proven against the same call.

## Elevator pitch (2–3 sentences)

Gno's authorization model is not Solidity's — `cur` is not `msg.sender`, a
pointer into another realm's state is not yours to write, and a callback is not
always your own code. Cutpurse ships four small realms built around exactly
those anti-patterns, each paired with a patched twin, plus an unprivileged
attacker realm that robs them in a real VM. Static scanners print line numbers;
Cutpurse moves the money and shows the guard that stops it.

## The problem

Every realm author asks the same question before launch: *does my realm actually
refuse this call?* The official security guide names the classes, but naming a
class is not a test. The tools available today answer a different question —
they report suspicious lines. A line number is a lead, not a proof: it cannot
tell you whether your guard holds, and it cannot show what the attacker gains.

## The product

Four exhibits. Each is a realistic realm with one deliberate flaw, its patched
twin, and the same attacker call aimed at both.

| # | Realm | Anti-pattern (security guide §) | What the thief takes |
|---|-------|--------------------------------|----------------------|
| 1 | `tavern` | caller identity read from an argument (§5.6) | someone else's prepaid tab, settled into the thief's pocket |
| 2 | `ledger` | a pointer into live realm state (§5.1) | the victim's balance, moved from outside the realm |
| 3 | `hook` | a caller-supplied callback run under the realm's authority (§5.3) | the vault's owner slot, then its coins |
| 4 | `teller` | an interface value with no canonical-type check (§5.4) | real coins paid against a forged balance |

The patched twins differ from their vulnerable siblings by one decision each:
the patron comes from the call frame; a copy is returned instead of a pointer;
the hook is gone; the accepted type is the realm's own unexported one.

A fifth realm, `attacker`, is the unprivileged actor. It holds no key, no role
and no trusted-peer position — it is exactly as privileged as any realm a user
can deploy.

## What makes it technical (40%)

- **Real Gno semantics, not pseudocode.** `cur realm` frames, `cur.Previous()`,
  `banker.NewBanker(banker.BankerTypeRealmSend)`, `unsafe.OriginSend()`, the
  realm/package split (`/r/` vs `/p/`), and cross-realm calls are the actual
  subject of each exhibit.
- **Executed, not described.** `realms/e2e/e2e_test.gno` funds each exhibit
  through its own deposit path, switches identity with `testing.SetRealm`,
  calls the attacker realm, and asserts the thief's balance, the exhibit's
  balance and the ledger. Then it attacks the patched twin with the same intent
  and requires a panic. Eight tests, eight assertions on money.
- **Two execution paths.** The same attacks run as signed transactions against
  a live chain (`scripts/deploy.sh`, `scripts/demo.sh`), and the transcript is
  committed in `docs/DEMO.md`.
- **Honest failure modes.** The attacker package imports all eight realm
  packages and needs ~11.1M gas — discovered by a real `addpkg` that failed at
  10M. The deploy script now skips packages already live and reports `active`
  only after `vm/qfile` answers.

## The demo

`./scripts/test.sh -v` — eight passes, no mocks, real VM.

On a running chain (`docs/DEMO.md`), a patron funds each exhibit and an
unprivileged thief robs it:

```
== 1. the forged claim: the caller names the patron ==
   patron tab  before : (5000000 int64)
   tavern till before : (5000000 int64)
   patron tab  after  : (0 int64)
   tavern till after  : (0 int64)
   tavernfix          :    refused the same intent
...
== 3. the helpful hook: the vault runs the caller's code ==
   vault owner before : ("g1txfv8…" .uverse.address)
   vault owner after  : ("g12av79fy0v8wk8t8su7v39d7nhnm22a0x33rcyz" .uverse.address)
   hookfix            :    refused the same intent
```

Four exhibits, four thefts, four refusals, one transcript.

## How a judge verifies it in 60 seconds

```sh
git clone https://github.com/itzebe/cutpurse && cd cutpurse
./scripts/install.sh              # Go + gno v1.8.0 into ~/.cutpurse
source ~/.cutpurse/env.sh
./scripts/test.sh -v              # 8/8, the exploits actually run
```

No keys, no network, nothing installed system-wide. The chain path is three more
scripts: `scripts/keys.sh` (throwaway keys), `scripts/deploy.sh` (eleven
packages) and `scripts/demo.sh` (four attacks, four refusals).

## Why this over the other entries

Static analysis of Gno realms (e.g. rule-based scanners) reports *where* a
pattern appears. Cutpurse reports *what the attacker gets* and *which single
decision stops it*, and it proves both by execution. It is also a teaching
artifact: each exhibit is small enough to read in two minutes, and each patch
is a one-line diff a reviewer can accept.

## Feasibility and roadmap

Shipped: four exhibits, four twins, the attacker realm, the scenario suite, the
deploy and demo scripts, the recorded transcript.

Next, in order:

1. More classes from the guide: ephemeral-realm payment guards, storage
   collisions between realms, `/p/` embedding traps, `OriginSend` misuse.
2. `cutpurse run <your-realm>` — point the attacker at a third-party realm and
   get a pass/fail on the same eight intents.
3. A gnoweb view: each exhibit rendered with its tab, till and owner, so the
   museum is browsable on-chain.
4. CI template: run the suite on every push, fail on a regression in the
   patched twins.

## Honest limits

- Four classes, not all of them; the guide lists more and the README says so.
- The patched twins are hand-written, not generated.
- Onyx (`onyx-1`) currently runs `code_submission_policy = inert`, so a
  submitted package is stored but not executed until a chain approver acts.
  The executable demo therefore runs on a local `gnodev` chain built from the
  gno v1.8.0 tag; the same packages and transactions apply unchanged to Onyx
  once approved.

## Links

- The museum as a page: `docs/museum/index.html` (generated from the recorded run)
- The checker: `./scripts/check.sh <realm tree>` — the same four shapes, found in
  any realm, falsified against the eight museum realms
- Source: `<repo url>`
- Transcript: `docs/DEMO.md`
- Exhibit details: `docs/EXHIBITS.md`
- The question every exhibit answers: *what can an ordinary, unprivileged
  attacker do to make my realm pay them?*
