# triage: human-gated sweep

Re-checks items already held by the human-gated role label (resolved from `config.role_labels`, as
triage workflow step 5, Apply outcome, resolves it) or a human-gated status against the label
test. When the role is remapped, "the label" here is both the mapped name and `needs-human`. A
human-gated status is a Work status of either name while `config.hold_states` is unset, and only
the one it lists when it is set. It runs no state machine and changes nothing but that label and
that status.

1. **List** open issues carrying the label (adapter: "List items", label filter, once per name) and,
   on field storage, open issues whose status is a human-gated status (tracker seam "Reading an
   item's status"),
   after the lane-infrastructure exclusion. Skip pull requests and every item whose label a rule set, a
   queue reads, or a person put back:
   - `provenance: untrusted` or
     `provenance: signal`;
   - an escalation marker from a
     [trusted escalation author](../../../reference/escalation-marker.md#trusted-escalation-authors);
   - issue dimensions that human-gated it (a split size or an uncertainty mode other than `run`);
   - an earlier sweep comment: the label came back after it, which is an objection.
2. **Select** an item only when it fails the label test and carries a recommendation:
   - a line starting `RECOMMENDED` in a comment from the tracker seam's write identity or a user
     with `write`, `maintain` or `admin` (the rule in triage workflow step 1, Gather context), or
     in the body while its author holds that access;
   - or a comment from such a user, never an App, whose first line is exactly
     `**Decision recorded.**` and which was never edited.

   A cost decision (`**Decision recorded.** Cost:`) clears a cost hold only as a listed human's own unedited comment ([the cost hold](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/pr-pipeline.md#the-local-babysit-lane)).
   A consequential item (cross-repo, shared infrastructure, or security) also needs a verified basis
   for the recommendation, the decision-defaulted exit's bar. If any part may apply, it keeps the label.
3. **Count first.** Before any change, state `<n> of <m> human-gated items fail the label test and
   carry a recommendation`, then one line per selected item: number, title, where the
   recommendation is. When `<n>` is 0, stop there.
4. **Attended** (the interactive branch of the direction gate): ask once whether to clear the label
   from those `<n>` items. On yes, for each item in turn, claim it ("Claim before the first write"),
   post the comment below, remove the label, then hand the claim back; a failed post leaves that
   item's label in place. When status lives in the field and the item's status is a hold state,
   set Work status `confirmed` before removing the label ("Setting or lifting a status or hold" in the tracker seam's
   "Reading an item's status"); a failed write leaves its labels and field as they were and is
   reported. Items the operator excludes keep it. The edit applies no other label, so the item ends with no role label, and the objection window of
   triage workflow step 5, which only an autonomous-eligible label edit triggers, does not apply.
   Once no hold remains, the field included, `list-frontier --autonomous` lists it again, and an
   attended `/work-items:work` run can pick it from there. The issue lane and the work loop do not admit it: they admit only on the
   autonomous-eligible role label, or on field storage the Work status `agent-ready`. A person who
   wants a lane to take it applies that label or value directly: with neither and no trusted marker,
   `/work-items:attend-queue` does not list it. Any pull request that closes it is still held for a
   maintainer by its `Decision defaulted` line.
5. **Unattended** (an autonomous lane, CI, or any run with no operator turn): report the count and
   the list, and change nothing, whatever the lane directive authorizes.

```markdown
**Human-gated label cleared**

Decision defaulted: <the recommendation>, veto before merge
Basis: <verified, file:line or URL | judgment>
Label test failed: no irreversible act, consent, secret, or undecided design choice is needed.
Recommendation: <link to the RECOMMENDED line or the Decision recorded. comment>
Next: an attended `/work-items:work` run can pick this item up; no autonomous lane takes it until a person applies <the autonomous-eligible role label>.
Re-apply the label to object; the sweep then leaves this item alone.
```

Items that keep the label are `/work-items:attend-queue` rows: `[human-gated]`, or `[escalated]`
for those with a trusted marker.
