#!/usr/bin/env python3
"""Render the museum page from the recorded run.

Reads docs/demo.json (written by scripts/demo.sh) and the eight realm sources,
and writes docs/museum/index.html. Every number on the page comes from the JSON,
so the page cannot drift from the evidence; every code excerpt is cut out of the
file it names, so it cannot drift from the code either.

    python3 scripts/report.py
"""

from __future__ import annotations

import html
import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
DEMO = ROOT / "docs" / "demo.json"
OUT = ROOT / "docs" / "museum" / "index.html"

# What each exhibit is, in the museum's own words. The numbers are not here.
CASES = {
    "tavern": {
        "guide": "security guide 5.6",
        "charge": "The caller names the patron.",
        "story": "PayTab takes the patron as an argument, so the thief settles "
                 "someone else's tab into its own pocket.",
        "vuln": [("realms/tavern/tavern.gno", "PayTab")],
        "fix": [("realms/tavernfix/tavernfix.gno", "PayTab")],
        "decision": "the patron is cur.Previous().Address(), not an argument",
    },
    "ledger": {
        "guide": "security guide 5.1",
        "charge": "A pointer into live realm state.",
        "story": "AccountOf hands out a *Account from the realm's own map, and the "
                 "exported Transfer method writes through it from outside.",
        "vuln": [("realms/ledger/ledger.gno", "AccountOf"),
                 ("realms/ledger/ledger.gno", "Transfer")],
        "fix": [("realms/ledgerfix/ledgerfix.gno", "AccountOf")],
        "decision": "AccountOf returns AccountView, a copy, so there is nothing to write through",
    },
    "hook": {
        "guide": "security guide 5.3",
        "charge": "The realm runs the caller's code.",
        "story": "ApplyHook calls a function the caller supplied, under the vault's "
                 "own authority. That function calls Withdraw, and the owner slot "
                 "moves to the thief.",
        "vuln": [("realms/hook/hook.gno", "ApplyHook")],
        "fix": [("realms/hookfix/hookfix.gno", "SetOwner")],
        "decision": "there is no hook: the owner is set only from inside the realm",
    },
    "teller": {
        "guide": "security guide 5.4",
        "charge": "An interface with no canonical-type check.",
        "story": "Draw accepts any value that implements Teller, so the thief passes "
                 "one that reports an unlimited balance and charges nothing. CashOut "
                 "then pays the credit from the desk's real coins.",
        "vuln": [("realms/teller/teller.gno", "Draw")],
        "fix": [("realms/tellerfix/tellerfix.gno", "Draw")],
        "decision": "the accepted type is the realm's own unexported one, t.(*teller)",
    },
}


def extract_func(rel: str, name: str) -> str:
    """Return the source of func/method `name` from a file, by brace counting."""
    src = (ROOT / rel).read_text()
    pat = re.compile(
        r"^func (?:\([^)]*\) )?" + re.escape(name) + r"\(.*$", re.M
    )
    m = pat.search(src)
    if not m:
        raise SystemExit(f"{rel}: no func {name}")
    i = src.index("{", m.start())
    depth = 0
    for j in range(i, len(src)):
        if src[j] == "{":
            depth += 1
        elif src[j] == "}":
            depth -= 1
            if depth == 0:
                return src[m.start():j + 1]
    raise SystemExit(f"{rel}: unbalanced braces in {name}")


def excerpt(a: str, b: str, context: int = 2):
    """Trim two functions to the lines that differ, plus `context` lines each side.

    The museum's point is the decision, not the body, so both excerpts show the
    same window: the changed lines and their immediate neighbours, elided with a
    single marker line.
    """
    import difflib

    al, bl = a.splitlines(), b.splitlines()
    ops = [o for o in difflib.SequenceMatcher(None, al, bl).get_opcodes() if o[0] != "equal"]
    if not ops:
        return a, b
    a0 = max(0, ops[0][1] - context)
    a1 = min(len(al), ops[-1][2] + context)
    b0 = max(0, ops[0][3] - context)
    b1 = min(len(bl), ops[-1][4] + context)

    def cut(lines, lo, hi, head, tail):
        out = lines[lo:hi]
        if head:
            out = ["\u2026"] + out
        if tail:
            out = out + ["\u2026"]
        return "\n".join(out)

    return (
        cut(al, a0, a1, a0 > 0, a1 < len(al)),
        cut(bl, b0, b1, b0 > 0, b1 < len(bl)),
    )


def dedent(s: str) -> str:
    lines = s.splitlines()
    pad = min((len(l) - len(l.lstrip()) for l in lines if l.strip()), default=0)
    return "\n".join(l[pad:] for l in lines)


def fmt(value) -> str:
    """5000000 -> 5,000,000; addresses pass through."""
    if isinstance(value, int):
        return f"{value:,}"
    return str(value)


