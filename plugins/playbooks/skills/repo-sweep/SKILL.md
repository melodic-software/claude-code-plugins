---
description: "Run the hygiene catalog through one repo on one branch and resumable draft PR checklist (one commit per step, `/clear` between steps) or audit many repos in one pass. Actions: `plan`, `next` (first unticked step), `audit` (single-pass fleet audit), `review`. Use when: 'repo sweep', 'a hygiene playbook', 'fleet sweeps'."
argument-hint: "[plan|next|audit|review] [--fleet|--repo <repo>|--from-audit <dir>]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: anytime
  summary: Run the hygiene skill catalog through one repo, one PR, one commit per step
---

# repo-sweep

Runs the skills in `catalogs/hygiene.md`, in file order, against the current repository. The
catalog is the only home for which skills run, their order, arguments, applies-when tests,
default checked state, and override text; changing a sweep means editing the catalog.

## Invocation

| Invocation | Action | Procedure |
|---|---|---|
| `/playbooks:repo-sweep plan` | Recommend per entry, open the selection page, create the sweep branch and draft PR | [reference/plan.md](reference/plan.md) |
| `/playbooks:repo-sweep next [--from-audit <run-dir>]` | Run the first unticked step: audit (or read `<run-dir>/ranked-<repo>.md` and `duplicates.md`), review findings with the user, fix, one commit, tick | [reference/next.md](reference/next.md) |
| `/playbooks:repo-sweep audit [--fleet\|--repo <r>\|--owner <o>\|--repos-from <f>]` | Run read-only audit steps across all selected repositories in one pass (no `/clear` between steps; writes `<run-dir>/ranked-<repo>.md` and `duplicates.md`) | [reference/fleet-audit.md](reference/fleet-audit.md) |
| `/playbooks:repo-sweep review` | Ask the user what went wrong, dispatch an independent reviewer on the last step, merge both lists, audit and file each problem after approval | [reference/review.md](reference/review.md) |

No argument: run `${CLAUDE_SKILL_DIR}/scripts/state.sh` (below). Exit 10 or 11 means `plan`; exit 0
means `next`. Say which you chose.

Read the matching procedure file before acting; its `<skill-dir>` is `${CLAUDE_SKILL_DIR}`. Each action runs in a fresh session: `next` and
`review` rebuild all state from the PR body and the branch, never from the conversation.

Sweeps run in worktree-isolated sessions. In procedures, call scripts by path (`S/state.sh`, not
`bash S/state.sh`; they are executable) and run each git command as its own Bash invocation.
File issue bodies from a path, not from stdin.

