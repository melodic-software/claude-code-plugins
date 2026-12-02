# Pair co-occurrence: does skill B get invoked where skill A ran?

Reference for `scripts/skill-pair-cooccurrence.sh`. A different question from visibility,
answered from the same skill events `scripts/skill-events.sh` prints: not *can* the model see a
skill, but does one skill's run actually coincide with another's in the same session. The case it
was written for is "skill X's instructions tell the model to invoke skill Y, does that happen?"

```bash
scripts/skill-events.sh | scripts/skill-pair-cooccurrence.sh --events - --pair implementation:implement,tdd:principles
scripts/skill-events.sh | scripts/skill-pair-cooccurrence.sh --events - --pair a:b,c:d --json
```

| Flag | Meaning |
|---|---|
| `--events PATH` | skill events, one JSON line each, as `skill-events.sh` prints them; `-` reads stdin |
| `--pair A,B` | ordered pair, caller first |
| `--floor-days N` | minimum observed span before any rate is reportable (default 30) |
| `--floor-groups N` | minimum caller-bearing sessions before any rate is reportable (default 5) |
| `--json` | one JSON object instead of prose |

Exit `0` for a reading (verdict **or** withheld), `2` for a missing or unreadable events file or a
missing `jq`, `3` for bad arguments. A row without a timestamp, skill or session id is skipped.

## It is a proxy: do not strip the caveat

No skill event names the skill whose instructions caused it. The script cannot observe "Y was
invoked *by* X", only that both fired in the same session, ordered by timestamp. A Y the user
typed by hand in that session counts identically to one X produced.

The caveat prints in **both** renderers, prose and `--json`. A machine consumer stripping it is
the same defect as a human not seeing it.

## It inherits the refusal

Below the 30-day exposure floor, the same constant `audit_skill_visibility.py` uses, or below
the minimum denominator, the script returns `WITHHELD` with a reason instead of a small number.

**The empty denominator is the trap it exists to refuse.** If the caller never ran, "0% of its
sessions also used the callee" is a claim about a population that was never observed, not a rate
of zero. That inversion is the whole reason for a separate branch, and it carries a regression
test verified to fail when the branch is removed.

## The nearer signal

On OTEL rows, `invocation_trigger` separates a skill the model reached for unprompted from one a
user typed or another skill nested; transcript rows carry it only for a typed command. That is the
axis a "does the model reach for it unprompted" question wants, and the tier model gates it as
`T-full`-only.

- **Pointer**: for the attribute's values, fetch
  [monitoring usage: skill activated event](https://code.claude.com/docs/en/monitoring-usage#skill-activated-event)
  live.
