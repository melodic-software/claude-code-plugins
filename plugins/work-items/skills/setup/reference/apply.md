# work-items setup: the apply flow

## The `apply` flow, step by step

Attended and unattended runs take the same numbered steps; only the answers differ.

The row shape, the root `{"items": []}` structure, and the cadence-duration table are defined once in
[`<plugin-root>/skills/track/actions/add.md`](../../../skills/track/actions/add.md)
(step "If `--recurring`" and the Cadence Duration Table). Read that file for the authoritative field
list before writing. Proceed non-interactively where the invocation and the repo make the values
unambiguous; ask only where an item genuinely needs the user.

1. **Bind the tracker provider first.** Run the "Provider binding" procedure in SKILL.md. Seed, copy or
   update the `tracker` mapping of `<home>/work-items.yaml` before any pass below resolves it. Every
   step that follows reads the bound provider and its `config.role_labels` from that mapping; the
   seam hard-errors (exit 3) without a binding.
2. **Offer the canonical role→label remap.** Run the "Canonical role labels (optional remap)" procedure
   below, which writes `config.role_labels` into the binding just seeded. It is anchored here, after
   the bind, before any schedule work, so it runs identically on the skipped first-time path (where no
   interview happens) and on the seeding path, and every later step resolves the post-remap labels.
   Then run the "Won't-do classification" procedure below for the bound provider.
3. **Migrate the provenance label.** Run the "Provenance label (migration)" procedure below.
   It discovers a missing `provenance: untrusted` and provisions it when authorized. When it is still
   missing after this pass, stop. Triage cannot mark an untrusted item without it.
4. **Migrate the capability-tier label axis.** Run the procedure in
   [reference/capability-tier-axis-migration.md](capability-tier-axis-migration.md), which
   provisions the canonical `capability-tier: frontier` member defined in
   [`<plugin-root>/reference/capability-tier-labels.md`](../../../reference/capability-tier-labels.md).
   When the canonical member is still missing after this pass, stop: triage cannot stamp the
   frontier-tier label, so the frontier-tier quota guard never applies and the work-loop reader fails closed to the general tier.
5. **Backfill legacy frontier-tier body stamps.** Run the procedure in
   [reference/capability-tier-backfill.md](capability-tier-backfill.md). This pass is
   load-bearing on upgrade: items already triaged with only a body prose frontier-tier stamp
   will not be re-triaged, so setup applies the label here once the axis exists.
6. **Read the current schedule file first.** If `.github/recurring-schedule.json` exists, load it and
   present a short summary (item count, each item's `id` / `cadence` / `next_due`, and which are already
   overdue against today). The interview proposes changes against that baseline; nothing is dropped
   without the user confirming. If the file is absent or carries an empty `items` array, say so and
   settle the opt-in decision (SKILL.md `apply`) before steps 7–8.
7. **Infer candidate items before asking. Steps 7 and 8 run on the seeding path only** (the schedule
   already carries ≥1 item, or seeding was opted into). On the default skipped path, run neither and go
   straight to step 9. Recurring items can't be fully derived, but don't skip the rung. Propose
   candidates from what the repo actually contains, each with a recommended cadence:
   - Dependency manifests → a "Review dependency manifest / check for updates" item (recommend
     `quarterly`).
   - Lint / formatter config → a "Review linter config against current defaults" item (recommend
     `quarterly`).
   - CI workflow definitions (`.github/workflows/`) → a "Review CI workflow pins / action versions"
     item (recommend `quarterly`).
   - Security-sensitive surfaces (auth, secrets handling, `SECURITY.md`) → a "Security review" item
     (recommend `semi-annual` or `quarterly`).
   Present these as a starting menu; the user keeps, edits, or drops each. Do not invent items the repo
   gives no signal for.
