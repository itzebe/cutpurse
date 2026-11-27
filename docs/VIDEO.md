# Recording the demo (90 seconds)

The submission needs a video. This is the shot list: what to type, what to say,
and what must be on screen when you say it. Record the terminal at a readable
font size (16–18 pt) and 1280×720 or larger.

Prepare once, before recording:

```sh
source ~/.cutpurse/env.sh          # or your own GNOROOT + gno on PATH
cd cutpurse
clear
```

Have `docs/DEMO.md` open in a second window for the on-chain numbers.

---

## 0:00–0:10 — cold open, no talking

Type and run:

```sh
gno test ./realms/e2e -v
```

Eight lines scroll past, all `--- PASS`. Let them land. This is the whole
claim of the entry in one command: the exploits run.

**Say:** "Four Gno realms, four real thefts, four patches that refuse the same
call. This is Cutpurse."

## 0:10–0:25 — what the exhibits are

Cut to the table in `README.md` (or `docs/EXHIBITS.md`).

**Say:** "Each exhibit is a small realm built around one anti-pattern from the
Gno security guide: caller identity taken from an argument, a pointer into live
realm state, a callback run under the realm's own authority, and an interface
accepted without a canonical-type check. Each ships twice — vulnerable, and
patched."

## 0:25–0:50 — exhibit 1 on a live chain

```sh
# patron deposits 5 GNOT into the tavern
gnokey maketx call -pkgpath $B/tavern -func Deposit -send 5000000ugnot ...
# the thief settles the patron's tab into its own pocket
gnokey maketx call -pkgpath $B/attacker -func Rob -args $PATRON -args 5000000 ...
```

Then show the before/after from `docs/DEMO.md`:

```
patron tab  before : (5000000 int64)      patron tab  after : (0 int64)
tavern till before : (5000000 int64)      tavern till after : (0 int64)
```

**Say:** "The patron's tab is gone and the till is empty. The thief never held a
key to either. Now the patched twin gets the identical call:"

```sh
gnokey maketx call -pkgpath $B/attacker -func TryPatched -args 5000000 ...
```

The transaction fails with `tavernfix: the patron is the caller`.

## 0:50–1:10 — exhibit 3, the one that looks like magic

Show the owner change from the transcript:

```
vault owner before : ("g1txfv8…" .uverse.address)
vault owner after  : ("g12av79fy0v8wk8t8su7v39d7nhnm22a0x33rcyz" .uverse.address)
```

**Say:** "The vault ran the thief's function under its own authority. The
owner slot is now the attacker realm, and the coins left with it. The patch is
one decision: store data, never execute a caller's function."

## 1:10–1:25 — why this wins

**Say:** "A scanner tells you which line looks wrong. Cutpurse tells you what
the attacker gets and which single decision stops them — and it proves both by
running them, in the VM and on a chain. Every number in the repo is a
transcript, and every transcript has the command that produced it."

## 1:25–1:30 — close

On screen: repo URL, `docs/DEMO.md`, and the one-liner.

```
Cutpurse — an executed-attack security museum for Gno realms.
```

---

## Rules for the recording

- One take is fine; do not fake a failure or a success. If a command fails,
  show it and say what it means.
- Do not claim a testnet deployment you do not have. The chain segment runs on
  a local `gnodev` chain; say "local chain" out loud if it comes up.
- Keep the terminal scrollback visible: the transcript is the evidence.