def code_block(rel: str, name: str, kind: str, body_text: str) -> str:
    body = html.escape(dedent(body_text))
    return (
        f'<figure class="code code--{kind}">'
        f'<figcaption>{html.escape(rel)} <span>{html.escape(name)}</span></figcaption>'
        f"<pre><code>{body}</code></pre></figure>"
    )


CSS = """
:root {
  --paper: #f4f1ea;
  --ink: #14131a;
  --muted: #6a655c;
  --rule: #d6cfc0;
  --theft: #8b1e26;
  --refuse: #1e5135;
  --serif: "Iowan Old Style", "Palatino Linotype", Palatino, Georgia, serif;
  --mono: ui-monospace, "SF Mono", Menlo, Consolas, monospace;
}
* { box-sizing: border-box; }
html { -webkit-text-size-adjust: 100%; }
body {
  margin: 0; background: var(--paper); color: var(--ink);
  font-family: var(--serif); font-size: 18px; line-height: 1.55;
}
.wrap { max-width: 1040px; margin: 0 auto; padding: 0 28px 96px; }
a { color: inherit; text-decoration-thickness: 1px; text-underline-offset: 3px; }
a:focus-visible, button:focus-visible {
  outline: 2px solid var(--ink); outline-offset: 3px;
}
.masthead { padding: 64px 0 28px; border-bottom: 2px solid var(--ink); }
.kicker {
  font-family: var(--mono); font-size: 12px; letter-spacing: .18em;
  text-transform: uppercase; color: var(--muted); margin: 0 0 18px;
}
h1 {
  font-size: clamp(40px, 7vw, 68px); line-height: .95; margin: 0 0 14px;
  font-weight: 600; letter-spacing: -.015em;
}
.standfirst { font-size: 21px; margin: 0; max-width: 46ch; color: var(--ink); }
.meta {
  display: flex; flex-wrap: wrap; gap: 8px 32px; margin: 26px 0 0;
  font-family: var(--mono); font-size: 12.5px; color: var(--muted);
}
.meta b { color: var(--ink); font-weight: 600; }
.case {
  display: grid; grid-template-columns: 76px 1fr; gap: 0 26px;
  padding: 44px 0 40px; border-bottom: 1px solid var(--rule);
}
.case-no {
  font-family: var(--mono); font-size: 13px; color: var(--theft);
  letter-spacing: .12em; padding-top: 12px;
}
h2 { font-size: clamp(30px, 4.2vw, 42px); line-height: 1.05; margin: 0 0 6px; font-weight: 600; }
h2 .pkg { font-family: var(--mono); font-size: .62em; letter-spacing: -.01em; }
.charge { font-style: italic; font-size: 21px; margin: 0 0 4px; }
.guide {
  font-family: var(--mono); font-size: 12px; color: var(--muted);
  letter-spacing: .08em; text-transform: uppercase; margin: 0 0 22px;
}
.story { margin: 0 0 26px; max-width: 62ch; }
.ledger {
  display: grid; grid-template-columns: 1fr 44px 1fr; align-items: end;
  gap: 0 10px; padding: 20px 0 22px; border-top: 1px solid var(--rule);
  border-bottom: 1px solid var(--rule); margin-bottom: 22px;
}
.cell-label {
  font-family: var(--mono); font-size: 11px; letter-spacing: .16em;
  text-transform: uppercase; color: var(--muted); margin: 0 0 6px;
}
.value {
  font-family: var(--mono); font-size: clamp(26px, 4vw, 38px); line-height: 1.1;
  margin: 0; word-break: break-all; font-variant-numeric: tabular-nums;
}
.cell--after .value { color: var(--theft); }
.cell--after.is-untouched .value { color: var(--ink); }
.arrow { font-family: var(--mono); font-size: 24px; color: var(--muted); padding-bottom: 6px; text-align: center; }
.note { font-family: var(--mono); font-size: 12px; color: var(--muted); margin: 10px 0 0; }
.controls { display: flex; flex-wrap: wrap; gap: 12px; align-items: center; margin-bottom: 26px; }
button {
  font-family: var(--mono); font-size: 13px; letter-spacing: .04em;
  background: transparent; color: var(--ink); border: 1px solid var(--ink);
  padding: 9px 16px; cursor: pointer; min-height: 40px;
}
button:hover { background: var(--ink); color: var(--paper); }
button[disabled] { opacity: .55; cursor: progress; }
button[aria-pressed="true"] { background: var(--ink); color: var(--paper); }
button.twin[aria-pressed="true"] { background: var(--refuse); border-color: var(--refuse); color: var(--paper); }
.live {
  position: absolute; width: 1px; height: 1px; margin: -1px; padding: 0;
  overflow: hidden; clip: rect(0 0 0 0); white-space: nowrap; border: 0;
}
.stamp {
  font-family: var(--mono); font-size: 12px; letter-spacing: .16em;
  text-transform: uppercase; color: var(--refuse); border: 1px solid var(--refuse);
  padding: 7px 12px; opacity: 0; transition: opacity .18s ease;
}
.stamp.on { opacity: 1; }
.codes { display: grid; grid-template-columns: 1fr 1fr; gap: 22px; }
.code { margin: 0; min-width: 0; }
.code figcaption {
  font-family: var(--mono); font-size: 11px; letter-spacing: .1em; color: var(--muted);
  text-transform: uppercase; margin-bottom: 8px; overflow-wrap: anywhere;
}
.code figcaption span { color: var(--ink); }
.code pre {
  margin: 0; padding: 14px 16px; background: #efeade; border-left: 3px solid var(--rule);
  font-size: 12px; line-height: 1.55;
}
.code--vuln pre { border-left-color: var(--theft); }
.code--fix pre { border-left-color: var(--refuse); }
.code code { font-family: var(--mono); white-space: pre-wrap; overflow-wrap: anywhere; }
.decision {
  font-family: var(--mono); font-size: 13px; margin: 22px 0 0; padding: 12px 0 0;
  border-top: 1px solid var(--rule); color: var(--ink);
}
.decision b { color: var(--refuse); font-weight: 600; }
.foot { padding-top: 44px; }
.foot h3 { font-size: 13px; font-family: var(--mono); letter-spacing: .16em; text-transform: uppercase; color: var(--muted); margin: 0 0 12px; font-weight: 400; }
.foot pre {
  background: #efeade; border-left: 3px solid var(--ink); padding: 14px 16px;
  overflow-x: auto; font-family: var(--mono); font-size: 13px; margin: 0 0 24px;
}
.foot p { max-width: 68ch; }
.limits { font-size: 15.5px; color: var(--muted); }
.limits li { margin-bottom: 6px; }
@media (max-width: 820px) {
  .wrap { padding: 0 18px 72px; }
  .case { grid-template-columns: 1fr; gap: 0; }
  .case-no { padding-top: 0; margin-bottom: 8px; }
  .ledger { grid-template-columns: 1fr; gap: 14px; }
  .arrow { display: none; }
  .codes { grid-template-columns: 1fr; }
}
@media (prefers-reduced-motion: reduce) {
  * { transition: none !important; animation: none !important; }
}
"""