8. **Interview, one decision at a time, recommendation first.** When `--accept-recommended` is set
   alongside `--seed-schedule`, skip the interview: accept every inferred candidate from step 7 with
   its recommended field values and proceed to step 9. Otherwise, for each candidate (and any custom item
   the user names last), settle its fields against the shape in
   [`<plugin-root>/skills/track/actions/add.md`](../../../skills/track/actions/add.md): `id` (kebab-case),
   `title`, `cadence` (one of the cadence table's values), `area[]`, `category`, `triggers[]` (external
   events warranting an early recheck. E.g. "new major framework release"), `notes`, and
   `close_previous`. Present one item at a time with your recommended values marked; the user accepts
   or edits before you move on. Date handling depends on whether the item is new or already present,
   setup seeds the schedule but never performs the maintenance, so it must not advance the cadence
   clock on an existing item (that is `recheck`'s job, gated on the check actually being done):
   - **New item:** seed `last_checked` to today and `next_due` to today + the cadence's day count
     (Cadence Duration Table in [`<plugin-root>/skills/track/actions/add.md`](../../../skills/track/actions/add.md)).
   - **Existing item:** preserve its current `last_checked` and `next_due` as-is. Only recompute
     `next_due` when the user explicitly reschedules or changes the cadence, and even then never set
     `last_checked` to today (setup did no maintenance). Blindly resetting the dates would drop an
     already-overdue item out of the `due` / `work` recurring tiers, which both select on
     `next_due <= today`.
9. **Confirm the recurring-maintenance role label is present in the provider. Load-bearing whenever
   the schedule will carry rows.** (Step 2 settled which label string each role resolves to; this step
   verifies that string actually exists.) Key this on the schedule's **final row count**, not on what
   this run wrote: with ≥1 row (written now or already on disk) a missing label is reported as a hard
   finding, exactly as spelled out below. With zero
   rows, the skipped first-time bind's empty skeleton, no recurring item can ever be created
   from that schedule, so a missing label is **informational, not a gate**: report it, note it must
   exist before the schedule is ever seeded, and continue without blocking the bind.
   Resolve the role from the binding's `config.role_labels["recurring-maintenance"]`,
   defaulting to `recurring` only when the file or entry is absent (a malformed, empty, or non-string
   configured value is an error, not a fallback). `due` / `work` enumerate open maintenance items with
   that resolved label, and the create path filters out labels the repo lacks, so if you write a
   schedule while the resolved label is absent, the first recurring item created (by the recurring
   automation or the `work` due-recurring tier) lands without that label, is invisible to the next
   `due` / `work` pass, and gets duplicated or reported as orphaned. Verify presence via the adapter's
   label listing (for the GitHub adapter, `gh label list`). **When the repository declares a
   label-as-code owner (`label_as_code_repo`, as
   [`<plugin-root>/reference/label-taxonomy.md`](../../../reference/label-taxonomy.md) defines it), that system is the sole writer, never `gh label create` labels ad
   hoc.** When the resolved label is missing and the schedule carries rows, tell the user plainly that
   the schedule cannot be reconciled until the label is added through the repository's declared
   provisioning process; do not silently treat it as optional. This step files no items; for a row now
   in the schedule, its recurring item is created, item only, no extra schedule row, by the consuming repo's
   recurring automation or the `work` due-recurring tier when `next_due` arrives. Do **not** point users
   at `add --recurring` to create it: that per-item path appends another schedule row, duplicating an
   already-seeded item.
10. **Write the schedule.** On the skipped path there is nothing to merge: write the `{"items": []}`
   skeleton when the file is absent, leave an already-empty file untouched, and go to step 12. Step 11
   has no renamed or dropped row to reconcile. Otherwise read the current file (if any) and merge the
   accepted items into the `items`
   array, keying each edited item on the **original `id` it had when read in step 6**, not its final
   `id`, so an id rename replaces the original row instead of leaving it behind. Concretely: replace
   the row whose id matches the item's origin id; append only genuinely new items (no origin row); and
   when the user renamed an id, drop the old-id row so `due` / `work` never see two rows for the same
   maintenance (which would create duplicate items). Preserve any existing rows the user did not
   touch. Before writing, **verify both reconciliation keys are unique across the whole `items` array,
   every final `id` and every final `title`.** On any collision, stop and prompt the user to merge the
   two rows, replace one, or pick a unique value; never write a schedule with a duplicate `id` or
   `title`. Then write it back with the `{"items": [ ... ]}` root. Confirm the file is tracked, not
   ignored.
11. **Reconcile an existing row's open item when its `id` is renamed or the row is dropped.** Both
   operations strand the row's live recurring item (if still open), whose body's
   `<!-- recurring-schedule id=<old id> -->` line
   ([`<plugin-root>/reference/issue-conventions.md`](../../../reference/issue-conventions.md) "Recurring marker")
   names an `id` the written schedule no longer carries, so `due` / `work`, which derive recurring
   candidates only from the schedule, and whose frontier tiers exclude items carrying the resolved
   recurring-maintenance label, will never surface it again, leaving it stale outside the normal flow
   (an id rename additionally risks a duplicate under the new id). A title-only edit strands nothing,
   since the title is not the match key. For each id-renamed or dropped existing row, look up its open
   item (adapter: "List items", `--label <resolved recurring-maintenance label>`, with bodies) and keep
   only the one whose marker names the old `id` exactly. When exactly one exists. **Renamed id:**
   rewrite that marker line to the new `id` (a provider body-edit op, read-modify-write of the whole
   body; GitHub adapter: `gh issue edit <N> -R <owner>/<repo> --body-file ...`, the repository the item id names), or close it (adapter: "Close item") if
   the user is instead retiring the item; **Dropped row:** close that item (adapter: "Close item") with
   a comment noting the recurring item was retired from the schedule. Otherwise the
   `recurring`-labeled issue lingers unreachable. An id rename or drop with no matching open item
   needs no reconciliation.

12. **Verify after remediation.** Re-run the `check` probes on the written binding and schedule. Binding
   validity, including that any `config.role_labels` step 2 wrote survived the step-10 write intact and
   is well-formed; JSON validity; unique `id`/`title`; tracked-not-ignored, and report the actual
   results, never success on the write alone. This re-run is scoped to those probes: step 9 already
   owns whether the resolved recurring-maintenance label exists in the provider, so do not repeat that
   lookup here; steps 3–4 already own provenance-label and capability-tier axis provisioning.

## Provenance label (migration)

`apply` runs this pass at **step 3** of its numbered flow, after the role-label pass and before any
schedule work. Triage marks an untrusted item with `provenance: untrusted`, the canonical member in
[`<plugin-root>/reference/label-taxonomy.md`](../../../reference/label-taxonomy.md).

1. **Skip when no binding exists**, nothing is bound yet.
2. **Skip when the bound provider has no label listing** (`local-markdown`, read-only `jira`), report
   INFO and continue; triage verifies at item-edit time.
3. **Discover** via the adapter's label listing (GitHub: `gh label list -R <owner>/<repo> --limit 200`, the repository `check` probe 2 named, filter
   `provenance:`). Look for `provenance: untrusted`.
