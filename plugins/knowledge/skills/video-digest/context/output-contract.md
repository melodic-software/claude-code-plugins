# Output contract and artifact landing

Where slice artifacts land (the work root and its `library_dir` setting) and what a finished slice
must contain (the authoritative artifact enumeration). Read before writing slice artifacts, before
staging a slice, and when grading a finished watch.

- [Work root resolution](#work-root-resolution)
- [Agent-written artifacts share the same root](#agent-written-artifacts-share-the-same-root)
- [Retention posture](#retention-posture)
- [Output contract](#output-contract)

## Work root resolution

Every extraction command in this skill runs through `run.mjs`, and each writes its
`.work/<watch-epic>/…` artifacts under a work root resolved by `resolveWorkRoot()`. That root
follows the knowledge plugin's one rule (`<skill-dir>/../../reference/work-root.md`), which honors
the personal `library_dir` setting. This file arrives through Read unsubstituted, so take the value
from the `library_dir` row of SKILL.md's "Configured options" table, written `<library_dir>` below:

- **Non-default**: when `<library_dir>` is a non-empty value other than the default `.` (and not
  an unexpanded `user_config` token), resolve the work root **once**, before the first write, from
  the session's working directory, passing the value verbatim in **single quotes** (literal in
  bash and PowerShell; the script expands `~` and `${NAME}` / `%NAME%` itself and exits non-zero
  on an unset variable, where a shell would substitute an empty string):

  ```bash
  node "<skill-dir>/../../scripts/work-root.mjs" --library-dir '<library_dir>'
  ```

  Then pass the printed absolute path as a **leading** `--work-root` flag on **every** `run.mjs`
  invocation in this skill:

  ```bash
  node "<skill-dir>/extraction/run.mjs" --data-dir "<plugin-data>" --work-root "<work-root>" <script.js> [args…]
  ```

  `run.mjs` forwards it to the extraction child as an environment variable (a double-quoted CLI
  arg is cross-platform; an inline `VAR=… node` prefix is bash-only and fails under PowerShell).
  This applies to **all** run-script sites: `run-transcript.js`, `preflight-metadata.js`,
  `queue-claim.js`, `run-watch.js`, `watch-state.js`, `vision-gated-promote.js`,
  `init-watch-checklist.js`, `analyze-harvested-repos.js`, `check-research-complete.js`,
  `check-watch-outcomes.js`, and `run-resume.js`, not only the first.

- **Default / unset**: when `<library_dir>` is `.`, empty, or still an unexpanded token, invoke
  `run.mjs` **without** `--work-root`. `resolveWorkRoot()` falls back to the git top-level of the
  working directory, or `<CLAUDE_PLUGIN_DATA>/work` outside git when `CLAUDE_PLUGIN_DATA` is set
  (refusing cleanly when neither holds, never writing into the current working directory).

The `setup-deps.mjs` install step takes no `--work-root`. It installs node dependencies into the
plugin data directory its `--data-dir "<plugin-data>"` flag names, not the work root.

`run.mjs` translates `--work-root` into `VIDEO_DIGEST_WORK_ROOT`, the variable
`resolveWorkRoot()` reads before the fallbacks above. Every extraction variable lives in that
`VIDEO_DIGEST_` namespace; each one's `YOUTUBE_` alias is accepted with one warning per process,
and the `VIDEO_DIGEST_` name wins when both are set.

**Scope of the setting.** `library_dir` relocates the work *root*; it does not reshape the
`<watch-epic>/<video-slug>/` sub-path itself. A consumer whose own convention lands source
material at a differently-shaped path (for example `sources/<type>/<slug>/`) does not get that
shape from this skill: land under `library_dir` as-written, then re-lay-out a finished slice
into the knowledge-corpus layout with the bundled script, which copies it, rewrites the paths its
markdown names, and refuses to write anything while a slice-internal path does not resolve:

```bash
node "<skill-dir>/extraction/run.mjs" --data-dir "<plugin-data>" watch/relayout-slice.js <slice-dir> <target-dir> [--no-media] [--replace]
```

Run it before `close` to keep the media: `close` removes the temp session, so on a closed slice
the media is gone and only `--no-media` works. Any other layout is yours
to fork in your own automation; this skill's contract is root relocation plus that one layout.

The target layout:

- `transcript/`: transcript text and the served caption tracks.
- `metadata/`: trimmed info JSON, harvested links and repo analysis, deck inventory, companion
  sources, `decks/` and `attachments/`.
- `frames/`: the frame logs, with every extracted frame plus `frame-times.json` in `all/` and the
  promoted key frames in `key/`.
- `media/<id>.<ext>`: the video.
- `analysis/`: `RESEARCH.md`, `research/`, `recommendations/` and `companion-digest/`.
- `README.md`: provenance, written when the target has none.

`--no-media` leaves out the media, `frames/all/`, the caption tracks and the info JSON. `--replace`
replaces an existing target and keeps its README. A `<target-dir>.relayout-backup` left by an
interrupted replace holds the old target and blocks every run: restore it to the target path or
remove it first.

Exit codes: 0, written and every slice-internal path resolves; 1, refused, failed or unresolved
paths (listed on stderr, target left untouched); 2, usage.

### Known limits of the re-layout

Check these by hand after a re-layout; neither the rewrite nor the link check sees them:

- Raw HTML `<a href>` and `<img src>`, and paths in plain prose.
- A link destination written with backslash escapes or character references (the link check
  flags it when it does not resolve, but it is not rewritten).
- Code spans holding spaces (read as commands, not paths).
- Paths written from the work root (`.work/<watch-epic>/<slug>/…`): they are left as written,
  not rewritten to the corpus layout. `SLICE/…` paths are rewritten.

## Agent-written artifacts share the same root

**Keep the entire slice under one root.** Every `.work/<watch-epic>/…` path in this skill and its `context/`
files is relative to this same resolved work root, not always the repo root. That includes the
paths you materialize by hand: the `mkdir -p .work/<watch-epic>/claims` and `QUEUE.md`
copy/append steps, the `claims/*.json` stubs, and every agent-authored slice artifact in the
Output contract below.

Resolve `<work-root>` once with `work-root.mjs` as above (with no `--library-dir` for the default:
it then prints the session root) and write them all under `<work-root>/.work/<watch-epic>/…`, so
the queue table, its concurrency claims, and the script output share one root; a split root would let
`queue list` / `watch` read claims from a different directory than the table being edited.

**Work root and slug rules.** This skill's `.work/` root resolves through the knowledge plugin's own
`library_dir` setting; slug conformance is form-only (kebab-case `[a-z0-9-]`, ≤ 40 chars,
Windows-reserved base names take an `-x` suffix); and nested `<epic>/<slug>/` sub-slices are
sanctioned. Unlike the never-committed memory slice, this skill writes no root `*`
`.gitignore` of its own: its slice artifacts are the durable substrate, staged and committed per
the table below, **provided the resolved work root is not itself gitignored**. That precondition
is not automatic. Because the default work root and the lifecycle skills' default memory root both
resolve to repo-root `.work/`, a consumer whose lifecycle skills self-ignore
that shared root (a `.gitignore` containing `*`), leaving these slices local until the work root is
moved off it (e.g. a non-default `library_dir`); the skill does not force-add.

## Retention posture

Video download, bulk frames, working contact sheets, and shallow git clones use the OS temp
directory. Durable artifacts live under `.work/<watch-epic>/<video-slug>/`.

One contact-sheet exception: `snapshot-bootstrap.js` copies the sheets into the slice at
`key-frames/contact-sheets/*.jpg` as a **local disaster-recovery snapshot**, durable on disk (it
survives `tempSession` cleanup, so recovering the sheets does not require re-running acquisition)
but gitignored, so it is never committed. `snapshot-bootstrap.js` writes a per-directory
`.gitignore` (`*.jpg`) into that directory, so staging a committable slice never sweeps them in.

That never-committed handling is a fixed, non-configurable part of this contract: a consumer that
wants the source video, bulk frames, or contact sheets retained as a **committed**, re-runnable
substrate (rather than regenerable temp state or a gitignored local snapshot) does not get that
from this skill.

## Output contract

Per video-digest slice. This is the **single authoritative enumeration** of every produced
artifact, the contract a fresh watch is graded against. `quality-gates.md` phase/criterion tables
point at this table for the lane + staged verdict; do not re-enumerate staging there.

**KIND** is `SOURCE` (acquired / harvested input), `METADATA` (script-emitted machine state),
or `DELIVERABLE` (agent-authored synthesis). **Producer** is `script` (a deterministic `extraction/`
writer materializes it, often from agent-authored JSON facts) or `agent` (authored inline by the
watching/research/synthesis agent).

Vision and key-frame rows apply to results that carry video. A 0-video source result (see
`../reference/sources/x.md`) produces a text-only digest: the `key-frames/` lane is absent and the
slice is graded on the source, research, and recommendations lanes alone.

| Artifact | Lane | Staged | KIND | Producer |
| --- | --- | --- | --- | --- |
| `README.md` | root | yes | DELIVERABLE | agent (`templates/readme-journey.md`) |
| `RESEARCH.md` | root | yes | DELIVERABLE | agent (external research synthesis; required before research phase done) |
| `source/transcript.txt` | source | yes | SOURCE | script (`write-transcript.js`) |
| `source/harvested-links.json` | source | yes | SOURCE | script (`run-harvest.js`; on-screen links merged by agent during vision) |
| `source/harvested-repo-analysis.json` | source | yes (optional) | METADATA | script (`analyze-harvested-repos.js`; temp clone) |
| `source/deck-inventory.md` | source | yes (optional) | SOURCE | agent (deck fetch log; decks under `source/decks/`) |
| `source/companion-sources.md` | source | yes (optional) | SOURCE | agent (queue-time brief; `templates/companion-source-brief.md`) |
| `source/companion-digest/README.md` | source | yes (optional) | DELIVERABLE | agent (hub linking section digests) |
| `source/companion-digest/<section-slug>.md` | source | yes (optional) | DELIVERABLE | agent (one digest per section; Phase 0b) |
| `research/claim-inventory.md` | research | yes | DELIVERABLE | agent (claim landscape; sessions + boundaries) |
| `research/research-agenda.md` | research | yes | DELIVERABLE | agent (claim clusters + status) |
| `research/findings/<topic>.md` | research | yes (optional) | DELIVERABLE | agent (per-cluster shards, topic-named) |
| `research/sources.md` | research | yes (optional) | DELIVERABLE | agent (`templates/sources.md`; decks/repos cited) |
| `key-frames/selection.json` | key-frames | yes | METADATA | script (`write-watching-manifest.js`; temp paths + timestamps) |
| `key-frames/coverage-plan.json` | key-frames | yes | METADATA | script (`write-watching-manifest.js`; dynamic sampling plan) |
| `key-frames/sheet-frame-index.json` | key-frames | yes | METADATA | script (`export-sheet-frame-index.js`) |
| `key-frames/vision-plan.md` | key-frames | yes | DELIVERABLE | agent (content class + segments + triage scope) |
| `key-frames/triage/batches/sheet_NNN.json` | key-frames | yes | DELIVERABLE | agent (per-sheet vision verdicts) |
| `key-frames/triage/manifest.json` | key-frames | yes | METADATA | script (`merge-triage-json.js` over batches) |
| `key-frames/frame-triage-log.md` | key-frames | yes | METADATA | script (`render-triage-log.js` from manifest) |
| `key-frames/visual-frames.md` | key-frames | yes | METADATA | script (`rebuild-visual-frames.js`; pass-2 detail log) |
| `key-frames/visual-gaps.md` | key-frames | yes (optional) | METADATA | script (`expand-visual-gaps.js`; one row per densification window with no promoted frame's exact time inside it, region `~Nm (<start>-<end>s)`, e.g. `~5m (300.0-312.4s)`) |
| `key-frames/promotion-decisions.json` | key-frames | yes | DELIVERABLE | agent (vision verdict per candidate PNG) |
| `key-frames/promotion-map.json` | key-frames | yes | METADATA | script (`vision-gated-promote.js`; name map + traceability) |
| `key-frames/key-frames-manifest.md` | key-frames | yes | METADATA | script (`render-key-frames-manifest.js`) |
| `key-frames/key-frame-quality-audit.json` | key-frames | yes (older slices only) | DELIVERABLE | none (a new watch writes no audit) |
| `key-frames/key-frame-quality-audit.md` | key-frames | yes (older slices only) | METADATA | script (`render-quality-audit.js` from JSON) |
| `key-frames/frames/**` | key-frames | yes | DELIVERABLE | script (`vision-gated-promote.js`; curated frames only) |
| `key-frames/contact-sheets/snapshot-meta.json` | key-frames | yes | METADATA | script (`snapshot-bootstrap.js`; `{tmp}`-tokenized `sourceDir`) |
| `key-frames/contact-sheets/*.jpg` | key-frames | **never in git** | METADATA | script (`snapshot-bootstrap.js`; local DR snapshot, gitignored) |
| `recommendations/README.md` | recommendations | yes | DELIVERABLE | agent (hub: links menu, takeaways, questions, interview) |
| `recommendations/menu.md` | recommendations | yes | DELIVERABLE | agent (prioritized repo-applicability menu) |
| `recommendations/takeaways.md` | recommendations | yes | DELIVERABLE | agent (safe quick actions) |
| `recommendations/questions.md` | recommendations | yes | DELIVERABLE | agent (open questions) |
| `recommendations/interview.md` | recommendations | yes | DELIVERABLE | agent (end-of-watch `/planning:interview` prompt) |
| `verification/<ISO-basic>Z-watch-outcomes.md` | verification | yes | METADATA | script (`check-watch-outcomes.js --write-report`) |
| `run-state/watch.json` | run-state | yes | METADATA | script (`watch-state.js`; phase-map + `tempSession`) |
| `run-state/watch-checklist.md` | run-state | yes | METADATA | script (`init-watch-checklist.js` from template) |
| `run-state/continuation-prompt.md` | run-state | yes | METADATA | script (`watch-state.js`; session handoff) |
| `media/frames/frame-times.json` | (OS temp) | **never in repo** | METADATA | script (`scene-detect.js`; per-frame time fields, reloaded by `recover-watch-bootstrap.js`) |
| `media/frames/`, `media/contact-sheets/` | (OS temp) | **never in repo** | n/a | OS temp only |
| `*.vtt`, `video.*` | (OS temp) | no | SOURCE | OS temp, regenerable |

**Source identity and provenance add no rows to this table.** Every landed field rides inside an
artifact already listed:

- `sourceUrl`: a `run-state/watch.json` field, and the only place source identity lives. Source
  is never a directory level.
- `transcriptDegradation`: recorded in the `run-state/watch.json` phase map (transcript phase)
  and echoed on CLI output.
- `captionWait`: the note a live stream's caption wait leaves when it ended, or when a ranged
  run with ASR skipped it, recorded in the `run-state/watch.json` phase map (acquire phase) and
  echoed on CLI output.
- X blocked delegations: the refused outbound link is harvested, so it lands in
  `source/harvested-links.json`; the acquire phase detail carries the count.
- `source:`-prefixed envelope metadata (`source:snowflakeAliasing`, `source:blockedDelegations`,
  `source:counts`, `source:displayId`) are persisted for watch runs as the `sourceMetadata` block
  in `run-state/watch.json` (written only when non-empty). The `transcript` action keeps no
  run-state file and its CLI output carries none of these fields, so it does not surface them.