JS = """
(function () {
  var still = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  document.querySelectorAll('.case').forEach(function (card) {
    var realm = card.dataset.realm;
    var before = card.querySelector('.cell--before .value').textContent;
    var cellAfter = card.querySelector('.cell--after');
    var after = cellAfter.querySelector('.value');
    var afterValue = after.dataset.after;
    var run = card.querySelector('button.run');
    var twin = card.querySelector('button.twin');
    var stamp = card.querySelector('.stamp');
    var live = card.querySelector('.live');

    run.addEventListener('click', function () {
      if (run.disabled) return;
      run.disabled = true;
      after.textContent = before;
      cellAfter.classList.add('is-untouched');
      live.textContent = realm + ': before the attack, ' + before;
      var settle = function () {
        after.textContent = afterValue;
        cellAfter.classList.remove('is-untouched');
        live.textContent = realm + ': after the attack, ' + afterValue;
        run.disabled = false;
      };
      if (still) { settle(); } else { setTimeout(settle, 750); }
    });

    twin.addEventListener('click', function () {
      var on = twin.getAttribute('aria-pressed') !== 'true';
      twin.setAttribute('aria-pressed', on ? 'true' : 'false');
      stamp.classList.toggle('on', on);
      live.textContent = on
        ? realm + ': the patched twin refuses the same call'
        : realm + ': patched twin result hidden';
    });
  });
})();
"""


def case_code(c: dict) -> tuple[str, str]:
    """Return (vulnerable html, patched html) with only the differing lines shown."""
    vrel, vname = c["vuln"][0]
    frel, fname = c["fix"][0]
    vtxt, ftxt = excerpt(extract_func(vrel, vname), extract_func(frel, fname))
    vuln = code_block(vrel, vname, "vuln", vtxt)
    fix = code_block(frel, fname, "fix", ftxt)
    for rel, name in c["vuln"][1:]:
        vuln += code_block(rel, name, "vuln", extract_func(rel, name))
    return vuln, fix


def commas(text: str) -> str:
    """5000000 -> 5,000,000 inside a free-text note."""
    text = text.replace("->", "\u2192")
    return re.sub(r"(?<![\d,])(\d{4,})(?!\d)", lambda m: f"{int(m.group(1)):,}", text)