4. **Present**. Report "provenance label provisioned" and continue.
5. **Missing, label-as-code owner declared** (`label_as_code_repo`, as
   [`<plugin-root>/reference/label-taxonomy.md`](../../../reference/label-taxonomy.md) defines it), stop. Name the
   label and route remediation to that repository; never `gh label create` ad hoc.
6. **Missing, no label-as-code owner, interactive user present**, offer to create it via the
   adapter's label-creation mechanics (GitHub: `gh label create "<name>" -R <owner>/<repo> --description
   "<description>" --color "<color>"` using the reference table). RECOMMENDED: create it, this pass
   is the upgrade migration for repos that predated the label. Re-list after creation and confirm
   it exists before continuing.
7. **Missing, no label-as-code owner, no interactive user**, stop per `apply`'s "Autonomous
   invocation" rule: "provenance label needs provisioning; run `/work-items:setup apply` with a user
   present".

## Canonical role labels (optional remap)

`apply` runs this pass at **step 2** of its numbered flow, immediately after the bind and before any
schedule work. See that list in "The `apply` flow, step by step" above. The work-items actions speak five
canonical roles, `autonomous-eligible`, `human-gated`, `recurring-maintenance`, `owner-decision` and
`session-owned`, and resolve each repo-actual label string from the tracker binding: the `tracker` mapping of
`<home>/work-items.yaml`, key `config.role_labels`. Absent entries fall back to the defaults `agent-ready` / `needs-human` /
`recurring` / `needs-owner-decision` / `session-owned`, so a repo that never remaps needs no binding change at all. Role semantics and the
binding shape live in the plugin's
[`<plugin-root>/reference/label-taxonomy.md`](../../../reference/label-taxonomy.md)
"Canonical roles".

1. **Skip silently when no binding exists**, the tracker seam isn't bound in this repo, so there
   is nothing to remap.
2. **Read the current binding first** and present each role with its currently-resolved label
   (the default when unset). RECOMMENDED: keep the current labels. Remap only when the repo already
   uses a different vocabulary for these markers. With no interactive user, take that recommendation
   silently per `apply`'s "Autonomous invocation" rule: the pass completes as a no-op, leaving
   `config.role_labels` absent so every role resolves to its documented fallback.
3. **On a remap**, per role. This pass never adds, changes or removes a label on an item or a pull request:
   - Verify the target label exists via the adapter's label listing; route creation through the
     repo's label-as-code owner under the same policy the schedule step applies, never create ad hoc.
   - **List what carries the role's current label:** open items with `work-item-tracker.sh list-items
     --state open --label '<current label>'` and, when the repository is on GitHub, open pull requests
     (github adapter: "List pull requests", with `LIMIT=1000`). When anything carries it, or a listing
     fails or is cut short (`truncated: true`, or as many pull requests as the limit), keep the role's
     current mapping and report what is in the way. Readers match the label string, so each of those
     would lose the role once the new binding is read. Do not suggest relabeling them first: until the
     binding change is on the default branch, readers still go by the current label.
   - **For `autonomous-eligible`, also list the open items that carry the target label.** The new binding
     makes each of them eligible for autonomous pickup. Show the list to the user as data, and bind only
     when the user confirms that every item on it is approved for that. A failed or cut-short listing
     means no bind.
   - For `human-gated` and `owner-decision`, set `tracker.config.hold_labels` to the list in effect (the
     default is in `label-taxonomy.md` "Hold lists and the wayfind prefix") plus the role's current,
     target and default labels. A label applied later by an old name then still holds the item. A list
     already in the binding replaces the default, so the remap alone never reaches it.
   - A consumer-local adapter must resolve the same keys as the shipped seam, or the frontier filter and
     the skill will disagree about what autonomous agents may pick up.
4. **Write the binding**: re-read `<home>/work-items.yaml` from disk immediately before writing
   and merge only the `tracker.config.role_labels` key (and the `hold_labels` list step 3 set), the binding carries seam-required keys
   (`provider`, `config.lease_ttl_hours`, …) that must survive untouched. Omit `role_labels` entries that keep
   their default, and drop the entry of a role that goes back to it, rather than snapshotting defaults into the file.
5. **Repeat step 3's listings right before the binding change merges** into the default branch. When one
   now blocks the remap, or names an item the user has not approved, restore the role's previous mapping
   before the merge. When this session will not make that merge, give the user the listing commands and say
   the change must not merge until they come back clean.

Re-running `apply` once every role resolves as intended changes nothing **in this pass** and reports
"already configured" for the role labels. That says nothing about the rest of `apply`: a schedule still
carrying zero rows re-offers seeding on every run, by design.

## Won't-do classification

`apply` runs this right after the role-label pass, at **step 2**. A blocker closed as won't-do
keeps its dependent blocked and lands it in triage's "blocked by won't-do" bucket. How a tracker
marks won't-do differs per consumer, so the plugin ships no list: this pass reads the tracker's
own vocabulary and the user classifies it. Field semantics are CONTRACT.md "JSON output
contract" and "jira adapter". Skip it when no binding exists or the provider is
neither `github` nor `jira`. In both branches nothing is written without the user's choice;
with no interactive user, leave the key out (detection stays at its key-absent behavior) and
report INFO naming `/work-items:setup apply` with a user present.

- **`github`: optional won't-do labels.** List the repo's labels (`gh label list -R <owner>/<repo> --limit 200
  --json name,description`, the repository `check` probe 2 named) and show them with the currently configured
  `config.github.wont_do_labels`. Explain that a close as "not planned" or "duplicate" already
  counts, and a listed label additionally counts on any close, for repos that mark won't-do with
  a label such as `wontfix`. A suggestion from the names is fine; RECOMMENDED is to keep the
  current value (none, when unset). On the user's pick, re-read the binding and merge only
  `config.github.wont_do_labels`; an empty pick removes the key.
- **`jira`: classify resolutions.** Modeled on the role-label pass above:
  1. **Read the current binding** and present `config.jira.resolutions` when set.
  2. **Discover** the instance's resolutions through Jira's resolution search (the call, its auth
     and the pointer to the operation, whose page states the paging and fields, are
     [`reference/providers.md`](providers.md) "`jira`"). Show each resolution's name and
     description, and mark the default one.
  3. **Have the user sort each into `completed` or `wont_do`.** You may pre-select a suggestion
     from the name (`Done` → completed; `Won't Do`, `Duplicate` → wont_do),
     marked as a suggestion; the user confirms or changes every row. A resolution left unsorted
     is unclassified: a done blocker carrying it keeps blocking and warns.
  4. **Write the binding**: re-read `<home>/work-items.yaml` immediately before writing and merge
     only `tracker.config.jira.resolutions` as `{"completed": [ids], "wont_do": [ids]}`, ids as strings.
     It is team binding only; never write it to the personal override.

On a re-run, a Jira binding that already classifies every listed resolution reports "already
configured"; otherwise offer only the resolutions it does not classify.
