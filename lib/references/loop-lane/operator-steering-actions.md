# Operator steering through GitHub state: actions

Lanes run on separate machines under separate Claude accounts, and the peer tools (`SendMessage`,
`ListAgents`) reach only same-account sessions, so no session can message a lane on another
machine. The attended operator is a person. That person, or an `attend-queue` session acting for
that person, steers a lane only through GitHub state the lane already reads: labels, the Work status
field, claims, and the PR hold. No agent relays another agent's summary; each lane's own telemetry
comment is its report of record. The commands below take `R=<owner>/<repo>`.

**Read a lane.** `/work-items:morning-brief` reads every lane's telemetry comment. To read one
directly, find the open `recurring` issue whose first body line is that lane's marker (or the issue
its launch config names) and print its sentinel comments, one per instance:

```bash
gh issue list -R "$R" --state open --label recurring --search '"harness-ops:lane-telemetry" in:body' \
  --limit 100 --json number,title,body \
  --jq '.[] | select(.body | startswith("<!-- harness-ops:lane-telemetry marker=work-loop -->")) | "\(.number) \(.title)"'
gh api "repos/$R/issues/<n>/comments" --paginate \
  --jq '.[] | select(.body | startswith("<!-- harness-ops:lane-telemetry marker=")) | .body'
```

The telemetry comment is written only by the instance its marker names; the operator never edits
it. A lane re-reads its durable state block every cycle, so a hand-edited field is overwritten or
misread. A future `paused_until` is misread harmfully: a restarting instance sees a block that is
not stale, takes the live-collision branch ([invariants-telemetry-collision.md](invariants-telemetry-collision.md)), escalates, and stops.

**Skip an issue (worker lane).** Apply the human-gated role label, resolved from the binding rather
than typed as a literal ([escalation.md](escalation.md)), and say why in a plain comment. Run it from a checkout of `$R`: the
binding resolves from the same root the tracker seam uses. Resolve that root in its own Bash calls
first (`printenv CLAUDE_PROJECT_DIR`, and when that prints nothing, `git rev-parse --show-toplevel`)
and write the printed path in place of `<project root>`, so a worktree-isolated session can run the
snippet as written
([Project root](../../../plugins/work-items/reference/tracker-seam.md#project-root)).

```bash
F="<project root>/config/work-items.yaml"
[[ -f "$F" ]] || F="<project root>/docs/conventions/work-items.yaml"
L=$(yq -o=json -e '.tracker' "$F" 2>/dev/null |
  jq -r '.config.role_labels["human-gated"] // empty' 2>/dev/null)
L=${L:-needs-human}
gh issue edit <n> -R "$R" --add-label "$L"
gh issue comment <n> -R "$R" --body "Parked by operator: <reason>."
```

When an `attend-queue` session writes this comment, or the hold comment in
[operator-steering-confirm.md](operator-steering-confirm.md), on the operator's
behalf, it opens with the
[AI disclaimer](../../../plugins/work-items/reference/ai-disclaimer.md) when that file's setting
resolves `true`; the operator's own words need none.

`list-frontier --autonomous` excludes that label whatever the item's Work status, so `work-loop`
stops selecting the item from its next cycle-start snapshot. The comment carries no machine marker,
which is what marks the item operator-parked rather than lane-escalated ([escalation.md](escalation.md)). To return the item,
remove the label, and when its Work status is a hold state (`needs-human`, `needs-owner-decision`,
`needs-reporter-info`, `needs-spec`) set the field off it too, because with no hold label left that
state still keeps the item off the frontier. Any assignee also keeps an item off the frontier, and an
assignee with no lease comment is never reclaimed, but session-start reclaim unassigns the holder
of an expired lane lease, which is you when the lanes share your GitHub login. Prefer the label,
and never write a lease marker by hand: the tracker
[CONTRACT](../../../plugins/work-items/tools/work-item-tracker/CONTRACT.md#lease-protocol) owns
claims.

Neither step recalls a worker already dispatched on the item: `/work-items:work` checks the
frontier at selection, not after its claim. To keep that work from merging, hold its PR.

**Keep the lanes off work a local session owns.** When a local Claude Code session will do the work
itself, apply the session-owned role label, not the human-gated one (default `session-owned`, key
`config.role_labels["session-owned"]`), resolved from the binding the same way. The human-gated
label means an owner decision is needed; the session-owned label means no decision is pending and
the lanes skip the item. Intake triage,
the triage sweep, intake re-entry, the WIP cap, the issue lane's admission and the unblock sweep
skip it, and `list-frontier --autonomous` excludes it, so
`work-loop` never admits it, while the interactive frontier keeps it for the owning session. The
label is about ownership only. It does not say whether a person drives the run.

```bash
F="<project root>/config/work-items.yaml"
[[ -f "$F" ]] || F="<project root>/docs/conventions/work-items.yaml"
L=$(yq -o=json -e '.tracker' "$F" 2>/dev/null |
  jq -r '.config.role_labels["session-owned"] // empty' 2>/dev/null)
L=${L:-session-owned}
gh issue edit <n> -R "$R" --add-label "$L"
```
