# migrate: the cutover

## `cutover-check`, read-only

```bash
<plugin-root>/skills/migrate/scripts/cutover-check.sh --repo <repo> [--repo <repo> ...]
```

Four graded conditions. Each prints `[MET]`, `[UNMET]` or `[UNREACH]` with the evidence behind it,
and the run exits non-zero unless every one is `[MET]`.

| Condition | What it reads |
|---|---|
| 1, the remote flag | The shipped bundle's code default for the flag, resolved at run time (the identifier is minifier-assigned and the offsets are per build, so neither is ever hardcoded), and the `env-vars` feature-flag list fetched live. Either the default being true or the AGENTS.md bullet being gone satisfies it |
| 2, CI | Every `claude-code-action` pin from `plan-migration.sh`'s `ACTION` rows, mapped to the CLI it installs and compared against the floor, plus the recorded CI canary |
| 3, the local canary | One metered `claude -p` turn per cwd, **with no tools available**, against a lone non-empty `AGENTS.md` in a scratch directory the script creates and removes: one under home, one on a second drive or path. Why no tools, and the measurement behind it: [`reference/verification.md`](verification.md), "Asking Claude" |
| 4, path detection | Every `PATHDET` row, matched against the repository's reviewed `.claude/cutover-pathdet-ack.txt` |

One more probe is **reported, not graded**: the nested write trigger, one metered `claude -p` turn
offered **only the Write tool** that writes into `sub/` of a scratch tree with a root and a `sub/`
`AGENTS.md` and no `CLAUDE.md`. It prints `[LOADS]`, `[NO-LOAD]` or `[UNREACH]`; condition G reads it.

**`[UNREACH]` is never a pass.** A probe that could not measure is not a condition that holds, and
the script treats an unreadable bundle, a restructured docs page, a pin outside the release map and
a canary that neither loaded nor cleanly refused all the same way.

**Condition 3 is a token canary, not `verify-load.sh`.** That script detects a load through an
`InstructionsLoaded` hook, which our 2.1.278 run in `reference/sources.md` saw miss a directly read
`AGENTS.md`; keeping the token canary keeps Condition 3 version-independent across mixed-version
fleets. Which loads fire the hook on current builds:
[InstructionsLoaded](https://code.claude.com/docs/en/hooks#instructionsloaded). `verify-load.sh`
stays the instrument for every **shimmed** surface, where the load arrives as an import.

**Condition 4 needs a human first.** A grep cannot tell "reads `CLAUDE.md` as an instruction file"
from "locates a path by its existence", and that distinction is the condition, so the judgment lives
in a reviewed file and the default fails closed. Each row of
`.claude/cutover-pathdet-ack.txt` is tab-separated `<path>` / `<the trimmed source line>` /
`<one-line reason>`, with `#` comments. Matching is on path plus exact source text, never line
number: a row that moves still matches, and a row whose code changed falls out and has to be
re-reviewed. An unacknowledged row is `[UNMET]` and is named, **and so is a row whose reason is
empty**: the reason is the review, and a path plus a copy of the line is only the match key.
**No path convention exempts anything, test trees included**: in this fleet the one real blocker
lives under `tests/`. `.claude/` is scanned like any other tree, because a hook or helper script
there locates a path the same way. Two things are out of the scan and the condition prints both:
markdown, which locates no path, and the acknowledgement list itself, whose every line quotes a
detector by design.

## `remove-shims`, one repository per run

```bash
<plugin-root>/skills/migrate/scripts/remove-shims.sh --root <repo> --confirm
```

**`--confirm` is the operator's word, never yours.** Add it only after the operator has named this
repository and said yes to it in this conversation: not pre-emptively, not because the check passed,
and never carried over from a yes given about a different repository. Run it without `--confirm`
first, show the operator what it prints, and wait.

**It is deliberately not in this skill's `allowed-tools`.** Every other script this skill runs
is, except `fetch-docs.sh` and `docs-cache.sh` (step 3 says why). This one deletes files, so it
takes a permission prompt every time rather than running on the skill's standing grant.

It refuses far more often than it acts, and every gate fails closed. Without `--confirm` it prints
what removal costs and stops. With it, it refuses unless the **installed** `harness-memory` and
`instruction-placement` carry the corrected doctrine, read as the **lowest** version installed in
any scope, because the stale copy is the one that answers in the repository being de-shimmed (an
older cached build advises it straight back to the old shape), unless `cutover-check` reports every graded condition
`[MET]` in that same run, and unless every instruction directory is already at the target shape. A
zero-byte `AGENTS.md` cannot be canaried, so it is never de-shimmed.

Root and nested shims come out **together**, since a root `CLAUDE.md` decides whether a lone nested
`AGENTS.md` is read ([when Claude Code reads AGENTS.md](https://code.claude.com/docs/en/memory#when-claude-code-reads-agents-md)):
removing one without the other leaves files that review as correct and load nothing.

**The nested canary runs from the nested directory, and its line has to be unique.** Running from
that directory loads its `AGENTS.md` and every ancestor's (probe record:
[`reference/sources.md`](sources.md), "The nested write trigger"), so no Read is needed. It also
means a line the nested file shares with the root file is answered by the **root** file, so the
nested surface would pass while loading nothing of its own. The canary line is therefore the longest
plain line **contained in** no line of any other `AGENTS.md` that loads beside it, ancestors above
the repository root included, and a file with no such line is refused **before** anything is
removed. Containment, not equality: the canary passes on a substring match, so an ancestor line
carrying the same sentence plus a clause answers the probe exactly as an identical one would.

After removal it runs one canary per de-shimmed directory against that line of
that directory's own `AGENTS.md`, so **no token is written into a real repository**, and any miss,
any canary that could not measure, and any failure part way through the removal restores every shim
the run removed. The restore writes the one import line back and verifies it byte for byte, rather
than asking git for an index copy a staged edit may have replaced; a restore that did not land says
so and the run still exits non-zero.

Removal is priced, and the price is printed before the confirmation: removing shims drops the
guaranteed `InstructionsLoaded` import event on builds that do not fire it for a directly read
`AGENTS.md` (check [InstructionsLoaded](https://code.claude.com/docs/en/hooks#instructionsloaded)
live) and leaves the other direct-read differences in effect ([`reference/sources.md`](sources.md),
"What shim removal costs"). That is a decision to make, not tidying. With a nested `AGENTS.md` the price also names the nested write-trigger loss, and
again after the probe unless it printed `[LOADS]`; the run does not refuse on it, since condition G
decides that before `--confirm`. With no nested `AGENTS.md` the probe is skipped.