**Record.** Claim: a worktree-isolated session refused `bash <script>`, a chained
`git fetch ... && git merge --ff-only ...`, and `gh issue create --body-file -` fed from a
heredoc whose text mentioned git, and accepted direct script paths, one git command per call, and
a body file. Probe: [#4537](https://github.com/melodic-software/claude-code-plugins/issues/4537).
No docs section or release note through Claude Code 2.1.296 names these forms, so the procedure
keeps them. The procedure files point here for these three forms;
`/source-control:worktree` (if enabled) owns the general accepted shapes, under "Accepted
command shapes for body-time and subagent Bash".

- **Pointer**: when deciding which Bash forms an isolated session accepts, fetch
  <https://code.claude.com/docs/en/worktrees#how-claude-code-enforces-isolation> live.
- **As of**: 2026-10-11 (section and release notes through 2.1.296)
- **Recheck trigger**: that section or a release note changes which Bash forms an isolated
  session accepts, or a live isolated session runs the three forms.

## Scripts

All under `${CLAUDE_SKILL_DIR}/scripts/`. Invoke by path, not through `bash`. Exit 2 is a usage
error everywhere; codes 10 and up carry the meanings below; any other non-zero code is a failed
`gh`, `git`, or `jq` call.

| Script | Does | Exit codes |
|---|---|---|
| `catalog.sh [--fleet-audit] <catalog>` | TSV per entry: id, phase, skills, args, checked, issue, applies-when, prime (`false` skips orchestrate/use-your-skills in `next`). `--fleet-audit` keeps only read-only entries tagged `- fleet-audit: true`. `--override <id>` / `--notes <id>` print that block | 1 duplicate id, entry with no `- skill:` line, unknown id |
| `skill-version.sh [--dir <loaded-dir>] <skill>...` | `<skill>@<version>`. `plugin:skill`: with `--dir` before it, the version of the copy the session loaded, from the nearest `plugin.json` or the plugin cache path, naming on stderr a version that differs from the install record; else the installed plugin's version, `@unknown` when not installed. `REPO_SWEEP_PLUGIN_DIRS` (colon-separated, as passed to `--plugin-dir`) overrides the install record. Bare name: `@personal` or `@project` when a skill of that name there replaces the bundled one, else `@builtin-<claude --version>`, `@unknown` when that prints none | 2 `--dir` with no value or no skill after it |
| `history.sh <catalog>` | TSV id, recommendation (`run`, `rerun`, `rerun-optional`), reason, from merged sweep PRs then `Playbook-Step` trailers | 1 catalog error |
| `render.sh --checklist <catalog> <selection-line> [<recs-tsv>]` | The PR checklist block plus `Not run:` | 1 bad id, selection, or TSV |
| `render.sh --page <catalog> <recs-tsv>` | The filled selection page on stdout | 1 as above, or template missing |
| `state.sh` | `key value` lines: `pr`, `branch`, `pr-state`, `mergeable CONFLICTING`, `playbook`, `dirty`, `untick-committed <id> <sha> <skill@version>...`, `done-unverified <id>`, `next <id> in-progress\|pending`, `sweep <n> <branch>` | 0 next step found; 1 no markers, or the open-PR listing reached its limit; 10 no sweep PR; 11 PR merged or closed; 12 dirty tree, step pending; 13 all done; 14 one open sweep on another branch; 15 several open sweeps |
| `tick.sh <id> in-progress` / `[--partial <detail>] committed <sha> <skill@version>...` / `[--partial <detail>] filed <issue-url> <skill@version>...` / `no-findings <skill@version>...` / `partial <detail> <skill@version>...` / `not-applicable <evidence>` / `[--partial <detail>] report-only <n> <skill@version>...` / `[--partial <detail>] declined <n> <skill@version>...` | Sets that checklist line, re-reads the body to confirm | 1 line missing, already done, or edit did not land |
| `guard.sh <base-sha> <pr-snapshot-file>` | Checks a step stayed on the branch and opened no PR | 10 stop (prints `branch-changed`, `base-not-ancestor`, `new-pr` lines); 11 prints `squash git reset --soft <base-sha>` |

The page template is `${CLAUDE_PLUGIN_ROOT}/reference/repo-sweep-plan-page.html`.
`<plugin-root>` in the reference files is `${CLAUDE_PLUGIN_ROOT}`.

`<plugin-repo>` in the reference files is the `owner/repo` this plugin ships from: the path of the
GitHub URL in the `repository` field of `${CLAUDE_PLUGIN_ROOT}/.claude-plugin/plugin.json`
(`jq -r .repository`). A manifest without one leaves it unresolved: ask the user for the
repository, and skip the override check in `plan` with that said.

## Formats

**Catalog** (`catalogs/<playbook>.md`, playbook name is the file stem): `###` heading is the
entry id; `- skill:` one or more skill names, comma-separated, run in order, each `plugin:skill`
or a bare name for a skill bundled with Claude Code; `- args:`,
`- applies-when:`, `- checked: true|false`, optional `- prime: false` (omit or any other value
means `next` invokes orchestrate and use-your-skills), optional `- fleet-audit: true` (marks a
read-only audit entry included in `audit` multi-repo passes), optional `- issue:` one line each; optional
`#### Override` and `#### Notes` blocks. `##` phase headings group entries for display only.
Arguments in angle brackets are resolved per repo before the step runs.

**PR checklist**, the only machine-read part of the PR body:

```markdown
<!-- repo-sweep:begin playbook=hygiene -->
- [ ] dead-code: code-tidying:audit-dead-code
- [~] batch-simplify: code-tidying:batch-simplify
- [x] residue-dissolve: code-tidying:remove-comments@1.4.0, no findings
<!-- repo-sweep:end -->
```

`[ ]` pending, `[~]` in progress (left in place when a step stops partway), `[x]` done. A done
line is one base outcome, then an optional partial suffix, or the separate not-applicable form:

- Base outcomes: `committed <short-sha>`, `no findings`, `no fix-eligible findings (N
  report-only)` when the skill produced report-only tiers the user reviewed and nothing was edited,
  `filed <issue-url>` when the step's only findings were fixed in another repository and filed
  there (`history.sh` adds no rerun path for it, so only a changed skill version recommends one;
  the operator decides when the upstream issue closes), or `findings declined (N)` when the user declined every fix-eligible finding shown. No commit
  carries the scope decisions of a declined step, so they live in a `repo-sweep scope decisions:
  <id>` comment on the sweep PR.
- Suffix `, partial coverage: <detail>` (one line, no commas) when the skill ran but did not
  cover the whole repo. It follows any base outcome, so partial never hides a commit or a
  report-only count. `tick.sh <id> partial <detail>` is the shorthand for `no findings` plus the
  suffix; `--partial <detail>` right after `<id>` adds it to `committed`, `report-only`, and `declined`.
  `history.sh` recommends `rerun` after partial coverage.
- `not applicable: <evidence>` replaces the base outcome and records no `skill@version`. `history.sh` ignores such a line for
  version history.

The next step is the first `[~]`, else the first `[ ]`.
A `Not run:` list outside the markers records entries left unchecked at plan time.

**Step commit** ends with a `Scope decisions:` section, then one final trailer paragraph:

```text
Scope decisions:
- <question>: <answer>

Playbook: hygiene
Playbook-Step: code-tidying:audit-dead-code@1.4.0
Co-Authored-By: ...
```

One `Playbook-Step` per skill the step ran.

**Selection line** the page emits: `repo-sweep-selection: <id>,<id>,...`, checked ids in order.

## Repo order

Single-repository writes stay one worktree and one pull request per repository; the fix order across
repositories is the operator's, and `plan` does not choose it. To audit many repositories before
opening per-repository sweeps, run `/playbooks:repo-sweep audit` ([reference/fleet-audit.md](reference/fleet-audit.md)):
it runs read-only audit steps across all selected repositories in one pass with no `/clear` between
steps and writes one ranked findings file per repository (`ranked-<repo-slug>.md`) plus one
cross-repository duplicates file (`duplicates.md`) under the run directory for `next --from-audit`
to consume.

## Boundary, the built-in `SendUserFile` tool

`plan` writes the selection page on this machine, where a person on another device cannot open it.

- **`SendUserFile` (built-in tool)**: sends files from the session to the person's device; the
  model calls it ([records](reference/send-user-file.md)).

**Routing:** when `SendUserFile` resolves in this session, send the selection page with it,
rendered, as well as giving its path. The selection still comes back as the pasted
`repo-sweep-selection:` line.

**Mutation gate:** sending copies the page off this machine; it carries only the catalog and this
repository's recommendations, and `plan` sends nothing else.

## Next

/source-control:pull-request ready

After the last step, to update the branch from its base, verify, and mark the sweep PR ready.

## Gotchas

- Reruns are not deterministic. A skill that ran at the same version can still find new things,
  so `rerun-optional` is never skipped automatically; the user decides.
- A bare skill name is stamped `@builtin-<version>` without proof that the bundled skill exists.
  A same-named personal or project skill replaces the bundled one and is stamped `@personal` or
  `@project` instead ([skills: resolve skills that share a name](https://code.claude.com/docs/en/skills#resolve-skills-that-share-a-name),
  fetched 2026-09-27). The Claude Code version standing in for a bundled skill's version is an
  inference from the observed path: a bundled skill loaded from
  `/tmp/claude-1000/bundled-skills/2.1.283/...` while `claude --version` printed 2.1.283
  ([#4601](https://github.com/melodic-software/claude-code-plugins/issues/4601)); no docs page
  states it. As of 2026-09-29, from that observation. Recheck when that docs table changes or a
  Claude Code release note gives bundled skills their own versions.
- The plugin version a session runs can differ from the one `installed_plugins.json` records
  after a mid-session update. Without `--dir`, `skill-version.sh` reports the installed version,
  which may never have run; `next` passes each skill's loaded directory and stops after an
  update notice. A `--plugin-dir` sweep sets `REPO_SWEEP_PLUGIN_DIRS` to the same directories.
  The Skill tool's "Base directory for this skill" line is the only source of the loaded path,
  and no docs page names it.
  - **Pointer**: when deciding whether a running session has picked up an updated plugin, fetch
    [When auto-update runs](https://code.claude.com/docs/en/plugins/loading#when-auto-update-runs)
    live.
  - **Recheck trigger**: a plugin env var exposes the loaded version.
- One session per sweep. `tick.sh` verifies its own write but takes no lock; two sessions ticking
  one PR body can lose a tick.
- An override exists only while a skill hardcodes its own branch, PR, or commit structure and
  offers no flag for the caller to set them. State it as your own instruction before invoking the
  skill; never append it to the skill's arguments. `plan` flags an override whose tracking issue
  has closed so it can be removed from the catalog.
- A skill that commits anyway is squashed into the one step commit by `guard.sh` exit 11. A skill
  that switches branch or opens a PR stops the step (exit 10); run `review` to file it.
- `review` never reuses the session that ran the step: dispatch a separate reviewer with procedure
  files and artifacts only, then merge its list with what the user reports.
- Dotfiles sweeps run in a worktree of the dotfile manager's source, and right after each step
  commit apply each changed or added target and remove the targets of deleted sources; see
  [reference/next.md](reference/next.md).
