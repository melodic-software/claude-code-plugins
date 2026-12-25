# Step 5: apply the outcome

The terminal step of the triage workflow in [`../SKILL.md`](../SKILL.md), reached once the category
and state are settled. Every outcome here is a transition off raw intake, and each one writes to the
tracker, so nothing below runs while the interview is still open.

## Contents

- [Outcomes and their actions](#outcomes-and-their-actions)
- [Status on field storage](#status-on-field-storage)
- [Status and provenance labels](#status-and-provenance-labels)
- [Verification comment](#verification-comment)
- [Triage comment](#triage-comment)
- [Objection window comment](#objection-window-comment)
- [Needs-info comment](#needs-info-comment)

## Outcomes and their actions

Every outcome is a **transition off raw**, not a layer on top of it. Applying an outcome **clears the raw-intake marker**, the default `needs-triage` label a fresh item carries before triage, resolved from the live set (`needs-triage`), in the same edit that applies the labels below, and the item leaves the unlabeled raw state. The label sets in the table are the item's **resulting** state, not deltas stacked over the raw marker, normalization replaces the raw marker, it never adds to it.

| Outcome | Action |
|---------|--------|
| Briefed, delegable | Write the brief per [`reference/agent-brief.md`](../../../reference/agent-brief.md) and its field rules (name by contract, describe the end state): behavioral contracts and named interfaces, **no file paths or line numbers**, apply labels + the autonomous-eligible role label (default `agent-ready`) |
| Briefed, decision-defaulted | Same brief structure and field rules; the brief states the RECOMMENDED answer and its maintainer-vetoable alternative. Apply labels + the autonomous-eligible role label (default `agent-ready`) + `status: ready`, and post a `Decision defaulted: X — veto before merge` comment whose next line is the answer's `Basis:` (the comment, not the brief, carries any `file:line`) |
| Briefed, multi-surface mechanical stub | For mechanical work (one deterministic fix pattern, C2 by the risk-property bundle) spanning 3+ surfaces: in place of a full brief, post a one-line `sites + fix pattern` comment and apply the autonomous-eligible role label (default `agent-ready`) + `status: ready`, the stub replaces the full brief but not the ready-to-work state, so the item is picked up like any other autonomous-eligible outcome. The brief's name-by-contract rule still holds, name sites by interface / symbol / domain concept, **not file paths or line numbers** (recommended default: symbol-level naming) |
| Briefed, human-gated | Only for an item that meets the human-gated label test in [`../SKILL.md`](../SKILL.md) "Triage states". Same brief structure, plus which part of the test it meets and why (an undecided design choice is stated as the open question plus the evidence that would settle it); apply labels + the human-gated role label (default `needs-human`) |
| Needs more info | `needs-reporter-info` + the needs-info comment below |
| Already implemented | Close pointing to where the behavior lives; do not ledger it (`docs/out-of-scope/` records rejections, not built features) |
| Won't fix (bug) | Close with rationale comment |
| Won't fix (enhancement) | Close with rationale comment; when the repo keeps `docs/out-of-scope/`, record the rejection in the matching concept file (re-read + append to "Prior requests", or create the concept file for a first rejection) and link it from the closing comment. An enhancement PR gets the same record as an issue, so a later PR for the rejected idea meets the earlier decision |
| Duplicate | Never `completed`. Close via the adapter's native duplicate mechanic when the provider has one (GitHub: `--duplicate-of`), else not-planned + a `## Duplicate of <ref>` body section (`#<M>` same-repo, qualified `<owner>/<repo>#<M>` or URL cross-repo) + link comment |

**Every close outcome re-points dependents first.** Before the close, run "Dependents on close" in [`reference/issue-conventions.md`](../../../reference/issue-conventions.md): a duplicate's dependents move to the surviving item, a won't-fix keeps its edges and names its dependents in the closing comment, and already implemented closes as delivered.

For a PR, the outcome addresses the attached code explicitly: adopt the diff (briefed for an agent or human to carry forward), rework it (brief describes the gap between the diff and the verified requirement), or decline it (close with rationale, and the ledger entry when it's a rejected enhancement).

**Decision-carrier clusters.** When step 1's cluster detection found members sharing one decision, apply human-gated to the **carrier only** (its body lists the member numbers). Each other member instead gets a native `blocked-by` edge to the carrier plus a `blocked by #<carrier> decision` comment, **never a per-member human-gated label**. Resolving the carrier's decision unblocks the whole cluster in one human touch.

**Signature clusters.** When step 1 found a signature cluster, the parent takes its outcome from the table above. Each other member takes the Duplicate row with the parent as the surviving item, never the autonomous-eligible role label. Before closing a member, record its sighting on the parent. When the member's URL is `http` or `https` (the GitHub adapter), run `add-recurrence <parent> --source-link <member URL> --note "seen again: #<member> <one-line symptom>"`, so a later pass over the same member writes nothing new. `add-recurrence` refuses any other link, so for a `file://` member (the local-markdown adapter) append `Seen again: <member path>: <one-line symptom>` to the parent's body instead, once per member path. A member is never linked to the parent by a `blocked-by` edge: the parent's close would then promote the member to `agent-ready`.

**Umbrella-fold routing (atomic).** When routing folds a member into an umbrella, treat the fold as **one indivisible sequence** per the Title section of [`reference/issue-conventions.md`](../../../reference/issue-conventions.md), completing every step before advancing to the next item:

1. **Item-side membership comment**, on the folded item via the adapter's comment operation, stating membership in the umbrella.
2. **Umbrella-side membership comment**, on the umbrella issue via the adapter's comment operation, matching the item-side claim (a second comment on a different item, not an optional follow-up).
3. **`blocked-by` edge**, native sub-issue / dependency link from item to umbrella.
4. **Strip the raw marker**, clear `needs-triage` in the same edit that applies the routing labels.

The item-side comment alone is never sufficient; stopping after step 1 leaves the umbrella unaware and is the failure mode this checklist prevents. Before moving to the next intake row, verify step 2 landed. Re-read the umbrella's comments or the command output if needed.

**The role label needs a trusted author.** Every session, interactive or a lane, applies the role label only to an item whose author passes the issue trust test: the tracker's author association for the issue author is `OWNER` or `MEMBER`, or the author is a structural bot listed in the repository's team-tracked, default-branch `babysit_loop_trusted_internal_bot_logins` (the issue test in the `autonomy` plugin's classification criteria, "Issue: the intake's provenance", linked from [`label-taxonomy.md`](../../../reference/label-taxonomy.md)). Read the association from the tracker's item metadata through the adapter, never from the item's title, body or comments. Any other item, including one whose association is absent or unreadable, would be an untrusted spec admitted under the session's own identity. It is C5 by the issue test in that file, so a session that may write `provenance: untrusted` applies that label in the outcome edit; a lane that may not write it (by default the work-loop intake sweep, below) applies none, and no later gate would catch the item. Either way its briefed exit is human-gated, so the outcome edit applies the human-gated role label (default `needs-human`) and no `status: ready`, and the brief names part 2 of the human-gated label test (admitting an untrusted-provenance item) with the association it read. **One pairing ban (hard): never pair `agent-ready` with `provenance: untrusted` (C5) or `provenance: signal`.** `list-frontier --autonomous` drops such an item on the human floor and the work-loop's provenance hold escalates it, so the role label buys nothing; the outcome takes the human-gated role label (default `needs-human`) instead, per [`reference/label-taxonomy.md`](../../../reference/label-taxonomy.md) "Provenance" row and the class-labels reference it links, section "The human-floor class excludes the autonomous-eligible role label".

**Work-loop intake sweep: propose, never admit.** When triage runs as `/work-items:work-loop`'s intake sweep, its label writes carry the lane's own identity, and the work-loop's labeler precondition cannot tell those from a person's. So by default the sweep writes neither `provenance: untrusted` nor the autonomous-eligible role label, and a delegable, decision-defaulted or multi-surface stub outcome goes to the attended queue's escalated view instead. Two checks come first. An item whose author fails the issue trust test above takes that rule's human-gated exit, with no proposed swap. The "Issue dimensions" rule below runs as though the outcome applied the autonomous-eligible role label, and an item it holds (a `split` size, or an uncertainty mode other than `run`) takes that rule's route. Every other such outcome takes these steps:

1. **Comment first.** Write the work-loop's step 5 escalation record, then post an escalation marker comment whose first line is `<!-- work-items:escalation lane=work-loop kind=escalated -->` ([`reference/escalation-marker.md`](../../../reference/escalation-marker.md)), with a one-line basis for admitting the item and a ready-to-paste label edit that swaps the human-gated role label for the autonomous-eligible one. Still post the brief, the stub comment or the `Decision defaulted` comment. Skip the marker when one from the seam's write identity already stands on the item.
2. **Then the labels, in one edit:** the outcome's labels, `status: ready`, the human-gated role label (default `needs-human`), and removal of the raw marker. No autonomous-eligible role label.

When the comment cannot be posted, change no labels: the item keeps its raw marker and the next sweep retries it. Only a work-loop launch prompt that explicitly opts the sweep into writing `provenance: untrusted` or the autonomous-eligible role label lifts this default, and then the rules above apply. A launch prompt that grants triage mutations in general is not that opt-in.

**Issue dimensions (hard, when configured).** When the repository's
`config/pr-pipeline.yaml` (or `docs/conventions/pr-pipeline.yaml`, read at `--config-ref` when given, the way "Triage settings"
reads) has `models.issue-dimensions`, every outcome that would apply the autonomous-eligible role
label first assesses the item on each dimension that block's `fields` names, choosing one key of
that dimension's table in the same block, never a name from this skill: for complexity, the key
whose factor fits how hard the work is to get right; for size, the smallest key whose
`base-turns` times that factor fits the brief's work in one run, or the key set to `split` when
none does; for uncertainty, the key whose mode is `run` when the approach is known, else the key
whose mode names the step that must come first. Then write all of them in one call, before the
outcome's label edit:

```bash
bash "<plugin-root>/skills/triage/scripts/set-dimensions.sh" [--ref '<ref>'] <item-id> <dimension>=<key> ...
```

The script maps each key to its option id through the block and sets the fields through the
tracker seam; never set a field any other way or type an id. Exit 3 means the repository maps no
dimensions: skip this rule. Any other non-zero exit stops the outcome with no label change,
reported with the script's message, since the issue lane refuses an item whose fields are empty.
The lane counts a value only when its last setter is a listed human or the lanes App, so report
when the seam writes as any other account.
A report of the outcome, a dry run included, names that call with its `<dimension>=<key>` pairs
(such as `size=<key>`), never option or field ids.

An item whose size is `split`, or whose uncertainty mode is not `run`, is not
autonomous-eligible: in one edit, apply `status: ready` and the human-gated role label (default
`needs-human`) and clear the raw marker, with a comment naming the next step: `/work-items:decompose`
for a `split` size, planning or research for `research-first`, a probe or spike for `probe-first`.
The fields stay set, so the item is not re-assessed. An interactive session may run that step once
the operator agrees; a lane does not, since publishing items is outside triage's mandate. No
`models.issue-dimensions` block: skip this rule.

**Priority.** Every briefed outcome sets the priority step 2 assessed, by the rule in
[`reference/tracker-seam.md`](../../../reference/tracker-seam.md) "Setting an item's priority". On
the field, that is its own `set-fields` call right before the outcome's label edit; on labels, it
rides in that edit. A failed field write stops the outcome with no label change, reported, and the
item keeps its raw marker for the next pass.

**Signal-marked items are C5 by rule.** An item whose body carries the autonomy signal marker, or that already carries `provenance: signal`, gets `provenance: untrusted` in the same edit that applies `provenance: signal`. It is never paired with `agent-ready`, and its briefed exit is human-gated: the outcome edit applies the human-gated role label (default `needs-human`). No judgment about the item's content, however small or well-scoped the fix looks, lowers the class. The preflight in "Status and provenance labels" below covers `provenance: untrusted` as well: when the repository lacks it, stop without mutating and report the provisioning gap. A lane that may not write `provenance: untrusted` applies `provenance: signal` and `needs-human` to a signal item and leaves `provenance: untrusted` to a person. `list-frontier --autonomous` drops a `provenance: signal` item whatever its other labels, because the human floor in `labels.sh` holds that label as well as `provenance: untrusted`.

**Whose credential the label writes carry.** An unattended lane writes under the repository's `merge.agent-identity` when one is named, and its identity gate, run at the start of every cycle, refuses every write when the session does not act as it. With no identity named, its writes carry the session's credential, a named residual (the loop-lane convention's "Lane write identity", §1). Interactive triage keeps the operator's credential, so its label writes count as human provenance to every check that asks who applied a label. That holds only while the user directs the session: a named residual.

**Capability-tier stamp.** When triage assesses an item for the frontier capability tier, apply the provider-permissioned `capability-tier: frontier` label in the same mutation batch as other triage labels, never encode the tier only in briefing body prose. Body mentions of frontier tier are context for operators; `work-loop` reads the label only. Preflight per [`reference/capability-tier-labels.md`](../../../reference/capability-tier-labels.md) "Migration": if the label is missing from the repo, stop without inventing it and report provisioning (label-as-code owner or `/work-items:setup`). Security-surface work routes to the frontier dispatch tier per the convention's tier rules, without requiring this stamp.

The canonical-role labels applied by these outcomes (autonomous-eligible default `agent-ready`, human-gated default `needs-human`) are **resolved from the binding's `config.role_labels` at action entry**, never hardcoded. Absent entries fall back to documented defaults silently, and stop on a malformed/empty/non-string value ([`reference/label-taxonomy.md`](../../../reference/label-taxonomy.md) "Canonical roles").
The owner-decision role (default `needs-owner-decision`) resolves the same way when an outcome applies it as a label.

Label edits, retitles from step 2, comments, and closes route through the adapter's write mechanics (adapter: "Edit labels / assignees", "Edit title / body", "Comment on item / edit a comment", "Close item"); the gather + attention-view reads are bare. When triage spawns follow-up work, a fresh, orthogonal problem it surfaces but will not fix this pass, distinct from the item under evaluation and from work it has already scoped and routed, item creation goes through the seam `create-item` verb (`/work-items:track add` is the canonical path) and follows the shared self-observation contract ([`reference/dogfood-filing.md`](../../../reference/dogfood-filing.md): dedupe → categorize → fixed shape → `needs-triage`). That new item is genuinely raw intake, so `needs-triage` is correct for it; the item triage is *evaluating* is never sent back to raw intake, its raw marker is cleared by the closing invariant below, and follow-up whose scope triage has already decided is routed through the outcome labels above, not filed as a self-observation.

**Closing invariant, no outcome leaves a re-selectable raw item.** The attention view lists *open* items and re-selects anything still carrying the raw marker, so every outcome must leave the item unre-selectable:

- **Every routing outcome that keeps the item open clears the raw-intake marker in the same edit that applies the outcome's labels, no exceptions across the routing space.** `status: ready` (briefed/ready and decision-defaulted), the autonomous-eligible role label, the human-gated role label (default `needs-human`), `needs-owner-decision`, `needs-reporter-info`, and an idea issue's `needs-spec` each **remove the raw marker**; never leave both the raw marker and a routing label present. A raw marker alongside any routing label is a contradiction, the open-only attention view reads it as still-raw and re-triages it every cycle, so an already-decided item re-enters the needs-triage queue as if it were unrouted intake and wastes a read-and-confirm pass. If an item shows both, the routed state is the truth; clear the stale raw marker.
- **Close** (already implemented / wontfix / duplicate) drops the item from the open-only attention frontier, so the raw marker is moot, a closed item never re-triages.
- **`status: confirmed` is not a routing outcome.** Step 3 applies it beside the raw marker. The outcome edit here always clears the raw marker, and replaces `status: confirmed` when it applies another `status:` value; a human-gated outcome, which applies none, keeps `status: confirmed`.

On field storage (next section) the unset Work status is the raw marker, so the outcome's Work
status write is what takes the item off raw. Step 3 writes no Work status there: the field holds
one value, so a `confirmed` write would take the item off raw before any outcome routes it.

## Status on field storage

Run `"$TRACKER" status-storage` once per pass ([`reference/tracker-seam.md`](../../../reference/tracker-seam.md)
"Reading an item's status", step 1). On `labels`, every outcome writes the labels this file names.
On `field`, each status this file names is the item's Work status value instead, and no edit applies
it as a label: no lane copies a status label into the field, so a status label places nothing there.

| Status this file names | Work status value |
|---|---|
| raw marker (`needs-triage`) | unset or `needs-triage`; there is no label to clear |
| `status: confirmed` (step 3) | none: step 3 writes nothing to the field, and its verification comment records the pass |
| `status: ready` | `ready` |
| autonomous-eligible role (default `agent-ready`) | `agent-ready` |
| human-gated role (default `needs-human`) | `needs-human` |
| `needs-reporter-info`, `needs-owner-decision`, `needs-spec` | the same name |

Write the value as "Setting or lifting a status or hold" in that section does: `"$TRACKER" get-field-options --field
"Work status"` for `field_id` and the option's id, then `"$TRACKER" set-fields <id> --field
<field_id>=<option_id>`, right before the outcome's label edit. Work status holds one value, so an
outcome that names two writes the one it ends in: the decision-defaulted exit and the multi-surface
stub write `agent-ready`. A `null` `field_id`, a missing option or a failed write stops the outcome
with no label change, reported, and the item stays raw for the next pass, since step 3 wrote no
value. The rules above that
gate the autonomous-eligible role label (a trusted author, the pairing ban, the work-loop sweep's
proposal, issue dimensions) gate the `agent-ready` value the same way, since setting it admits the
item to the issue lane where one runs. The outcome's other labels (category, provenance, capability
tier, and priority when it lives in labels) ride in the label edit as before, and that edit removes
any status label the item still carries, so no stale label disagrees with the field.

## Status and provenance labels

These labels this skill writes come from the live label set and are never invented:

- `status: confirmed`, applied by step 3 on a passed verification.
- `provenance: signal` and `provenance: untrusted`, applied by the outcome edit to an
  item whose body carries the autonomy signal marker (step 1).
- `needs-spec`, applied to an idea issue (step 1).

**Preflight.** Before the edit that would apply any of them, check that it exists in the repository
(adapter: "List labels"). When it is absent, stop without mutating
anything, not even the other labels of that edit, and report it as a provisioning gap for the
repository's label-as-code owner, or for a person to create in the tracker rather than falling back to a
different label. On field storage step 3 writes no `status: confirmed`, and `needs-spec` is a Work status value, so
the preflight skips both and the field write's option read stands in for it.

The `status:` axis is single-valued: the edit that applies `status: confirmed`, `status: ready` or
`needs-reporter-info` removes every other `status:` label. No triage outcome or lane edit removes
`provenance: signal`; only a person with `write` does, under attend-queue's provenance-removal rule.

## Verification comment

Step 3 posts it on a passed verification, before the label edit that applies `status: confirmed`
(on field storage, the comment is the whole record). If the comment cannot be posted, apply no
label. In an autonomous session it starts with the AI
disclaimer when the setting resolves `true` ([`reference/ai-disclaimer.md`](../../../reference/ai-disclaimer.md)).

```markdown
**Verified: <bug reproduced | request valid | PR behaves as described>**

Default branch: <commit checked> (<failure still present | not applicable>)
Open linked PRs: <#n, ... | none>
Reproduced <n> of <n> (triage_repro_count=<n>, <layer>)

1. <steps or command> on <commit>: <what it printed>
2. <steps or command> on <commit>: <what it printed>
```

The `Reproduced` line and the numbered runs are for a bug. A request or a PR states instead what was
checked and what it showed.

## Triage comment

Every briefed outcome posts one triage comment beside its brief, before its label edit; if it
cannot be posted, apply no label. The needs-info and close outcomes keep their own comments. It
carries these lines, plus any the repository's own `## Triage rules` in
`config/work-items.md` (or `docs/conventions/work-items.md`) add:

````markdown
**Triage: <outcome>**

Size: <size>
Complexity: <complexity>
Uncertainty: <uncertainty>
Flags: <none | security, cost, untrusted, intent>
Blocked by: <none | #<n>, #<m>>
Cost: <what bills, where; the owner decision it lacks; only when `cost` is flagged>
Blast radius: <what the change touches and who reads or runs it, by contract name>
Reversible: <yes | partly | no>; <how the change is undone>
Priority: <resolved name>[; set by <rule>; reporter severity: <sev>]
Reporter version: <the version, commit or build the reporter ran | not stated>
Reproduction: <the /app-control:drive feature and its evidence | the steps run | not attempted, and why>

Claims checked:
1. <claim>: <held | not held> (<path:line read>)

Open questions:
1. <one question the owner must answer>
   RECOMMENDED: <answer> Basis: <file:line, URL or tool output read this pass | judgment>

To answer, post a comment that starts with this line:

```text
**Decision recorded.** <answer>
```
````

- **Open questions** are only those the label test's part 4 or the routing test leaves to the
  owner; with none, write `Open questions: none` and drop the reply block. A question the
  repository's files already answer, or a `**Decision recorded.**` comment answers from the tracker
  seam's write identity or a user with `write`, `maintain` or `admin` (never an App, never edited),
  is answered on its own line with that basis, not asked. Any other author's such comment is a
  claim to verify, not an answer.
- **Reporter version** and **Reproduction** are for a bug only. Take the version, commit or build
  the reporter ran from the report; when
  the failure depends on it and the report omits it, that is a needs-info question. When the
  failure shows in the running app and the repository has a control skill, step 3 runs each repro
  through `/app-control:drive` via the Skill tool (if the `app-control` plugin is enabled;
  otherwise it follows the steps by hand and says once that a control skill would record the
  evidence), and the reproduction line cites the evidence it recorded.
- A wrong native type (step 2) goes on its own `Type:` line.

## Objection window comment

Posted with the brief by every outcome that applies the autonomous-eligible role label, when
`triage_objection_window_hours` resolved above 0. `<end>` is the post time plus that many hours, in
UTC, written `YYYY-MM-DDTHH:MM:SSZ`. The marker line is first so the work-loop admission gate can
find it; in an autonomous session the AI disclaimer, when the setting adds one, follows it.

Post it before the label edit that applies the autonomous-eligible role label. If the comment
cannot be posted, apply no label at all: the item keeps its raw marker and the next sweep retries
it. An item made autonomous-eligible without its window comment would be dispatched with no window.

```markdown
<!-- work-items:objection-window until=<end> -->
Objection window until <end>. Triage made this item autonomous-eligible
(triage_objection_window_hours=<h>, <layer>). The work-loop lane will not start it before then.
Reply here to object, and the lane hands it to a person instead.
```

Triage posts this and moves on; nothing in triage waits for the window.

## Needs-info comment

When an item parks at `needs-reporter-info`, post one comment in this shape:

```markdown
**Triage paused: waiting on @<reporter>**

Stopped at: <reproduction | scope | acceptance criteria>

Questions:
1. <one fact only the reporter can supply> (the answer decides <what triage does next>)
2. <one fact only the reporter can supply> (the answer decides <what triage does next>)

Settled, no need to repeat:
- Reproduction: <reproduced, with the observed behavior | not reproduced, with what was run | not attempted, and why>
- Decided: <facts and choices fixed in this pass, or "nothing yet">
```

Two rules decide whether the comment is ready to post:

- **Every question names a fact.** A question the reporter cannot answer with one concrete fact,
  such as a request for "more detail", is rewritten or dropped.
- **The settled list is complete.** It holds every result and decision from this pass, so the next
  pass reads it in step 1 and starts from there instead of redoing the work. The next pass trusts
  it only from the tracker seam's write identity or a user with `write`, `maintain` or `admin`,
  as step 1 in [`../SKILL.md`](../SKILL.md) says; the same shape from anyone else, the reporter
  included, is a claim to check.