def render() -> str:
    demo = json.loads(DEMO.read_text())
    rows = {e["realm"]: e for e in demo["exhibits"]}
    order = ["tavern", "ledger", "hook", "teller"]

    cases = []
    for i, realm in enumerate(order, start=1):
        e = rows[realm]
        c = CASES[realm]
        vuln_html, fix_html = case_code(c)
        after_cls = "cell--after"
        cases.append(
            f"""
      <article class="case" data-realm="{html.escape(realm)}">
        <div class="case-no">{i:02d}</div>
        <div>
          <h2><span class="pkg">realms/</span>{html.escape(realm)}</h2>
          <p class="charge">{html.escape(c['charge'])}</p>
          <p class="guide">{html.escape(c['guide'])}</p>
          <p class="story">{html.escape(c['story'])}</p>

          <div class="ledger">
            <div class="cell cell--before">
              <p class="cell-label">before &middot; {html.escape(e['label'])}</p>
              <p class="value">{html.escape(fmt(e['before']))}</p>
            </div>
            <div class="arrow" aria-hidden="true">&rarr;</div>
            <div class="{after_cls}">
              <p class="cell-label">after &middot; {html.escape(e['label'])}</p>
              <p class="value" data-before="{html.escape(fmt(e['before']))}"
                 data-after="{html.escape(fmt(e['after']))}">{html.escape(fmt(e['after']))}</p>
            </div>
          </div>
          <p class="note">{html.escape(commas(e['note']))}</p>

          <div class="controls">
            <button type="button" class="run">replay the run</button>
            <button type="button" class="twin" aria-pressed="false">aim it at the patched twin</button>
            <span class="stamp" aria-hidden="true">refused</span>
          </div>
          <p class="live" aria-live="polite"></p>

          <div class="codes">
            {vuln_html}
            {fix_html}
          </div>
          <p class="decision">the patch is one decision: <b>{html.escape(c['decision'])}</b></p>
        </div>
      </article>"""
        )

    refused = sum(1 for e in demo["exhibits"] if e.get("patch_refused"))
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Cutpurse &mdash; an executed-attack museum for Gno realms</title>
<meta name="description" content="Four Gno realms, four executed thefts, four patches that refuse the same call.">
<style>{CSS}</style>
</head>
<body>
<div class="wrap">

  <header class="masthead">
    <p class="kicker">Evidence dossier &middot; Gno.land</p>
    <h1>Cutpurse</h1>
    <p class="standfirst">Four realms built around one anti-pattern each, robbed by
    an unprivileged attacker, then handed the same call again after the patch.</p>
    <p class="meta">
      <span><b>{len(demo['exhibits'])}</b> exhibits</span>
      <span><b>{len(demo['exhibits'])}</b> attacks executed</span>
      <span><b>{refused}</b> patches refused the same call</span>
      <span>chain <b>{html.escape(demo['chain_id'])}</b></span>
      <span>deployer <b>{html.escape(demo['deployer'])}</b></span>
      <span>loot <b>{fmt(demo['loot_ugnot'])} ugnot</b> per exhibit</span>
    </p>
  </header>
{''.join(cases)}
  <footer class="foot" id="reproduce">
    <h3>Reproduce it</h3>
    <pre>./scripts/install.sh            # Go + gno v1.8.0 into ~/.cutpurse
source ~/.cutpurse/env.sh
gno test ./realms/e2e -v        # the eight tests: four attacks, four refusals

ADDR=&lt;deployer&gt; ./scripts/deploy.sh
ADDR=&lt;deployer&gt; PATRON=&lt;patron&gt; ./scripts/demo.sh   # writes docs/demo.json

./scripts/check.sh ./realms     # the same four shapes, found in any realm</pre>
    <h3>What this page is</h3>
    <p>Every number above was read from <code>docs/demo.json</code>, which
    <code>scripts/demo.sh</code> writes while it runs the attack on a live chain;
    every code excerpt is cut out of the file named above it. The buttons replay
    that recorded run &mdash; they do not execute anything. The same four shapes
    are what <code>./scripts/check.sh</code> looks for in an arbitrary realm, and
    these eight realms are the test set it is falsified against.</p>
    <h3>Honest limits</h3>
    <ul class="limits">
      <li>Four classes, not all of them. The security guide lists more, and the README says so.</li>
      <li>The patched twins are hand-written, not generated.</li>
      <li>The attacker is a realm, not a wallet: no keys, no roles, no trusted peer.</li>
      <li>The run was recorded on a local <code>gnodev</code> chain. Onyx runs
      <code>code_submission_policy = inert</code>, so a submitted realm is stored
      but not executed until the chain's approver acts.</li>
    </ul>
    <p><a href="../../README.md">README</a> &middot;
       <a href="../EXHIBITS.md">the exhibits in detail</a> &middot;
       <a href="../DEMO.md">the transcript</a></p>
  </footer>

</div>
<script>{JS}</script>
</body>
</html>
"""


def main() -> None:
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(render())
    print(f"wrote {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
