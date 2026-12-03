# Lane scans and gate rules: architecture scans

`maintenance-scan-architecture` is on. It runs `/improvement:find` once and files under each entry
of its `scans` list, each a source `label`, a `max-open` cap and a one-line `select` rule naming the
candidates the entry takes: `source: architecture-improve` takes find's verified `Strong`
architecture candidates, and `source: improvement-find` takes every other candidate find's
unattended filing would file, from any scan dimension; each caps at 5, find's
`find_open_item_cap` default. Adding or removing an entry is a config edit. Its gate job passes
`lane`, `done-job: Scan` and the dispatch's `force` to check-kill-switch, which makes the
`lane-off` and `not-due` stops; the block sets no lane-level `max-open`. Its own step
(`.github/scripts/maintenance-scan-architecture/gate.mjs`) reads the entries through
`configFromBase`, fails without one, and stops a run as `reads-unconfined` unless it sets
`READS_CONFINED=true` (it does only while every model leg sets run-claude-cli's
`block-outside-reads`, a test enforces that) or `no-merges` when nothing merged to main since the
last scan, before any API read of its own. It then counts each entry's open issues on the job's
read-only `GITHUB_TOKEN` (an entry with `max-open: 0` is not read, and one whose count fails gets
no room) and stops `at-cap` only when no entry has room; `first-scan` means no earlier scan exists.
A dispatch's `force` input skips only `lane-off` and `not-due`; a schedule run never reads it. The
gate's `scans` output carries each entry's label, cap, room and rule to the model legs, whose
prompt offers only the entries with room, and to `File Findings`. The key's credit read and the
three model legs live in `maintenance-scan-architecture-find.yml`, a `workflow_call` reusable the
lane's `find` job calls once with the three credential secrets by name; each leg is a call to
`maintenance-scan-architecture-find-leg.yml` that passes only its own secret. The model legs run
sandboxed (`sandbox: "true"`), with the Bash commands and deny rules in
`.github/scripts/maintenance-scan-architecture/model-tools.json`, and hold no write token: they
return the candidates find may file, each tagged with its entry's label, sealed for the `Scan`
job, which drops any naming a security defect or shaped like an issue another script trusts (an
`Upstream drift:` title, or an HTML comment marker in the body), whatever its label. `File
Findings` runs only while the lane is on, so a forced run with the lane off files nothing. It files
on a lanes App token the broker grants the lane's one slot, `file-architecture-findings`
(`mutate-tracker`: `issues: write`), and revokes it whatever happens; its `GITHUB_TOKEN` holds only
`contents: read` and `id-token: write`, and no model leg holds a lane token. Per entry it counts
the open issues again, skips a title an issue with the label already holds, and files up to the
room left; an item under a label no entry names is skipped. A missing label files nothing under
that entry, never creates the label, and fails the job after the other entries file. Each issue
carries exactly one entry's label. As the lanes App's own filings, they start intake and admission
takes them like any own-agent filing, up to `own-agents.source-cap` open at once;
`own-agents.hold-sources` in `admission-rules.json` lists no source.

`pr-unblock`'s dispatches come from `pr-unblock-dispatch.yml`, a scripted workflow with no model
that runs on a push to `main`, half-hourly (five minutes after the lost-run reconciler's :04 and
:34 ticks; the reconciler's one pass per token window runs on the first of its quarter-hour ticks
after the reset), and on a trusted human's `workflow_dispatch`:
