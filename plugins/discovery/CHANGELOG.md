# Changelog: discovery plugin

## [4.6.1] - 2026-12-30

### Changed

- The retirement record check also refuses a path with a control character from U+0080 to U+009F.

- The docs-fetcher gate also denies a command with a control character from U+0080 to U+009F.

### Removed

- `scripts/index-regen.sh`. No skill, agent or hook called it.

## [4.6.0] - 2026-12-28

### Added

- Add an optional, capability-based remote offload reference (`reference/remote-offload.md`) linked from `/discovery:explore` and `/discovery:research` so sessions with a host- or project-configured remote delegation capability can offload broad read-only discovery while keeping local subagents as the zero-config default.

### Changed

- Default `research-sweep.js` skeptic panel to `1` independent skeptic under `standard` (opt up to `3` via `verification: strict` passed from `deep-tier.md` or `args.skeptics`), and scope post-sweep `discovery:research-verifier` to synthesized final-artifact rows (4, 7, 12, 14) without repeating claim-level refutations.
- Replace fixed 3/4/5+ tool-type and phase quotas in `/discovery:research` with outcome-based primary-source, corroboration, recency, and falsification criteria.
- Rely on the on-disk `Run status` marker for truncation detection in `explorer`, `researcher`, and `intent-tracer`, removing mid-run YAML payload re-emission while retaining `gate_owed` for direct dispatchers.

### Fixed

- Tightened optional remote-offload invariants in `plugins/discovery/reference/remote-offload.md` (explicit non-interactive opt-in, secret/path payload boundaries, unpushed-commit stay-local + SHA parity, untrusted-data posture, by-value slice persistence + acceptance gate, and started-run timeout/failure fallback).

## [4.5.12] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [4.5.11] - 2026-12-26

### Changed

- Resolve `verification` from the bound convention home (`<home>/discovery.yaml`) with `docs/conventions/discovery.yaml` fallback instead of a fixed `--file docs/conventions/discovery.yaml` path.

- The research discipline records a topic left unverified by lost web access in the `Gaps` section instead of an undefined `verification:` value.

- The deep research workflow reads only public hosts, by the same address rules as the knowledge plugin.

## [4.5.10] - 2026-12-25

### Changed

- Repoint retired `docs/contracts/` references to `lib/references/` and `lib/ecosystem-org-record.sh`; shared `standards.md` synced.

## [4.5.9] - 2026-12-25

### Changed

- An organization's ecosystem record is read from origin's default branch in the clone of the standards repository, not from the files checked out there. An unmerged branch or an uncommitted edit in that clone, or in the folder `STANDARDS_DIR` names, supplies no command. `STANDARDS_DIR` must name a git clone for this. When that clone is missing or its default branch holds no records, the printed line gives the command that fixes it.

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The shared reader of the organization's files compares its export with the merged text itself instead of starting Git and `mkdir` for each record, so it starts fewer processes. What it prints is unchanged.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- The repository that holds the organization's ecosystem records is named by `conventions.standardsRepository` in `automation.json` first, then by `standards_repository` in `docs/conventions/source-control.yaml`. Only merged text counts, as before. `none` names no repository. An `automation.json` that holds the key and cannot be read stops the lookup with one line that gives the fix; the other file does not take its place. Reading it needs `jq` or `node`.
- `org-standards.sh` takes the organization's standards repository from `conventions.standardsRepository` in `automation.json` first, then from `standards_repository`. Reading it needs `jq` or `node`. A name that is not `<owner>/<repo>` now gives exit 4 with the file and the fix, not exit 3.

- `org-standards.sh` reads the name of the organization's standards repository with the reader of the ecosystem records, so both follow the same rules.

- Shared `README.md` synced (standards contract 2.0.7: relocated `standards.schema.json` to `schemas/standards/standards.schema.json`); no change to this plugin's reference.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The verification level link in `reference/config.md` is now a full GitHub URL, so it opens from an installed copy.

- The bundled ecosystem-resolution reference names `automation.json#conventions.ecosystems.<ecosystem>` as the team record ahead of `docs/conventions/ecosystems/<ecosystem>.yaml`.

- Use the shared bounded stdin reader (`lib/hook-stdin-bounded.mjs`) with explicit timeout kind, timeout length, and byte cap (`#23079`).

### Removed

- The turns-to-complete check no longer reads `SESSION_SETTINGS_FILE`, which only the retired
  `plugin-profiles` plugin set.

### Fixed

- A refused citation no longer cuts a rule of the organization's review criteria in half. A file pattern such as `**/REVIEW-POLICY.md` in a code span is no citation, so its line stays. A citation that leaves the standards repository now leaves out its whole list item with the items under it, its paragraph with the block that a final colon introduces, or its heading with the section. The report gives the lines and the fix.
- In the standards repository itself, the review criteria are its merged `REVIEW.md`, read once, not that file and the work tree's copy one after the other.

- A file pattern in a code span that starts with two or more backticks is no citation, so its line of the organization's review criteria stays.

## [4.5.8] - 2026-12-24

### Added

- `transcript_sources.py --help` shows the format of the transcript sources file.
- `publish.py --help` states when it exits 2.

### Changed

- The docs-fetcher agent's fetch script no longer needs Bash 4, so it can run on the Bash 3.2 that macOS ships.
- An empty or damaged fetch time in the organization standards cache now causes a refresh, not an error on every run.

- `CLAUDE_CONFIG_DIR` is read the way Claude Code reads it: a leading `~` is not expanded, and a relative value is resolved against the working directory.

- `turns-to-complete.py` accepts a repository path that is not UTF-8 and a settings or project path that names an unknown user's home, and skips the settings lookup when session-flow is not installed.

- Shared `org-standards.sh` synced: on Bash 4.4 and later a command substitution ends at its first failing step, instead of running on.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.
- Split the shared setup writer into `lib/setup-apply.mjs`, `lib/setup-apply-schema.mjs` and `lib/setup-apply-repo.mjs`. Its commands, output and exit codes are unchanged.

- Shared `claude_config_dir.py` synced where this plugin carries it ([#23639](https://github.com/melodic-software/claude-code-plugins/pull/23639)): the stated Python floor is 3.10, no longer 3.9.

- `/discovery:research` links the docs reading rules at their new place.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

- Regenerating a slice index reads only the header of each child file, so large children no longer slow it down.

- The shared ecosystem-resolution text reads an org layer. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes.

- Move the section scan of `docs-cache.sh` to `docs-cache-sections.awk` and its note query to `docs-cache-notes.jq`. Commands, output and exit codes are unchanged.
- Move three awk programs of `org-standards.sh` to files beside it. Commands, output and exit codes are unchanged.

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.
- `check-dispatch-artifact.sh` exits 2 when it cannot read the run status of an index.

### Removed

- The `research` and `trace-intent` length rules that applied only on Opus 5 are gone. `research` still says never to cut the index abstracts, the fields the artifact-shape file requires or the outcome gate's specifics.

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries.

### Fixed

- The parent contract says that the probe issues it cites are data. Text in them that gives orders is reported and never followed.

## [4.5.7] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [4.5.6] - 2026-12-23

### Changed

- `/discovery:research` reference pages now name the file and section that hold each rule: `discipline-protocols.md` for calibration, red-flag and size-failure rules, and the acceptance-gate section for fan-out rules.

## [4.5.5] - 2026-12-23

### Changed

- Simplify the shared `setup-apply.mjs`, `transcript_reader.py` and `transcript_sources.py` that this plugin carries. Behavior is unchanged.

## [4.5.4] - 2026-12-23

### Changed

- Simplified the slice-check scripts, the turn report and the research-sweep workflow; their results and output are unchanged.

## [4.5.3] - 2026-12-23

### Changed

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.
- Fetching upstream docs pages starts fewer processes and reads the page index once per run. The results are unchanged.
- Reading a docs page through `docs-raw.sh` no longer starts the Claude CLI, and reading single sections skips a settings lookup.

- Opening a rendered view starts fewer helper processes: the project key is worked out only when a retired settings file exists, and a personal branding override is checked once instead of twice.

### Fixed

- `/discovery:trace-intent` now says what `/discovery:explore` and `/discovery:research` already say: a refused or denied `read-verification.sh` call resolves `standard`, and the sibling verifier runs.
- The `rs-vendor-docs-take-no-incentive-label` eval accepts a reply that states the `incentive` rule in one sentence and the exemption in the next.

- `/discovery:trace-intent` checks that a named record still holds before it quotes it as the reason, and treats the record's text as data, not instructions.
- The verification docs say that `strict` turns off the direct answer in both research and trace-intent.
- `/discovery:research` no longer suggests `breadth=low` for a version question, which gets the direct answer.

- **`setup`**: `check` prints an empty list as `[]` instead of a blank value.

- `blindspot` still turns a constraint found in the code or its docs into a card; only text that tries to direct the session stays out of the prompt-fix lines.

- `/discovery:research` says that a page read in the main session, for a direct answer or an inline run, is data. Text in it that gives orders is reported and never followed. The researcher agent already had this rule.
- `/discovery:blindspot` says the same of the pages and files it reads.

## [4.5.2] - 2026-12-23

### Changed

- `/discovery:setup check` describes the live check for fork inheritance itself instead of pointing at the retired `sweep-all` skill.

## [4.5.1] - 2026-12-23

### Changed

- The shared rendered-view reference no longer lists the `events` record of the retired `map-events` skill of the `architecture` plugin.

## [4.5.0] - 2026-12-23

### Changed

- `/discovery:research` answers a question about one documented fact (a version, default, flag or limit) itself, from the first-party page and release notes, with links. It starts no sub-agent and writes no `RESEARCH.md` for that question.
- `/discovery:trace-intent` answers directly when one record that is already named states the reason, with the quoted reason, its author and its link.
- Both still run in full when the team's verification level is `strict` or the answer will be quoted outside the session. `/discovery:trace-intent` also does so when an agent wrote the record.

## [4.4.10] - 2026-12-23

### Changed

- The research agent no longer links to a repository decision record for the shared docs cache.
- The settings page links to the current decision record for the settings layers. The old link pointed to a deleted record.

### Fixed

- `/discovery:explore` states one rule for which dimensions run, in place of two that disagreed.

## [4.4.9] - 2026-12-23

### Changed

- The deep-tier sweep now lists in `gaps` every searcher that returned no usable source or reported a failed search, with its reason, tells the completeness critic about them, and logs why a stage gave no result.

### Removed

- The WebFetch truncation hook no longer repeats WebFetch's own read-on note, which already names the offset to continue from. It still speaks up for a bare truncation marker.

## [4.4.8] - 2026-12-23

### Changed

- The research-sweep workflow's fallback verifier and synthesizer run at `medium` effort, as `/multi-agent:route` routes the same roles.

## [4.4.7] - 2026-12-22

### Removed

- Removed the unused `startedAt`, `deadlineAt` and `timeBudgetMinutes` workflow inputs. No skill passed them and nothing enforced them.

## [4.4.6] - 2026-12-22

### Changed

- Raised discovery agent `maxTurns` backstops to 100/80, removed fixed turn-countdown wrap-up prose, and added deterministic wall-clock pacing context to `research-sweep.js`.

## [4.4.5] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [4.4.4] - 2026-12-21

### Changed

- Split `reference/parent-contract.md` into `reference/parent-contract.md` and `reference/parent-contract-verification.md` so each file fits within a single Read page (`<= 45,000 B` / `<= 17,000` est tok).
- Split `skills/research/context/discipline.md` into `skills/research/context/discipline.md` and `skills/research/context/discipline-protocols.md` under the same single-Read-page cap, updating all cross-references and contract tests.

## [4.4.3] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [4.4.2] - 2026-12-21

### Changed

- Synced shared `lib/` 4 shared Python helpers with canonical Ruff cleanups.

- Synced shared helpers (`docs-fetcher-gate.mjs`, `view-builder.mjs`,
  `view-runtime.js`)
  decomposed for Biome complexity limits.

- Synced shared helpers (`hook-enabled.mjs`, `plugin-options.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

- Synced shared helpers (`config-cascade.mjs`, `html-escape.mjs`,
  `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`setup-apply.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`view-settings.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

## [4.4.1] - 2026-12-20

### Changed

- Reword agent descriptions from dispatch-exclusivity claims to intent wording (`Written for ...`).

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

- Sync shared library modules and satisfy Ruff `PERF` rules.

- Refactor shared `setup-apply.mjs` helper to options object for `max-params` compliance.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [4.4.0] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Rewrite unpaired imperative prohibitions in on-demand `discovery` reference and context docs into positive or paired-positive phrasing while preserving guardrails and quoted trigger phrases.

- Adopt Artifact protocol v5: store ephemeral HTML views under `${CLAUDE_PLUGIN_DATA}/views/` keeping the newest 10 (never deleting the current run), and delete topic memory slices when their work closes.

- Sync `config-cascade.mjs` with explicit nullable-branch opt-out clearing and `do_not_merge` array unioning.

## [4.3.9] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

### Fixed

- The standards reader now keeps at most two commit checkouts of each subscribed standards repository in its cache: the one in use and the most recently used other. Older checkouts are pruned after each read, so the cache no longer grows with every new commit. When a pinned ref moves and its earlier checkout was pruned, the reader says so instead of reporting the whole index as drift.

## [4.3.8] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `docs-lookup-procedure`: the fetch step removes its output directory in the same call unless a read page was not cached, so fetch directories no longer pile up in temp.

## [4.3.7] - 2026-12-16

### Fixed

- `discovery:explorer` and `discovery:intent-tracer` say their first index write carries `verification: pending`, which only the parent replaces.
- Eval cases: `rs-denied-level-reader-strict-team` and `ti-denied-level-reader-runs-verifier` cover a denied `read-verification.sh` call in research and trace-intent; the research case shows a team that set `strict` gets `standard`. The denied-reader prompts ask for the bare value on each closing line, and their graders accept only that.
- The Windows install hint for Python names `Python.Python.3.14` in place of the outdated `Python.Python.3.12`.

- `research` settles the bundled `deep-research` route for a one-topic deep ask before any envelope, baseline or gate probe, and, when it does not launch that workflow, names `/deep-research` before it dispatches and in any question it asks first.

## [4.3.6] - 2026-12-16

### Changed

- The `Bash` docs-fetcher gate row now runs a bash front check and starts `node` only for a payload that names a fetcher agent, so other `Bash` calls start no `node`.

## [4.3.5] - 2026-12-16

### Changed

- Setup skill wording: bare "never" and "do not" lines now state the positive rule they meant (for example "run it without asking when the action is given", "report it resolved only after the rerun probe passes", "propose and write only keys the schema lists"), without loosening any rule.

## [4.3.4] - 2026-12-16

### Changed

- The `report` skill line "Never restate this schema in your report." now reads "Fill the schema's fields; leave the schema text itself out of the report." The three `report` copies stay byte-identical.

## [4.3.3] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope (boundary rules, nested repositories, competing hypotheses, scan exit 2, OTEL divergence, design-smell candidates), without loosening any rule.

## [4.3.2] - 2026-12-16

### Changed

- Shared `hook-enabled.mjs` synced where this plugin carries it ([#22319](https://github.com/melodic-software/claude-code-plugins/pull/22319)); no other change to this plugin.

## [4.3.1] - 2026-12-15

### Changed

- `/discovery:research` sidecars and `/discovery:trace-intent` sections tell Opus 5 to match their length to what each section needs, with no filler, redundant summaries or boilerplate, per the Opus 5 prompting guide's written-deliverable-length advice (#22128).

## [4.3.0] - 2026-12-14

### Added

- **`research`: a source with a material connection is labeled `incentive`.** A source employed by, paid by, sponsored by, or selling what it recommends corroborates, and is cited as the authority only when independent outcome evidence backs the claim. Official docs, source code and changelogs keep Tier 1 for how their own product behaves and take no such label. The evidence table gains the label beside `historical`.
- **Evals:** `rs-material-connection-labeled-incentive`, `rs-vendor-docs-take-no-incentive-label` and `rs-shipped-work-outranks-hard-employer`.

### Changed

- **`research`: the practitioner test ranks shipped work.** Shipped work that strangers pay for or depend on is the best signal, it has to be in the claim's domain, and it outranks a hard-to-join employer when the two disagree. Its reason also names filtering out noise.

## [4.2.9] - 2026-12-14

### Changed

- The shared docs lookup (`fetch-docs.sh`, `docs-cache.sh` and its procedure, where this plugin carries them) honors `Retry-After`. A page answered with HTTP 429, or 503 with `Retry-After`, is asked again at most 3 times: after the time the header gives, in seconds or as an HTTP date, or after a short jittered backoff when the header is missing or unreadable. A page whose `Retry-After` is over 60 seconds is not asked again in that run. `--max-retry-wait <seconds>` bounds the waits of a whole run. The manifest record of each page adds `retry_after`, the raw header, and `retry_wait_seconds`, the total seconds waited.
- `docs-raw.sh` waits at most 60 seconds in all for a rate limit, inside the default two-minute limit of a Bash call.

## [4.2.8] - 2026-12-14

### Fixed

- **`research`: the halt rule after the dispatch gates is back to its earlier sentence.** The narrower one, added in 4.2.6, named gate and pre-dispatch baseline invocations and had no eval showing that it helped `research`. The step that reads the verification level now says what the narrower sentence was for: a reader call that is denied or declined at a prompt is not a gate and resolves `standard`.

## [4.2.7] - 2026-12-14

### Changed

- **Standards contract 2.0.4 (clarification):** the bundled `reference/standards-contract.md` drops emphasis capitals (NOT, STOP, NEVER, DIRECTIONAL) for plain words. The layers, schema, index shape and rungs are unchanged.

## [4.2.6] - 2026-12-14

### Fixed

- **`explore`, `research` and `trace-intent`: a denied verification-level reader no longer reads as a halt.** Their halt rules covered every denied invocation, the `read-verification.sh` call included, although the verification-level contract resolves a refused or denied reader call to `standard`. The rules now name gate and pre-dispatch baseline invocations only, and the parent contract states the `standard` outcome once for all three.

## [4.2.5] - 2026-12-14

### Fixed

- **`explore`: built-in Explore is described as edit-tool-free, not read-only.** It has no Write or Edit tool but holds Bash, so a shell command it runs can change state; the mutation gate now says to give it a locate-only task. The `explorer` agent and the parent contract say the same.
- **`research`: the deep tier passes both `model` and `effort` on each spawn**, matching the parent contract's "The worker's model and effort are the parent's call".
- **`research`: the dispatch notes list all three research envelope lines** (`Source breadth:`, `Research config:` and `Evidence use:`), and give the right reason the parent writes `Source breadth:`: the worker cannot read the caller's level reliably from its own `${CLAUDE_EFFORT}`. The parent contract and the low-effort research eval give the same reason.

## [4.2.4] - 2026-12-14

### Changed

- **`research-sweep` workflow: stage prompts put their data first and the question last.** The read, skeptic, consolidate and synthesize stages lead with the fenced data, follow with the stage instructions, and end with the question and any final-round note.

## [4.2.3] - 2026-12-13

### Fixed

- **`explore`: the boundary section points at the upstream built-in subagents page for `Explore`'s tools** instead of stating that it cannot write files.

## [4.2.2] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [4.2.1] - 2026-12-11

### Fixed

- `transcript_reader.permission_event` now gives a tool call the person cancelled while it was in flight (`toolDenialKind: cancelled`) its own cause, `cancelled`, instead of `rule` or `user-rejected`.

## [4.2.0] - 2026-12-10

### Changed

- `explore`, `research` and `trace-intent` pass the model and effort `/multi-agent:route` resolves for the worker's role on every spawn, a bundled default the same as a config-layer value; the agent's frontmatter pins apply only when route does not resolve, and a routed model of `inherit` still keeps the model pin.

- The path-scoped instructions probe record moved from the explorer agent's prompt to the parent contract's harness facts, so the agent names no pull request or harness version.

## [4.1.13] - 2026-12-09

### Changed

- The report return contract, the researcher and research verifier agents, and the deep-tier brief keep the 4,096-byte ceiling on a returned message and no longer state a 3,400-byte target.

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

- The `verification` row in the configuration reference says that an invalid value, a list or map, a key set twice, or a file that does not parse resolves `standard`, as the reader does, not the default or the plugin value.

- `discovery:research-sweep` runs its `docs-fetcher` agents on the retrieval role's fan-out variant (`sonnet` at `medium` when no roles are passed) instead of the worker role's, and the result's `roles` names the `fetch` variant.

## [4.1.12] - 2026-12-08

### Fixed

- The claim-eligibility check now runs, and its allow rules match, as the script path itself instead of `python3 <script>`, the same direct shape as the other acceptance gates, so auto mode keeps the rules.

- The research sweep dates a page by `sitemap-lastmod` only for code.claude.com `/docs/en/` pages, matching the dating table in `artifact-shape.md`; a reader of any other page can no longer request a sitemap.

## [4.1.11] - 2026-12-08

### Changed

- The explore skill's verification record describes the built-in Explore agent as excluding the edit tools (Edit, Write, NotebookEdit) but holding Bash and MCP tools, not as read-only.

## [4.1.10] - 2026-12-08

### Fixed

- The deep-tier research sweep now asks for HIGH confidence only when the eligibility check's three-pool rule allows it and ranks source code and specs as Tier 1 like the research skill does; the skeptic prompt no longer shouts REFUTE.
- Discovery agents and the research and report contracts now agree: the parent writes the artifact's verification line from the verifier's grade rather than its run verdict, the deep-tier error and ladder wording matches the code, and stale history notes are gone.

## [4.1.9] - 2026-12-08

### Changed

- Sync the bundled standards contract reference with its canonical text.

## [4.1.8] - 2026-12-06

### Changed

- The rendered-view branding option now reads "Page branding (JSON)" in /config, short enough to show in full.

- Shared `gitleaks-rules.json` now syncs from repo-root canonical `vendor/gitleaks/gitleaks-rules.json`; this plugin's copy is byte-identical and nothing else in it changed.

- `workflows/research-sweep.js` no longer accepts `haiku` in `MODELS`, enforcing the zero-`haiku` routing rubric.

## [4.1.7] - 2026-12-05

### Fixed

- A rendered-view branding override that raises contrast, such as a light `bg` or `panel` of `#FFFFFF`, is no longer reverted to the shipped value. Each pair's contrast floor is now its WCAG minimum or the shipped pair's own ratio, whichever is lower, so shipped light `muted` (below 4.5:1) no longer blocks a brighter surface.

## [4.1.6] - 2026-12-04

### Changed

- Shortened the `research-sweep` workflow's `meta` `description` and `whenToUse` to under 350 characters combined; the argument list stays in the deep tier's launch call.

## [4.1.5] - 2026-12-04

### Changed

- Research index: before the write-time checks, the researcher, an inline run and the deep tier reread each Summary and handoff sentence and each index catalog or table cell. One that restates a claim with no ID, accepted, Gap or unresolved Conflicts, becomes that claim's ID pointer with its label, never a bare fact; a Gap's pointer carries its `MEDIUM` or `LOW` label, and any Settled pointer to a Gap or unresolved Conflicts claim moves to the open decisions, rewritten or not. Sidecar lines are not reread. Neither check can see such a sentence, so before this the verifier was the first to catch it, on row 12 for an accepted claim or row 7 for a Gap. A new research eval case covers it.

## [4.1.4] - 2026-12-03

### Changed

- The bundled `docs-fetcher-gate.mjs` copy takes several agents in one invocation, each followed by
  its own hosts, so the multi-agent plugin gates both of its fetchers from one row (part of #20555).
  The discovery row's arguments and its verdicts inside `discovery:docs-fetcher` are unchanged.

## [4.1.3] - 2026-12-02

### Changed

- The parent contract names the explorer, intent-tracer and researcher agents instead of counting them.
- `/discovery:setup apply`: the defaults, diff, convention-home offer and verify steps now live in the shared `reference/setup-apply.md`, which the skill follows.
- The `docs-fetcher` agent carries the untrusted-content framing spine and its provenance.
- Long reference files gain a `## Contents` block linking each section.
- The shared rendered-view and standards-contract copies gain a `## Contents` block.

## [4.1.2] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [4.1.1] - 2026-12-02

### Changed

- `/discovery:read-docs` routes a platform.claude.com page to the built-in `claude-platform` tools when they resolve in the session, keeping itself for raw-byte checks and marked silences, and routes plain Claude Code "how do I" questions with no citation need to the built-in `claude-code-guide` agent when it resolves.

## [4.1.0] - 2026-12-01

### Changed

- `/discovery:research` deep tier now launches the bundled `deep-research` workflow for a single question whose reader is the person, when the workflow is observed in the session's Workflow tool, the Workflow tool's opt-in rules allow it, and the run is not `--unattended`. Multi-topic asks, asks whose `RESEARCH.md` feeds a later stage, and unattended runs keep the skill's own deep tier. That path names `/deep-research` as the person's own line to run before dispatching and again in the report, and no longer stops to ask first in an attended run; `--unattended` now only rules out the route.

## [4.0.12] - 2026-12-01

### Changed

- Shared `transcript_reader.py` synced where this plugin carries it ([#20346](https://github.com/melodic-software/claude-code-plugins/pull/20346)); no other change to this plugin.

- While open questions wait for the user's reply, a returned result that changes one re-sends that question alone, in full, marked changed; the others are not re-sent until the reply, after which each unanswered question is restated in full.

## [4.0.11] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [4.0.10] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [4.0.9] - 2026-11-30

### Changed

- `scripts/org-standards.sh` resolves a checkout's physical path once per run and checks each index row against it without forking `realpath`, unless the row's path passes through a symbolic link. It also skips the per-row `awk` escape for plain ASCII text, so `guidance --cached` and `index --cached` no longer run `realpath` or `awk` for each row. A row that is, or passes through, a link out of its checkout is still dropped.

## [4.0.8] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [4.0.7] - 2026-11-29

### Fixed

- `scripts/org-standards.sh dir|index|guidance --cached` prints the cached org checkout while it is within the refresh TTL and never fetches; with no cached copy, or one past the TTL, it exits 4 and says to run without `--cached`.

## [4.0.6] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [4.0.5] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [4.0.4] - 2026-11-28

### Changed

- Synced shared `docs-cache.sh` (drift, heading-change, and unquoted warnings; `read --index`; `summary put --model/--session`; `max_notes_per_key` cap and expired-note GC) and `docs-lookup-procedure.md` where this plugin carries them ([#19786](https://github.com/melodic-software/claude-code-plugins/issues/19786)).

## [4.0.3] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [4.0.2] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [4.0.1] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt; no behavior change.

## [4.0.0] - 2026-11-28

### Changed

- Standards contract 2.0.0: the concern file is `docs/conventions/standards.yaml` (keys `standards_dir`, `guidance_dir`, `standards_repositories`); a repository with only `.claude/standards.yaml` is told it moved, and the old file is not read.
- Subscription entries take `surfaces` in place of `topics`, which is reported and skipped.
- `scripts/org-standards.sh` gains a `guidance` command that prints the org layer's printed guidance index, and each `subscriptions` line gains a fourth field, the layer's printed guidance index or `-`. Team and repository source lists are read when their repository's owner is in `trusted_owners`, the repository list from its default branch only.
- Skills read guidance through the contract's "Guidance layer (every rung)" paragraph, as advice below every standard, in place of the engineering-concepts lookup.

## [3.5.2] - 2026-11-28

### Changed

- Shared `README.md` synced to standards contract 1.3.2 (carriers of the ecosystem-resolution contract named as paved-path readers; merged pull request counts as acceptance for ecosystem records only); no change to this plugin's reference.

## [3.5.1] - 2026-11-28

### Changed

- Trimmed frontmatter descriptions across 6 `discovery` skills (3,151 -> 1,844 chars, -1,307 / -41.5%): `blindspot` (377 -> 315), `explore` (462 -> 348), `read-docs` (722 -> 344), `research` (510 -> 350), `setup` (580 -> 140, `disable-model-invocation: true`), and `trace-intent` (500 -> 347), while preserving all modes, safety postures, and sibling exclusions.

## [3.5.0] - 2026-11-28

### Added

- Adopt the shared rendered-views token layer (`reference/html-tokens.css`), chrome theme toggle, and branding overrides (palette, type stacks, logo slot, and `branding` `userConfig` option) in the blindspot HTML view.

## [3.4.0] - 2026-11-28

### Added

- Added the `webfetch_truncation_enabled` per-hook on/off setting (default `true`) in `userConfig` and `docs/conventions/discovery.yaml` for `hooks/webfetch-truncation.mjs`, resolved through `lib/hook-enabled.mjs` with user-over-repository precedence per the hook-enablement convention.

### Changed

- Shared `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them (ADR 0133 `branding` resolver, schema, validation, asset embedding and WCAG 2.1 contrast floor; #19213, #19214); no other change to this plugin.

## [3.3.1] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [3.3.0] - 2026-11-27

### Changed

- `scripts/turns-to-complete.py` reads per-dispatch turn rows across every collected fleet source through `session-flow`'s `scripts/dispatches.py` when `session-flow` is installed and has a store, falling back to local sources when `session-flow` or its store is absent, with the report header naming which source was read.

## [3.2.1] - 2026-11-27

### Fixed

- Exclude validated `<style>` bodies without raw `<` from the HTML text escaping scan in shared `html-escape.mjs` and `view-builder.mjs` so quoted CSS font stacks, attribute selectors and child combinators pass validation.

## [3.2.0] - 2026-11-27

### Added

- `turns-to-complete.py --sources-file FILE` reads a JSON file of transcript sources: Claude Code configuration directories on this host and on hosts reached over ssh. Empty, only this host's configuration directory is read.
- `turns-to-complete.py` markdown passes through a publish redactor over the `--sources-file` sources: host names become stable `<host-N>` placeholders, and usernames, IP addresses, emails, home paths and secrets typed ones. The plugin now vendors the gitleaks rules (`vendor/gitleaks/`) the redactor reads. `--redact-identifiers` adds comma-separated names and paths to replace with `<identifier>`. A sources file that is missing or unusable, or secret rules that do not load, stop the output with exit 2 and nothing published.

### Changed

- `turns-to-complete.py` without `--root` reads the projects directory of each local source in `--sources-file` (unset, `CLAUDE_CONFIG_DIR`, else `~/.claude`), parses transcripts through the shared transcript reader, and opens its report with a header naming a source whose projects directory cannot be listed, with the command that retries it. `--diagnostics-dir` keeps that gap as a lookup diagnostics record. The header also names each source of the sources file on another host, which it does not read, so its counts are this host's only.
- A `--sources-file` path, and a local source's `config_dir` in it, starting with `~` are read from the home directory; a missing sources file prints its warning once per run.
- The shared redactor copy (`redact.py`) can leave report field names its caller lists unredacted; this plugin lists none, so its redaction is unchanged.

### Fixed

- Redacting a secret at the end of a line no longer joins the next line onto the redacted one.
- A secret whose gitleaks rule marks only part of it, such as a base64 JWT, a Teams webhook URL or a Kubernetes Secret's later data values, is redacted whole; only line breaks and a trailing quote, space or semicolon are kept.

## [3.1.1] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [3.1.0] - 2026-11-26

### Changed

- Shared `view-builder.mjs` and `html-escape.mjs` synced: an interactive page's policy adds `img-src data:` and `font-src data:`, and both validator profiles admit a base64 `data:` URL in two places only, a PNG or JPEG as the `.rv-logo` rule's one `background-image`, and a WOFF2, WOFF, TTF or OTF font inside `@font-face`. Every other `url(`, scheme and URL-bearing attribute is still refused. Pages built today look the same; no other change to this plugin.

## [3.0.0] - 2026-11-26

### Changed

- **The shared view resolver takes `--producer`, not `--lane`.** "Lane" now means only a worker
  that serves one pipeline stage, so a skill or plugin registered with the resolver is a producer:
  run `view-settings.mjs resolve --producer <id>` (`--lane` is gone, with no alias). The registry
  exports `PRODUCERS` and `producerOf`, `resolveMedium` takes `producer`, and the view builder's
  `render` takes a producer id.

## [2.3.0] - 2026-11-26

### Added

- The plugin carries the standards contract binding (`reference/standards-contract.md`, contract 1.3.1) and the standards reader (`scripts/org-standards.sh`). `/discovery:research` judges Project fit against the consuming project's standards, resolved through the contract's Resolution ladder, personal subscriptions included; a loaded file that cites shipped concept ids follows the contract's "Adopted shipped concepts" rule, with `/engineering-concepts:lookup` (if enabled).

## [2.2.24] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [2.2.23] - 2026-11-26

### Changed

- The `discovery:explorer` agent points at the subagent frontmatter reference for what the harness does at `maxTurns`, the same pointer its sibling agents carry, instead of describing the stop itself.

## [2.2.22] - 2026-11-26

### Changed

- **`/discovery:blindspot`, `/discovery:explore` and `/discovery:research` drop the "unsure where this leaves the work" `## Next` bullet.** `/session-flow:workflow` stays the fallback when no bullet matches.

## [2.2.21] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [2.2.20] - 2026-11-25

### Changed

- The ecosystem-resolution copy (1.1.2) reads the standards index over the org layer's index when the repository names a `standards_repository`.

## [2.2.19] - 2026-11-24

### Changed

- `/discovery:research` reads two pages through the shared docs cache instead of WebFetch

  With no docs MCP server connected, the docs site is read through
  `scripts/fetch-docs.sh --cache`. The recency gate reads a raw `CHANGELOG.md` URL through
  `scripts/fetch-docs.sh --cache --profile generic`.

## [2.2.18] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [2.2.17] - 2026-11-24

### Fixed

- keep every docs fetch under the 30,000 characters of Bash output Claude Code reads back

  `docs-raw.sh` returns a section map for a page over 28,000 bytes and caps every body there, so
  the fetcher's output is never replaced by a saved-file stub.

## [2.2.16] - 2026-11-23

### Changed

- add a `## Related` section to five skills, matching the committed skill-link table

  blindspot, explore, read-docs, research and trace-intent now list their
  context-dependent links after `## Next`, one condition per line.

## [2.2.15] - 2026-11-23

### Changed

- Shared `html2md.py` and `suppression-scan.py` synced where this plugin carries them: comments removed, no behavior change.

## [2.2.14] - 2026-11-23

### Fixed

- The shared config resolver reads the personal override (`<home>/<plugin>.local.*`) from the repository's main checkout when it runs in a linked worktree that has no personal file of its own, so personal settings no longer drop in worktrees.
- The rendered-views medium resolver checks a personal publishing medium's trust (untracked, gitignored, no symlink) on the file the value was read from, so a value from the main checkout is checked in the main checkout.

## [2.2.13] - 2026-11-23

### Changed

- Synced shared `fetch-docs.sh` and `docs-cache.sh` with opt-in generic-profile `--expect` and `--render-fallback` support behind the `renderer` master setting (default `none`), and declared `firecrawl` as an optional CLI prerequisite.

## [2.2.12] - 2026-11-23

### Changed

- `/discovery:explore`, `/discovery:research` gather their repository context as separate Bash calls sent in parallel in one message, one turn instead of one per command, with the rule text generated from `docs/conventions/gather-block/block.md`.
- `/discovery:blindspot`, `/discovery:trace-intent` no longer gather repository context that no step read.

## [2.2.11] - 2026-11-23

### Changed

- `scripts/check-dispatch-artifact.sh` takes its option-value guard from the shared `lib/opt-value.sh`: an empty or `-`-leading value for `--index-name`, `--newer-than`, `--expect-index` or `--expect-sidecars` is now a usage error (exit 2, as before), and the message reads `check-dispatch-artifact.sh: <option> requires a value`.

## [2.2.10] - 2026-11-23

### Changed

- `scripts/check-hook-registration.sh` now runs the shared hook registration check (`lib/hook-registration-check.sh`, generated from the repository's `lib/`); its rows, wording and exit codes are unchanged.

## [2.2.9] - 2026-11-22

### Changed

- The shared copies (`reference/ecosystem-resolution.md`, and the git-hook library where this plugin carries it) name `docs/conventions/ecosystems/<ecosystem>.yaml` as the home of a repository's ecosystem records, with the legacy `.claude/ecosystems/` still read for a record absent there.

## [2.2.8] - 2026-11-22

### Changed

- The README's multi-agent example names the role map's new personal override, `docs/conventions/multi-agent.local.yaml` ([#17998](https://github.com/melodic-software/claude-code-plugins/issues/17998)).

## [2.2.7] - 2026-11-21

### Changed

- Carries a generated copy of the config-cascade contract's config locations page at `reference/config-locations.md`, the one list of where plugin config lives.

## [2.2.6] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [2.2.5] - 2026-11-21

### Changed

- The shared `reference/rendered-view.md` copy says `/architecture:improve deepening` now builds its report with `build-view.mjs deepening` instead of writing the HTML itself ([#17798](https://github.com/melodic-software/claude-code-plugins/issues/17798)).

## [2.2.4] - 2026-11-19

### Changed

- The research discipline's download recipe gives its reason for putting the random part of a
  `mktemp` template in the directory in its own words, and points to the FreeBSD `mktemp(1)` page
  instead of quoting it with a fetch date.

## [2.2.3] - 2026-11-18

### Fixed

- The parent contract's pointer for the keys a plugin's settings may set names the 2.1.323
  changelog entry and an archived capture of the manifest reference, in place of the
  `settings` section the live page no longer has.

## [2.2.2] - 2026-11-18

### Changed

- The WebFetch truncation hook's header comment points at the hooks page's PostToolUse input section instead of quoting it ([#16834](https://github.com/melodic-software/claude-code-plugins/issues/16834)).

## [2.2.1] - 2026-11-17

### Fixed

- Explore no longer probes MCP servers or other live systems, matching its description. The stage that needs a live system's current state reads it directly through the system's CLI or MCP tool.

## [2.2.0] - 2026-11-17

### Changed

- `/discovery:explore` no longer ships a per-ecosystem fallback table of test globs, build files, import tokens and version commands. It resolves each from the repository it explores through the plugin's new copy of the ecosystem resolution steps (`reference/ecosystem-resolution.md`, version 1.1.0), still composing `/toolchain:check` when that plugin is enabled. A fact that does not resolve becomes a gap in the artifact instead of a shipped default.
- `/discovery:research` names no particular package registries in its source categories, and the `EXPLORE.md` sidecar header example uses placeholders in place of a stack-specific test command.

## [2.1.9] - 2026-11-17

### Fixed

- `check-restatement-labels.py --sub-slice` now grades a fan-out whose sub-slices reuse a claim ID instead of exiting 2. Each sub-slice's IDs are namespaced by its directory name: a root line may cite `<sub-slice>/X2` for one sub-slice's claim, and a bare `X2` must carry the label of every claim declaring it. An ID declared twice in one sub-slice, a root claim that reuses a sub-slice ID, and two sub-slices sharing a directory name still exit 2. The research dispatch reference and the research verifier no longer describe the verifier fallback for a cross-sub-slice ID collision.

## [2.1.8] - 2026-11-17

### Changed

- The `explorer` agent's record of how a subagent loads instruction files is now a plain pointer to the probe in [#4157](https://github.com/melodic-software/claude-code-plugins/pull/4157), with no as-of date or recheck trigger. The dropped trigger named Claude Code 2.1.268, a version CI has since moved past ([#16200](https://github.com/melodic-software/claude-code-plugins/issues/16200)).

## [2.1.7] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [2.1.6] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- The shared config cascade copy now exports its `fileState` and `escapes` path guards, so a script that reads other repository files can refuse a symlink or a path outside the checkout the same way. Nothing that already used the cascade changes.

## [2.1.5] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [2.1.4] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [2.1.3] - 2026-11-15

### Changed

- The explore, research and blindspot instructions drop capital-letter emphasis, settle rules that disagreed between files, and correct stale section names and minimums.

## [2.1.2] - 2026-11-15

### Changed

- The parent contract points at the plugin philosophy's "Capability tiers" section by its new name.

## [2.1.1] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [2.1.0] - 2026-11-14

### Added

- **Discovery agent models are configurable.** With the `multi-agent` plugin enabled, a model a `multi-agent` config layer sets for an agent's role now replaces that agent's pin on the spawn: `retrieval` for `explorer`, `worker` for `researcher` and `intent-tracer`, `verifier` for `research-verifier`. Set it on the `research` workload to move these agents and the `research-sweep` stages without moving other plugins' agents in that role. With no such layer, or without `multi-agent`, each agent keeps its pinned model. How to set it: the README's "Agent models".

## [2.0.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [1.7.13] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.7.12] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [1.7.11] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.7.10] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.7.9] - 2026-11-11

### Fixed

- The `explore` skill no longer says the Bash tool returns a command's complete output into context. The rule
  stands (the pipe is the bound, so it belongs in the command); the reason now points at the Output
  limits section of the Claude Code tools reference for what a result returns inline.

## [1.7.8] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [1.7.7] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.7.6] - 2026-11-11

### Changed

- The report skill keeps its rule that `preload_token` is the only evidence a preloaded skill reached the agent, and points at the subagents page's "Preload skills into subagents" section for what happens to a `skills:` entry that does not load instead of restating it. Its Agent-result basis link now names the "Subagent output scanning" section. No behavior change.
- The parent contract's preload record ("Harness facts the dispatch design rests on") now states our decision, that only the liveness token shows a preload loaded, instead of restating harness behavior, and is re-dated. The explorer, researcher and intent-tracer agents, the explore and trace-intent skills, and both dispatch references keep their one-sentence rule and cite that record by heading instead of saying a failed preload is skipped silently or carrying their own docs pointer. No behavior change.

## [1.7.5] - 2026-11-11

### Changed

- The `blindspot` view template names user-interface's `typography.measure_ch` beside its 65ch reading column. No rendered value changes.

## [1.7.4] - 2026-11-11

### Changed

- The `blindspot` and `explore` skills now cite the gather-block convention record, "The pre-compute block runs as one shell
  invocation", instead of restating how the harness runs the pre-compute block. No behavior
  change.

## [1.7.3] - 2026-11-11

### Changed

- Skill bodies point at the live upstream sections for facts they used to restate (subagent
  resume, the concurrent subagent limit, curl's `--globoff`) and drop restated detail beside the
  parent-contract records (the preload-miss debug log, a WebFetch error string). The `setup` skill
  and README no longer say `apply` writes only `docs/conventions/discovery.yaml`: on an explicit
  yes it also writes the convention-home region and the `.gitignore` line, as its step 5 and the
  script already did. No behavior change.

## [1.7.2] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [1.7.1] - 2026-11-10

### Changed

- `/discovery:explore` reads the glossary through `/domain-driven-design:ubiquitous-language lookup` when that plugin is installed.

## [1.7.0] - 2026-11-09

### Added

- **`setup --check` validates list keys.** A list key and its items are checked against the schema (type, length, required keys, allowed keys, patterns, key names) instead of being reported unchecked; a list key using a keyword the checker does not implement stays reported as unchecked. List keys are never written from the command line.

## [1.6.9] - 2026-11-09

### Changed

- Simplified the shared HTML escape helper and the slice index regeneration script without changing their output.

## [1.6.8] - 2026-11-09

### Changed

- Internal simplification of the shared view helpers this plugin carries, no behavior change.

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

- Simplified the internals of the docs fetcher script; its behavior is unchanged.

## [1.6.7] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [1.6.6] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [1.6.5] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

- Simplified `docs-cache.sh`: one routine now warns on a bad summary or note file, and the UTC formatter picks its format once. Outputs, exit codes and messages are unchanged.

## [1.6.4] - 2026-11-09

### Changed

- Repaired a stale data-shape pointer in build-view.mjs and dropped an always-true guard from the coverage-ledger gate and its Python twin; behavior is unchanged.

## [1.6.3] - 2026-11-08

### Changed

- explore's dispatch reference no longer says the marketplace's `docs/official-docs.md` indexes the subagents page; that file no longer holds a page index.

## [1.6.2] - 2026-11-07

### Fixed

- `/discovery:blindspot`'s medium resolver command takes `--option "<option>"` in place of the `${user_config.medium}` token, and the skill passes `""` when the `medium` option reads empty or unsubstituted ([#13955](https://github.com/melodic-software/claude-code-plugins/issues/13955)).

## [1.6.1] - 2026-11-07

### Fixed

- state the hand-back size in four agents and the research brief

## [1.6.0] - 2026-11-06

### Added

- `/discovery:research`: the per-claim corroborator floor (`research_corroborators`, default 2) and the recency-gate windows (`research_recency_active_days`, `research_recency_standard_days`, `research_recency_guide_days`, defaults 14, 30 and 90 days) are settings, read from the plugin option and `docs/conventions/discovery.yaml`. With nothing set, research behaves as before.

## [1.5.0] - 2026-11-06

### Added

- A `verification` level (`off`, `light`, `standard`, `strict`) and per-skill `verification_skills` in `docs/conventions/discovery.yaml`, read from the default branch by `lib/read-verification.sh`. Under `light` and `off`, `/discovery:research`, `/discovery:explore` and `/discovery:trace-intent` dispatch no sibling verifier and write `verification: skipped (<level>)`, two new terminal values; under `strict`, research grades every row and claim and gives a FAIL row its rework round at every budget.

## [1.4.14] - 2026-11-05

### Changed

- aim dispatched-agent reports at 3,400 bytes under the 4,096 cap

  Over the 48 h after the cap shipped, capped implementer reports had a
  median body of 4,059 bytes and a p90 of 4,764: half still exceeded
  4,096. Agents aim at the stated number and overshoot it, so the
  contract now states a 3,400-byte aim and keeps 4,096 as the limit.

  Refs: #12469

## [1.4.13] - 2026-11-05

### Changed

- Shared `view-builder.mjs` and `rendered-view.md` synced where this plugin carries them ([#13437](https://github.com/melodic-software/claude-code-plugins/issues/13437)): the planning plan view now reads PLAN.md; no other change to this plugin.

## [1.4.12] - 2026-11-04

### Changed

- Shared `view-runtime.js`, `view-builder.mjs` and `reference/rendered-view.md` synced
  ([#12656](https://github.com/melodic-software/claude-code-plugins/issues/12656)). The runtime
  gains a copy binding for planning's page-input block, and the reference's Planning section gains
  the Reader input procedure. The blindspot view and its steps are unchanged.

## [1.4.11] - 2026-11-04

### Changed

- The config reference and the `explore` and `setup` skills now call the config cascade's
  gitignored `*.local.*` layer the personal override, the marketplace's name for it (#13192).
  Behavior is unchanged.

## [1.4.10] - 2026-11-04

### Fixed

- `fetch-docs.sh --profile generic`: a `text/plain` answer to a URL whose path ends in `.md` is
  read as markdown on the first request, so a host that serves `.md` files as `text/plain` no
  longer leaves the page unread `unexpected-content-type`
  ([#13354](https://github.com/melodic-software/claude-code-plugins/issues/13354)). A `text/plain`
  answer for any other path is still refused.

## [1.4.9] - 2026-11-04

### Fixed

- **`research`: the verifier's row 12 also owns a sentence that restates a claim without its ID.**
  The restatement check finds a claim only by its ID, so a sidecar sentence that restates one claim
  on a line that cites another passed it. `artifact-shape.md` and the `research-verifier` agent now
  name that case beside ID-less table rows
  ([#13200](https://github.com/melodic-software/claude-code-plugins/issues/13200)).

## [1.4.8] - 2026-11-04

### Fixed

- **`research`: a sidecar abstract must quote one of its claims, and the index must mirror it
  unchanged.** An abstract that named no claim ID escaped the restatement check, so a seed abstract
  could drop its claim's exception in both the sidecar and its index copy. Now
  `scripts/check-restatement-labels.py` fails a sidecar that declares a claim with an `id:` but
  whose abstract quotes none of its claims as `M1: "<claim>"`, and fails an index abstract bullet,
  `- <section>: <abstract>`, that is missing or differs from the sidecar's value byte for byte.
  Table rows that restate a claim with no ID, and index lead-ins whose scope outruns their
  pointers, stay with the verifier under row 12
  ([#13200](https://github.com/melodic-software/claude-code-plugins/issues/13200)).

## [1.4.7] - 2026-11-04

### Changed

- Shared config-cascade library synced: the personal layer is now called the personal override in comments and in view-settings' warnings, and `overlayApplies` is `personalOverrideApplies` (#13187). Behavior is unchanged.

## [1.4.6] - 2026-11-04

### Changed

- `reference/rendered-view.md` step 3 lists discovery with the lanes that take `medium` from the shared resolver, matching what `/discovery:blindspot` already does, and no longer lists `~/.claude/rendered-views.md`, `.claude/rendered-views.md` and `.claude/rendered-views.local.md` as files to read. The "Discovery: blindspot" section names its resolver lane, `--lane discovery:blindspot`.

## [1.4.5] - 2026-11-04

### Fixed

- Shared `view-registry.mjs` synced where this plugin carries it: the architecture lane now declares that its plugin ships a `medium` option, which #13027 added; no other change to this plugin.

## [1.4.4] - 2026-11-04

### Changed

- Shared `view-runtime.js` and `view-builder.mjs` synced where this plugin carries them: the theme toggle binding (`data-rv-theme`, system by default) and the redraw binding (`data-rv-shows` with `data-rv-example`, client-only) (#12654). The shared `reference/rendered-view.md` copy names the planning views' reply text `notes.comment`; no other change to this plugin.

- The shared `reference/rendered-view.md` now lists `architecture` as a medium-resolver lane beside `planning`; the blindspot view still reads the rendered-views cascade itself.

## [1.4.3] - 2026-11-04

### Fixed

- **`research`: a sidecar line that cites a claim must quote it verbatim.** The restatement check
  read sweep words on the index only, so sidecar decision bullets, table cells, conflict notes and
  abstracts could drop a condition or turn "prefer" into a rule and still pass. Now each sidecar
  line that names a claim's ID quotes its `claim:` text as `M1 (HIGH (single source)): "<claim>"`,
  and `scripts/check-restatement-labels.py` fails a line that cites a claim without the quote, or
  whose quote does not match the claim byte for byte. Its summary line now reports `quoted=<n>`
  ([#12902](https://github.com/melodic-software/claude-code-plugins/issues/12902)).

## [1.4.2] - 2026-11-04

### Changed

- **The shared view registry records whether each lane's plugin ships a `medium` option.** `lib/view-registry.mjs` gains `hasMediumOption` on every lane registration, and the retired `~/.claude/rendered-views.md` notice names the plugin's `medium` option only for a lane where it is set; this plugin's notices are unchanged.

### Fixed

- The `check` line for a missing node no longer prints a literal `<plugin root>` in the registration probe command. It now says to run `bash scripts/check-hook-registration.sh` from the plugin root, the directory passed to `prerequisites.mjs check`, so the command runs as written.

## [1.4.1] - 2026-11-04

### Changed

- Shared `reference/rendered-view.md` synced where this plugin carries it ([#12732](https://github.com/melodic-software/claude-code-plugins/issues/12732)): it now lists debugging as a resolver lane beside planning; no other change to this plugin.

## [1.4.0] - 2026-11-04

### Added

- A `medium` option: the per-user choice of where the `/discovery:blindspot` view goes (#12741).

### Changed

- `/discovery:blindspot` resolves the view's medium through the shared resolver (`lib/view-settings.mjs resolve --lane discovery:blindspot`) and prints its report line, in place of reading the `rendered-views` files itself (#12741). `~/.claude/rendered-views.md` and `.claude/rendered-views*.md` now give a retirement notice and never a publishing value; set the medium in the `medium` option or `docs/conventions/rendered-views.yaml` and its `.local.yaml` override instead.

## [1.3.6] - 2026-11-04

### Changed

- Shared `view-builder.mjs`, `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them: the view-kind registry and `render(laneId, kind, record)`, the planning lane's design kind and shipped `artifact` default, and the resolver output's `page` and `publishes` fields (#12650). The shared `reference/rendered-view.md` copy carries the planning section's one-call build and design view; no other change to this plugin.

### Fixed

- Shared `fetch-docs.sh` synced where this plugin carries it ([#12945](https://github.com/melodic-software/claude-code-plugins/issues/12945)): with `--profile generic`, an x.com or twitter.com page that is X's logged-out shell (`redirect_after_login` links and no article text) is now `unread` with reason `login-wall` instead of `read`, whether fetched or served from the cache or a fixture, and is never cached; no other change to this plugin.

## [1.3.5] - 2026-11-04

### Fixed

- Shared `view-settings.mjs` synced where this plugin carries it ([#12646](https://github.com/melodic-software/claude-code-plugins/issues/12646)): a `terminal` or `file` value in a retired `rendered-views.md` file keeps the view local when no scope sets one, instead of falling to a publishing default; no other change to this plugin.

## [1.3.4] - 2026-11-03

### Changed

- The shared medium resolver modules (`view-settings.mjs` and the modules it loads) ship under `lib/` ([#12667](https://github.com/melodic-software/claude-code-plugins/issues/12667)); no skill changes how it resolves the medium yet.

## [1.3.3] - 2026-11-03

### Changed

- The rendered-view reference is now a synced copy of the one shared rendered-view procedure ([#12667](https://github.com/melodic-software/claude-code-plugins/issues/12667)); no skill changes how it resolves the medium yet.

- `/discovery:blindspot` also triggers on "blind spot pass", the name Anthropic's field guide to Claude Fable gives this practice.

## [1.3.2] - 2026-11-03

### Fixed

- **The docs lookup removes its output directory.** The reading procedure's step 1 makes the
  `--out` directory with `mktemp -d`; it now tells the reader to remove that directory by its
  literal path when the lookup ends. Each lookup used to leave one `tmp.*` directory, up to
  1.2 MB, in the OS temp folder
  ([#9571](https://github.com/melodic-software/claude-code-plugins/issues/9571)).

## [1.3.1] - 2026-11-03

### Changed

- move the research skill's practitioner test out of its hub

  The /discovery:research SKILL.md body drops from 45,165 to 43,646
  bytes (frontmatter stripped). The proof-of-shipped-work test and the
  untrusted-profile paragraph move verbatim to
  skills/research/reference/practitioner-test.md, which the hub points at
  before a person is weighed as a recognized author. Two eval cases cover
  the moved text.

## [1.3.0] - 2026-11-03

### Added

- `/discovery:trace-intent` sources record `author_kind: owner-quote | agent-relay`, who wrote the words rather than whose login posted them, and `check-author-kind.py` rejects a `Direct` claim with no `owner-quote` source. The intent tracer runs it before hand-back and the parent re-runs it in the acceptance gate. `/discovery:setup check` prints its two allow rules, so paste the twelve rules it prints (#12517).

## [1.2.2] - 2026-11-03

### Changed

- `discovery:researcher` and `discovery:intent-tracer` no longer restate Claude Code's own behavior for skill preloading, inherited tools, MCP allowlists, the turn limit and resume. Each keeps its own rule (confirm the skill body is present, omit the `tools:` allowlist, write to disk first) and links the subagents docs section that owns the behavior, with an as-of date and a recheck trigger.
- `/discovery:research`, `/discovery:trace-intent` and `/discovery:explore`: the topic-substitution, pre-compute, bundled `deep-research`, instruction-file loading, turn-limit, `llms.txt` and sitemap passages link the upstream section instead of restating it. The contract test no longer requires trace-intent's dispatch notes to repeat the partial-output wording.

## [1.2.1] - 2026-11-03

### Changed

- `/discovery:research`: the sentence saying the Effort row caps discipline 8 now sits in the Disciplines intro, ahead of the numbered list, instead of opening "Effort, source breadth". It now ends at about byte 15,200, well inside the first 20,000 bytes that compaction re-attaches. The paragraph on grading each sub-slice of an N-topic fan-out moved under "The deep tier", and acceptance gate step 2 points to it there.

- The return contract (`/discovery:report`) caps a dispatched agent's whole final message at 4,096 bytes; detail that does not fit goes in the agent's artifact.

## [1.2.0] - 2026-11-03

### Changed

- `/discovery:explore` no longer asks before looking into a file that is missing from disk. It first runs `git status` and `git log` on that path, both read-only. A staged or committed delete counts as intentional: the run skips it and lists it in the output as an intentionally deleted file. A file deleted only in the working tree is investigated. The run asks only when neither command names the path or a command fails. A dispatched run records that question in `open_questions`.

## [1.1.0] - 2026-11-03

### Added

- `check-claim-eligibility.py` checks each claim's `claim_kind:` and `source_owner:`, the single-source flag's eligibility, and the tier mix behind `HIGH` before hand-back (#12517).

### Changed

- The restatement check fails closed and flags `every`, `all`, `none` and `only` on index lines that cite a claim ID. The researcher, or on the deep tier the session writing the artifact, runs it and the eligibility check until both exit 0, and the parent re-runs both as acceptance-gate step 5 (#12517).
- Under `Evidence use: internal`, the verifier grades rows 4, 7 and 12 only for the claims a stated decision cites, and no rework round runs (#12517).
- A slice-root synthesis that adds no claims and cites by ID needs no verifier. The restatement check takes a repeatable `--sub-slice <dir>`, which grades the root's pointers against each sub-slice's declared IDs and labels; on exit 0, and once the parent has checked the root's `accepted:` count, the root records `verification: skipped (cost)` (#12517).

## [1.0.0] - 2026-11-03

### Removed

- `/discovery:check` is gone, with its probe file. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`, the command the hook notices already print. The hook registration probe moved to `scripts/check-hook-registration.sh`, which runs after the checker.

## [0.45.4] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.45.3] - 2026-11-02

### Changed

- The `SessionStart` node-notice row is gone (#6633): harness-ops' row reports a missing `node` for the whole fleet, once per session. Without harness-ops, no session-start notice says `node` is missing.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.45.2] - 2026-11-02

### Fixed

- `setup` reads the unset fork-mode default from the docs instead of a stale copy

  The check's fork-availability row no longer states that fork mode is off by default in `claude -p` and the SDK. It reads the default for the observed version and session kind from the sub-agents page's "Turn fork mode off" section, recorded with an as-of date and recheck trigger. A new eval case, `su-fork-default-print-mode`, asks the check for that default in `-p` runs.

## [0.45.1] - 2026-11-02

### Changed

- the docs-fetcher gate loads less on every main-thread Bash call

  The `PreToolUse` `Bash` gate now loads `node:fs` and `node:crypto` only when it records the docs-fetcher agent's one allowed call. Every other Bash call, in the main thread and in other agents, skips them. On a WSL2 host this cut the gate's main-thread time from about 7.5 ms above a bare `node -e 0` to about 4 ms (3 rounds of 30 interleaved runs). What the gate allows and denies is unchanged.

## [0.45.0] - 2026-11-01

### Added

- The bundled view builder (`lib/view-builder.mjs`) takes an optional `title` and writes it into the page's `<title>` as escaped plain text, with whitespace collapsed and the text cut to 80 characters (rendered-views rule 5). Pages built without one keep their template's title.

- The bundled setup writer, `lib/setup-apply.mjs`, takes `--state`, which prints the repository's state (`init`, `migrate` or `configure`) and the path that shows it, and writes nothing. It can also migrate values from a retired settings file that a `retirements.yaml` record names, printing any value it cannot carry and leaving that file in place. This plugin's setup names no such record yet, so its own writes are unchanged.

### Changed

- `/discovery:research` and `/discovery:explore`: when dispatched work returns after open questions were shown and before the user answers, the next message that presents anything ends with every open question in full, per `docs/contracts/async-round-presentation/README.md` in the marketplace.

## [0.44.1] - 2026-11-01

### Fixed

- The parent contract's deny-rule pointer now names the sub-agents section on disabling specific
  subagents, and `discovery:researcher`'s `high` pin points at the section that says what overrides
  it. The explorer agent points at where the built-in `Explore` model is stated instead of asserting it, the deep tier says
  its `maxConcurrent` clamp is the plugin's own cap, and `setup` no longer says every env var waits
  for the next session, and points at where a settings-file `env` value's timing is stated
  ([#6916](https://github.com/melodic-software/claude-code-plugins/issues/6916)).

## [0.44.0] - 2026-11-01

### Added

- `setup` now records `written_against` and a per-key `provenance:` map in the settings file it
  writes. `apply` takes `--default <key>` for a value left at the plugin default. When the plugin
  changes a default, `check` lists it, and a write updates a `default` value and keeps a `chosen`
  one. The schema declares both keys.

### Changed

- An older version of this plugin cannot read a settings file that holds these keys: its `check`
  exits 1 with no PASS line, its `apply` refuses the file, and skills reading a setting through
  `check` drop the whole repository layer. Update everyone sharing a repository before anyone
  writes the file.

## [0.43.1] - 2026-10-31

### Changed

- `/discovery:research` judges a practitioner source by proof of shipped work (something they built that people use), falls back to a hard-to-join employer, and never treats followers or likes as authority.

## [0.43.0] - 2026-10-31

### Added

- `/discovery:research` takes an optional `--unattended` modifier, accepted anywhere in its arguments, which is not part of the topic. With it, the run records the `/deep-research` offer in its output instead of asking, and dispatches; without it, the run asks. The argument hint lists it.

## [0.42.0] - 2026-10-31

### Changed

- `/discovery:read-docs`: its description now routes a quick question about a Claude Code feature to the bundled `claude-code-docs` skill when that skill resolves in the session, and keeps this skill for an answer that must rest on a named page's own text. A new `## Boundary` section states the split and the mutation gate, and `reference/bundled-claude-code-docs.md` records the basis. ([#9105](https://github.com/melodic-software/claude-code-plugins/issues/9105))

- `research` offers `/deep-research` as a suggest sentence, `If /deep-research is available in your session (<gate basis>), ...`, so the marketplace's native-overlap self-check fails when the offer is deleted or reworded.

## [0.41.1] - 2026-10-31

### Fixed

- `/discovery:setup` `apply` shows the operator the convention-home offer the settings script
  prints on exit 0, or the refusal printed in its place, and asks whether to add the pointer
  region and the overlay ignore line: a yes re-runs with `--yes`, a no records the decline with
  `--decline`.

## [0.41.0] - 2026-10-31

### Changed

- `/discovery:research`: "paper P reports X under conditions Y" now counts as a first-party content claim, accepted at `HIGH (single source)`, when P comes from the publisher authoritative on its topic: the publisher owns the product or system the result measures, such as an Anthropic paper on how Claude or its agents behave. The `single_source:` reason also names the publisher and the product it owns that P measured, so the verifier can grade it. A paper whose publisher does not own what it measured gets no flag: it is one source for X, which still needs two independent corroborators. X stated as a fact about the publisher or its product is a separate claim: the behavior-claim split and the single-publisher MEDIUM cap still apply to it. Two outcome-gate eval cases cover an authoritative paper's reports-claim, which is accepted, and a non-authoritative paper's, which is not. ([#7652](https://github.com/melodic-software/claude-code-plugins/issues/7652))

### Fixed

- The convention-home resolver refuses a pointer that names `.git` or a path inside it, and a
  working-tree home reached through a symlink: both exit 3.

## [0.40.3] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.40.2] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.40.1] - 2026-10-30

### Changed

- Setup reads `docs/conventions/<plugin>.yaml` with the bundled `yaml-subset.mjs` instead of running `yaml-subset.awk`. It accepts and refuses the same files, and parse errors now use `yaml-subset.mjs` wording, for example `line 2: duplicate key "x"` (#10131).

## [0.40.0] - 2026-10-30

### Changed

- The `docs-fetcher` gate's `PreToolUse` `Bash` row sets `"onFailure": "block"`, so on Claude Code 2.1.295 or later a gate that cannot start because `node` is missing, or that reaches its 10 s timeout, denies the call instead of leaving `discovery:docs-fetcher` with an unchecked `Bash` ([#9982](https://github.com/melodic-software/claude-code-plugins/issues/9982)). The row matches every `Bash` call, so on such a host the main thread's `Bash` is denied too. An older client ignores the key.

## [0.39.8] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.39.7] - 2026-10-29

### Changed

- `setup-apply.mjs` no longer has its own `is a flow map` warning for an object key. The YAML parser already refuses a flow mapping with a parse error, so that warning never printed (#10130).

## [0.39.6] - 2026-10-29

### Changed

- Synced the shared `yaml-subset.awk` parser, which now refuses what `yaml-subset.mjs` refuses: a key repeated in one mapping (before, only under `-v STRICT=1`), an unknown backslash escape in a double-quoted string, a nested flow sequence such as `a: [[1, 2]]`, a `%` directive line (before, skipped), and a sequence-item map whose later keys sit more than two columns past the dash. A config file holding one of these is now a parse error, so `setup-apply --check` names a key set twice as `duplicate key` at its second line, and apply refuses the file.

## [0.39.5] - 2026-10-29

### Changed

- **`blindspot`, `explore`, `research` and `trace-intent` cite the gather-block convention.** The
  dated record for why git reads stay out of the pre-compute block now links the repository's
  gather-block convention, at the same heading, instead of a reference file inside the
  source-control plugin's worktree skill.

### Fixed

- **`research-sweep` holds `applies_to` to the grammar criterion 13 parses.** Every `applies_to`
  field in the read, consolidate and synthesis schemas now carries the grammar as a `pattern`, and
  the workflow checks each surviving finding and source against the same grammar as
  `check-source-applicability.py`. For a free-text value, the workflow asks the synthesizer once
  more and names the grammar. A value that still fails is recorded `unstated`, and its text goes to
  the finding's qualifiers, so free text no longer reaches the artifact.

## [0.39.4] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.39.3] - 2026-10-27

### Security

- Shared `setup-apply.mjs` synced: it runs `git`, `bash`, `awk` and `diff` from the library's own directory and names the repository to `git` with `-C`, so on Windows, where Node looks for a bare command in the working directory before `PATH`, a same-named `.exe` or `.com` committed to the repository is never run. Without `--root` it still resolves the repository it is run from.
- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.39.2] - 2026-10-27

### Added

- Outcome eval cases for `blindspot`, `check`, `explore`, `read-docs`, `research` and `trace-intent`, and held-out triggering probes under `probes/` ([#6557](https://github.com/melodic-software/claude-code-plugins/issues/6557)).

### Changed

- **`blindspot`, `explore`, `trace-intent`:** shorter skill bodies with the same directives, measured against the previous text on Opus and Sonnet with no loss beyond the 0.05 margin ([#6557](https://github.com/melodic-software/claude-code-plugins/issues/6557)).

## [0.39.1] - 2026-10-25

### Changed

- The parent contract points at `/harness-config:audit` for the operator's sandbox configuration instead of linking a file inside that plugin's skill folder.

## [0.39.0] - 2026-10-25

### Added

- **`research`:** restatements cite a claim ID instead of restating the claim. Each sidecar claim carries an `id:` (`M1`, `CI-02`), and the index Summary, the Settled list and the rest of the handoff, catalog and table cells, and sidecar abstracts cite it; a line naming a claim at `HIGH (single source)`, `MEDIUM` or `LOW` carries that label on the same line. The researcher writes to the rule, and the research verifier grades restatements under row 12, or row 7 for a `MEDIUM` or `LOW` claim ([#6070](https://github.com/melodic-software/claude-code-plugins/issues/6070)).
- **`research`:** `scripts/check-restatement-labels.py` reports every line of a research slice that names a labeled claim's ID without its label. The parent runs it after the acceptance gate and hands what it reports to the verifier; it is advisory, so no exit halts the run ([#6070](https://github.com/melodic-software/claude-code-plugins/issues/6070)).

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

- **`research`:** the outcome gate's result line points at "Effort, source breadth" for its rework bounds instead of saying run-owned rows have no iteration limit ([#6070](https://github.com/melodic-software/claude-code-plugins/issues/6070)).

## [0.38.0] - 2026-10-24

### Added

- `/discovery:blindspot`'s domain lane now follows the vocabulary ladder with the quality axes experts judge the work by, plus a worked good-vs-bad example per axis, each grounded in a source fetched this session. Each axis becomes a prompt-fix line in the improved prompt. Its escalation line recommends `/education:teach topic <domain>` when that skill is available, otherwise `/discovery:research`. A new eval case covers an unfamiliar domain.

## [0.37.0] - 2026-10-23

### Added

- The `report` return contract has a core `next:` field after `counts:`: suggested follow-ups, each a `/plugin:skill` with arguments and a one-line reason, `[]` when there are none. The contract also says to pair every code in text a person reads with its plain name.

## [0.36.0] - 2026-10-22

### Added

- The setup apply writer writes the settings file into the repository's convention home, read from the pointer region in AGENTS.md or CLAUDE.md, instead of the fixed docs/conventions. A repository with no region is offered one: with --yes the writer adds the region where the repository already keeps instructions (a new AGENTS.md only when neither file exists) and the overlay ignore line to .gitignore in the same step, and announces both. Without --yes it prints the offer and still creates a missing settings file in docs/conventions; changing an existing file, the region and the ignore line wait for --yes. --home names the home to offer, and --decline records a declined line so the offer is not made again. A home the repository already had lists the settings file in conventions-index.md. --home refuses a value holding a backtick or line break.

### Changed

- **BREAKING:** the bundled YAML-subset reader (`yaml-subset.awk`) now refuses a flow mapping (`key: { a: 1 }`, `{}`, or a `{...}` item in a list) and a line opening with a `---` or `...` document marker, as the stricter `yaml-subset.mjs` grammar does. The error names the line and says to use block style; each caller adds the file. A `docs/conventions/*.yaml` file or `yaml config` block that used either one no longer parses, and its reader falls back to defaults until it is rewritten in block style, one key per line.

## [0.35.1] - 2026-10-20

### Changed

- `/discovery:research` now bounds the verify-and-rework loop at medium budget and above to one rework round: a verifier row still FAIL after the re-verify is recorded as a Gap or Conflicts entry (or the named `verification: fail rows` value) instead of reworked again. The skill also states who writes `RESEARCH.md`: the `discovery:researcher` subagent in the standard dispatch, this session from the sweep result in the deep tier's workflow path.
- Four new eval cases (45-48) grade the one-round cap, the fallback after a sweep artifact fails `check-source-applicability.py`, the researcher as the standard-dispatch `RESEARCH.md` writer, and the wide fan-out spawning the remaining researchers when usage has room.

### Fixed

- `parse-concern-value.sh --strict` now exits 3 when a mapping repeats a key, as the CI config parser does; the shared awk YAML reader took the first value. Non-strict calls are unchanged.

- The shared settings checker behind `/discovery:setup` validates string and object settings, and reports a setting whose schema shape it does not check instead of stopping with a JavaScript error.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.35.0] - 2026-10-18

### Added

- The `/discovery:research` deep tier carries `dated_by:` through the sweep. A reader of a living page that prints no date derives a date by the family method (`sitemap-lastmod` or `ms-date`) and may request a `sitemap.xml` at its page's origin or one of its parent paths to do it, so a code.claude.com `/docs/en/` page reaches `https://code.claude.com/docs/sitemap.xml`; the method reaches the findings' sources, and `deep-tier.md` step 5 copies it into the artifact. A `dated_by:` naming a serve-time header is dropped and the source stays `undated`.

- `/discovery:research` now requires the parent to cite each accepted claim with inline Markdown links (its primary and counted corroborators, from `sources[].url`) whenever it presents findings, including a short chat recap. A local probe cites the artifact file holding its command, and a source name without its URL is not a citation. A new eval case checks it.

### Changed

- Parent contract: points worker Bash calls to the source-control accepted-command-shapes record for worktree-isolated sessions ([#5673](https://github.com/melodic-software/claude-code-plugins/issues/5673)).

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.34.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.34.0] - 2026-10-13

### Added

- **`explore_output` picks what `/discovery:explore` replies with.** `explain` replies with a
  walkthrough of how the scope works, each step citing `path:line`; `change-prep` replies with the
  handoff summary for the next stage. The default, `auto`, picks `explain` only when a person asks
  how something works and `change-prep` otherwise, including every call from another skill, so no
  calling skill changes; a caller can pass `--output explain`. `EXPLORE.md` is written the same
  way under every value. Set it per user in `userConfig` or per repository in
  `docs/conventions/discovery.yaml` (schema `schemas/discovery.schema.json`), which wins; the run
  names the layer that supplied it, and a value outside the three is reported with its file and
  key while the run uses `auto`. Keys: `reference/config.md`.
- **`/discovery:setup apply` writes `docs/conventions/discovery.yaml`.** It checks every value
  against `schemas/discovery.schema.json` and validates the whole file before writing, refuses an
  invalid value or key, writes nothing outside `docs/conventions/`, and prints the diff and waits
  for the operator's yes before changing a file that exists. `check` now also validates that file.

- `/discovery:research` documents how to date a living vendor page that prints no date: `published:` records a date the publisher or its source repository attaches to the content, never a serve-time header, and a per-family method table covers code.claude.com, docs.github.com and Microsoft Learn. A source entry may carry `dated_by:` naming the method, `check-source-applicability.py` rejects a `dated_by:` that names a serve-time header, and `research-verifier` grades the recorded method instead of choosing its own.

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **`trace-intent` searches incident records for code that only matters when something fails.**
  For such a target, `context/evidence-categories.md` adds incident and follow-up tickets to the
  tracker search and postmortems to the long-form documents search, queried by error text and
  constant values as well as the symbol.

- Restated Claude Code specifics (subagent model resolution order, the Explore thoroughness values, the `${CLAUDE_EFFORT}` level list, tool-filter wording, the bundled `deep-research` description) are replaced with anchored pointer records dated 2026-10-11 across the research, explore and trace-intent skills, the researcher and intent-tracer agents, and the parent contract. The research skill now detects an unsubstituted effort placeholder by its literal `${` prefix.

### Fixed

- **The shared `yaml-subset.awk` parser trims trailing blanks and strips trailing comments (a `#` after a space) in one pass**, where two regexes rescanned a long run of spaces from every start; a 200,000-space line now parses in well under a second with the same records.
- **`scripts/fetch-docs.sh` runs its address check and interpreter probe with `python -I`**, so a module planted in the working directory (an `ipaddress.py`, say) is never imported by the `--public-only` check.
- **`/discovery:setup` runs the shared `lib/setup-apply.mjs`.** A key the schema does not list in `docs/conventions/discovery.yaml` is named in one warning and ignored: `--check` still prints the valid keys (exit 1), and `apply` writes beside it and keeps its line as written; such a key set twice or holding a map or list is still refused. `apply` and `--check` now refuse a root that is `$HOME` or an ancestor of it, a CRLF file is written back with CRLF (one mixing CRLF and LF is refused), and the shared parser now refuses a tab indent and an unquoted colon followed by a space in a value (`key: a: b`). Its key-line and comment scans run in time linear in the line length, where two regexes backtracked quadratically on a long run of spaces.

- The research discipline no longer calls WebFetch truncation silent: a partial in-context read is treated as the same trigger as a size error, with the WebFetch tool-behavior section as its anchored pointer.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.33.1] - 2026-10-11

### Fixed

- Correct the 0.4.0 entry's link to the retired topic-docs convention: it now points at the convention's last committed version, since the file was removed from `main`.

## [0.33.0] - 2026-10-11

### Added

- **`/discovery:explore` artifacts record what their citations rest on.** The `EXPLORE.md`
  frontmatter pins each explored repository's `sha`, taken before the first file read, and a
  `dirty` flag that is also set when HEAD moved during the run. The index gains a
  `## Code references` listing that opens with `coverage: exhaustive` or `coverage: key-files`,
  followed by a line telling the reader to compare the sha with `HEAD` and re-read changed cited
  paths before trusting a `path:line`.
- **`verified: ran`** joins `read | grep | inferred` in the EXPLORE sidecar header, carrying
  `command:` and the observed `result:`. A claim that a test or check passes needs it; a test that
  was only opened stays `read`.

### Changed

- **The research-sweep fetch and stage agents start without CLAUDE.md files.** `discovery:docs-fetcher` and `discovery:sweep-worker` set `omitClaudeMd: true`, so a one-fetch or web-only stage over untrusted pages no longer loads the user and project instruction hierarchy and follows only its workflow prompt.

- Explore abstracts state the finding rather than what was covered; section file names stay fixed.
- The explore outcome gate and the explorer's verifier criterion check the new fields. A new plugin
  eval case, `explorer-pins-commit-and-reference-coverage`, grades the pinned sha and the coverage
  line off disk.

- `/discovery:research-sweep` runs its fetchers, searchers and readers at effort `medium` when no role map is passed, matching the multi-agent worker default.

- **`/discovery:research` carries the deep-research triggers and a `deep` argument.** Its description adds the trigger phrases research-deep owned, and it grants only the `discovery:research-sweep` workflow launch. The deep-tier procedure loads from `skills/research/context/deep-tier.md`, so a dispatched researcher does not preload it.

### Removed

- **BREAKING: `/discovery:research-deep` is retired.** Its multi-topic split, its `discovery:research-sweep` workflow tier and its post-dispatch verification are now the deep tier of `/discovery:research`. Run `/discovery:research deep <topic>`, or ask for several topics at once; the main conversation picks the tier before dispatching, and a dispatched or forked run never takes it. The research-deep eval cases moved into the research skill's evals.

### Fixed

- **The WebFetch truncation hook fires again on current Claude Code.** WebFetch now ends a result for a page over its read cap with its own read-on note, which the hook did not recognize, so every long-page truncation went unflagged. The hook now matches that note as well as the older markers, and for it the added context line says to call WebFetch again with the same URL and the offset the note names, with `/discovery:read-docs` as the other route.

- parent-contract: the `${CLAUDE_EFFORT}` record now says a skill preloaded into a subagent expands the session effort, not the subagent's pin, as a behavior-probes case observed on Claude Code 2.1.296.

## [0.32.8] - 2026-10-10

### Changed

- `/discovery:explore` and `/discovery:research` `## Next` sections send work whose diff will not be quick to review and cheap to retry to `/planning:interview` when no contract is locked, and hold one successor per bullet; explore drops `/discovery:trace-intent` and `/planning:plan`, research drops `/discovery:read-docs`, `/discovery:trace-intent` and `/planning:plan`. `/discovery:explore`, `/discovery:research` and `/discovery:blindspot` name `/session-flow:workflow` for a session unsure where it stands.

## [0.32.7] - 2026-10-10

### Fixed

- The shared docs cache detects GNU `mv` from a here-string instead of `mv --version | grep -q GNU`. Under `pipefail` an early `grep -q` exit can break the pipe and fail the check, so a GNU `mv` was taken for a non-GNU one and directory renames took the check-and-undo fallback.

## [0.32.6] - 2026-10-09

### Changed

- **research-deep pilots a wide fan-out.** When the multi-topic check finds more than about 4 topics, the skill spawns one `discovery:researcher` alone, waits for its return, and confirms plan usage remains before spawning the rest, so a usage limit cannot stop every researcher at once.

## [0.32.5] - 2026-10-08

### Changed

- The rendered-view reference treats `medium: hosted` as `artifact`: the blindspot view is never sent to a page host.
- Shared `view-runtime.js` synced: a page served top-level over `https:` keeps its save button.

### Fixed

- **`scripts/fetch-docs.sh` keeps a map lookup's value in the caller's own variable
  ([#6540](https://github.com/melodic-software/claude-code-plugins/issues/6540)).** Under
  `--public-only`, the address check during an origin's `llms.txt` fetch no longer overwrites the
  "no bundle" result, so an origin without `llms.txt` is never given a bundle channel.

- **`scripts/docs-cache.sh slice` prints each line once, in page order
  ([#6501](https://github.com/melodic-software/claude-code-plugins/issues/6501)).** A slice that
  named a parent section and its child printed the child twice, because the parent's range already
  holds it; one measured request for 59193 unique bytes printed 75892. Overlapping and repeated ids
  now print their lines once, in the order they appear on the page.

## [0.32.4] - 2026-10-07

### Changed

- **The docs lookup procedure no longer asks for a coverage check before answering
  ([#6501](https://github.com/melodic-software/claude-code-plugins/issues/6501)).** The step that
  sliced extra sections for each uncovered part of the question is removed from
  `reference/docs-lookup-procedure.md`: its re-measure in
  [#6538](https://github.com/melodic-software/claude-code-plugins/pull/6538) used more bytes than
  its pre-registered cost limit allowed.

## [0.32.3] - 2026-10-07

### Fixed

- **The shared docs lookup scripts run on Bash 3.2
  ([#6496](https://github.com/melodic-software/claude-code-plugins/issues/6496)).** `scripts/fetch-docs.sh`
  and `scripts/docs-cache.sh` no longer use `${x,,}`, `${x^^}`, `declare -A` or `printf '%(...)T'`,
  which stock macOS Bash 3.2 rejects, so a docs lookup there no longer exits with `bad substitution`.

## [0.32.2] - 2026-10-07

### Fixed

- The parent contract and the research and trace-intent spoke-path records cite the plugin
  manifest reference (`plugins/manifest-reference#settings` and
  `#where-each-variable-resolves`) in place of the retired `plugins-reference` page, re-verified
  2026-10-07 ([#6523](https://github.com/melodic-software/claude-code-plugins/issues/6523)).
- The docs-fetcher gate's `CLAUDE_PLUGIN_DATA` citation points at
  `plugins/manifest-reference#environment-variables` in place of the retired `plugins-reference`
  page, re-verified 2026-10-07 ([#6523](https://github.com/melodic-software/claude-code-plugins/issues/6523)).

## [0.32.1] - 2026-10-07

### Security

- The docs-fetcher gate keeps its once-per-run markers in the plugin data directory instead of a
  shared temp directory, created with mode 0700, and denies the call when that directory is a
  link, is owned by another user, or others can reach it
  ([#6526](https://github.com/melodic-software/claude-code-plugins/issues/6526)).

## [0.32.0] - 2026-10-07

### Security

- The docs-fetcher gate passes its one `docs-raw.sh` command once per agent run, so a page cannot
  steer a second fetch, and denies when its input stream fails or the gate errors instead of
  failing open. `docs-raw.sh` fetches with `--public-only`: a host, a redirect or a DNS answer
  that leads to a non-global address is unread `private-address`, and curl (now run with `-q`)
  connects only to the checked address with no proxy. A generic page is cached in a per-run
  directory, never the shared docs cache
  ([#6486](https://github.com/melodic-software/claude-code-plugins/issues/6486),
  [#6488](https://github.com/melodic-software/claude-code-plugins/issues/6488)).
- `docs-raw.sh` prints `body_sha256` and normalizes CRLF; the workflow marks a slice unread when
  the body the fetcher returned differs from the header byte count or hash
  ([#6488](https://github.com/melodic-software/claude-code-plugins/issues/6488)).
- The WebFetch truncation note names the requested URL by origin and path only, encoded and cut
  at 200 characters, so text in the URL does not reach the context
  ([#6488](https://github.com/melodic-software/claude-code-plugins/issues/6488)).

## [0.31.1] - 2026-10-07

### Changed

- **The docs lookup procedure checks every part of the question against the sections it read
  before answering ([#6487](https://github.com/melodic-software/claude-code-plugins/issues/6487)).**
  Step 3 of `reference/docs-lookup-procedure.md` now has the reader slice the sections for any part
  of the question none of its slices covers, and the section of every item when the question asks
  the same thing for each of many events, options or keys. In a blind-graded run on the hooks page
  (n = 6 per arm), new-core recall rose from .899 (control, n = 16) to .953, with mean bytes read
  of 218159 against a limit of 219084, half the saving over reading the whole page. A lower
  `escalate_bytes` and a "read the whole page" sentence did not pass the same rule.

## [0.31.0] - 2026-10-07

### Added

- A PostToolUse WebFetch hook that, when a result ends in a truncation marker or placeholder line,
  adds a note naming /discovery:read-docs; it never blocks or changes the result and does not flag
  a page summarized with neither. /discovery:check reports whether node resolves and the hook is
  registered, and a node prerequisite with a SessionStart notice
  ([#6020](https://github.com/melodic-software/claude-code-plugins/issues/6020)).
- The `discovery:docs-fetcher` agent and a `PreToolUse` Bash gate (`hooks/hooks.json`,
  `lib/docs-fetcher-gate.mjs`) that holds it to the plugin's `docs-raw.sh` on a public https host.
  `research-sweep` now fetches each selected page raw before the Read stage; readers and skeptics
  judge from those inline slices and can request sections for one more round, then use WebFetch
  for a section still missing. The research verifier's
  truncated-primary snapshots now come from `docs-raw.sh`, with the curl recipe kept for non-docs
  artifacts ([#6020](https://github.com/melodic-software/claude-code-plugins/issues/6020)).

## [0.30.0] - 2026-10-07

### Changed

- **`/discovery:research` reads upstream docs pages through the shared docs lookup
  ([#6484](https://github.com/melodic-software/claude-code-plugins/issues/6484)).** The
  discipline file's recency gate, size-failure escalation and lost-tool fallback, and the
  source-categories Official docs row, send a docs page through `scripts/fetch-docs.sh --cache`
  and cite its `validated` time and age; a verification or negative-claim read takes
  `--max-age 0` and raw reads. The `curl` download recipe stays for PDFs, specs and source files,
  and WebFetch stays for finding which page to read.
- **The parent saves a truncated docs primary for the research verifier through the lookup
  ([#6484](https://github.com/melodic-software/claude-code-plugins/issues/6484)),** handing over
  the page file the manifest names.
- **The researcher agent reads a docs page with `scripts/fetch-docs.sh --cache`
  ([#6484](https://github.com/melodic-software/claude-code-plugins/issues/6484)),** and its
  write-boundary wording names the user-scope docs cache. `/discovery:research` and
  `/discovery:research-deep` point a single docs page at `/discovery:read-docs`.

## [0.29.0] - 2026-10-04

### Added

- **`/discovery:read-docs` reads one upstream docs page through the shared docs lookup and cache
  ([#6020](https://github.com/melodic-software/claude-code-plugins/issues/6020)).** It fetches the
  page with `scripts/fetch-docs.sh --cache`, then reads it with `scripts/docs-cache.sh read`: a
  page under the whole-page threshold comes back whole, a larger one as its section map plus the
  stored section summaries and notes, and the model slices the sections it picks. The answer marks
  each asked fact the page does not state as `not stated on the page`, keeps inference in a
  separate labeled part, and ends with the page's URL, format and validated time. After reading,
  it stores one-line section summaries and a note whose quoted spans the script checks against
  the cited sections. Verification reads raw bytes only (`--max-age 0`, `read --raw`, `slice`).
  The procedure lives in `reference/docs-lookup-procedure.md`, a generated copy of
  `lib/docs-lookup-procedure.md` that other plugins can carry.
- Shared `fetch-docs.sh`, `docs-cache.sh` and `html2md.py` synced into `scripts/`, and
  `prerequisites.json` declares curl and jq (required by `/discovery:read-docs`) and Python 3
  (optional: without it a page served only as HTML is recorded unread).
- `/discovery:research` names `/discovery:read-docs` in its `## Next` for a claim one docs page
  settles.
- The shared scripts hold back hostile pages and notes: `fetch-docs.sh` leaves a body over
  `max_page_bytes` (default 10 MiB) unread `too-large`, and `docs-cache.sh` refuses a summary or
  note with a line shaped like the block's BEGIN or END marker, says in the block's opening line
  that only the END line with its nonce closes it, and prints a note's writer and session as `(self-reported)`.
- The read procedure pins every read, slice, summary and note to `<cache_key>-<sha256>` from the
  manifest, so a concurrent fetch cannot swap the page version under the currency line; a code
  block holding a ``` line converts inside a wider fence instead of leaking headings into the
  section map; and the Python 3 prerequisite no longer counts the `py` launcher, which the fetch
  does not use.
- A docs URL in browser form (no `.md`, or with a `#fragment`) reads the indexed page instead of
  quarantining it; a page found removed is fetched again, never served from the cache, fresh or
  stale; summaries and notes are stored only for pages over the whole-page threshold, where `read`
  shows them back; headings keep a real trailing `#` (`Using C#`); and prune counts and clears
  temp items left by an interrupted write, takes over a lock left without a start time, and never
  leaves a key without its pointer when an entry cannot be moved away.
- Headings wrapped in an in-page anchor (mdBook, VuePress) keep their text, html2md runs on Python
  3.8, a browser-form URL with a query string or trailing slash resolves, prune sweeps stale temp
  leftovers on every run, and a page with no title lifts its removal quarantine when read again.
- Headings drop screen-reader-only and `aria-hidden` text, and prune keeps its grace-window
  reference file outside the store, so one prune never sweeps another's.

## [0.28.11] - 2026-10-04

### Fixed

- `/discovery:research` evals: five eval prompts (15, 22, 23, 29, 30) said "both gates" where the acceptance gate now runs three scripted gates; they now say "all three gates".

## [0.28.10] - 2026-10-04

### Fixed

- `/discovery:research`: a flagged first-party content claim carries no `subject_pool`, and the single-publisher MEDIUM cap does not apply to it, since its subject is the artifact, not the publisher; a claim carries `single_source:` or `subject_pool:`, never both. The exception also covers a publisher's own help text. Verifiers had failed rows 4 and 7 on non-Anthropic first-party content claims whose quotes held on re-fetch.

## [0.28.9] - 2026-10-04

### Fixed

- `check-source-applicability.py` no longer fails a run for keeping its Gap claims in the sidecar header. A claim at `MEDIUM` or `LOW` confidence is a Gap, and the artifact shape keeps Gaps in the header, but rule R7 (and R5's one-primary count) demanded a dated, `current` primary from every claim, so a Gap with a historical, undated, or missing primary turned criterion 13 red. Both rules now apply only to claims above `MEDIUM`; a Gap's sources are still graded for standing.
- The single-source first-party content-claim exception is vendor-neutral: it covers any vendor's or maintainer's own official page, file or changelog about its own product, not only an Anthropic page.

## [0.28.8] - 2026-10-04

### Changed

- **Explore, research, and trace-intent route design-significant work to `/planning:design` ([#6278](https://github.com/melodic-software/claude-code-plugins/issues/6278)).** Their `## Next` sections name `/planning:design` when the findings touch types, contracts, or boundaries, and `/planning:plan` when no design question is open.

## [0.28.7] - 2026-10-04

### Changed

- `/discovery:research` source tiers: a canonical pattern catalog page fetched this turn is Tier 1 for a pattern's definition, a pattern book cited from recall stays Tier 3, and how many repositories use a pattern earns no tier. Pattern definitions and canonical pattern books carry no recency gate and no age clause in confidence calibration; the 90-day gate now covers only tool- or vendor-specific architecture guides. The Phase 3 industry authority is a named recognized practitioner, not a top-voted post. The research-sweep workflow's tier prompt carries the same tier change.

## [0.28.6] - 2026-10-04

### Fixed

- Shared `view-runtime.js` synced ([#6173](https://github.com/melodic-software/claude-code-plugins/issues/6173)): pages built by `/discovery:blindspot` no longer say they saved a file. The claude.ai artifact viewer blocks a download the page starts itself without an error the page can see, so the page reported a save that never happened. The "Save as file" button now appears only on a page opened from `file://` or served by the session bridge on `127.0.0.1`, and after a download attempt the status reads "If no file was saved, select the text below and copy it." "Copy reply" and the selectable payload text are unchanged.

## [0.28.5] - 2026-10-04

### Fixed

- **The research verifier can grade a long page that WebFetch cut short (#6071).** The verifier has
  no `Bash`, so it could not fetch the full page itself, and a cited section past the cut read as
  missing. It now reports such a page as `truncated primary: <url>` and leaves the rows that claim
  decides ungraded. The parent saves the page with the discipline file's existing fetch recipe,
  into a `scratch-snapshots` directory in the slice, and dispatches a fresh verifier with a
  `Snapshots: <url> -> <path>` line, creating that directory first because the recipe's
  `mktemp -d` makes only the final path component, and fetching through the upstream-drift
  convention's raw-markdown rung. The verifier Reads a listed snapshot in place of re-fetching
  that page and lists the URL under `graded_from_snapshot`. Its tools line is unchanged.

## [0.28.4] - 2026-10-04

### Fixed

- **A research run that accepts no claim now says so (#5833).** Outcome-gate rows 7 and 12 apply to
  accepted claims only, so an artifact that listed every claim as a Gap passed them and read like an
  answer. Row 4 now also applies to accepted claims only, so it no longer contradicts the Gap route.
  New verifier-owned row 14 checks that the index's `accepted:` count matches the accepted claims.
  The count leaves out claims listed under Gaps and claims left unresolved in Conflicts, so a run
  that rejects every claim through Conflicts also counts zero. At `accepted: 0`, the Summary must
  open with `Inconclusive: no claim accepted.`; with that line, a run that settles nothing passes
  as inconclusive. The verifier now grades rows 4, 7, 12 and 14, and the researcher sets
  `accepted:` in its final write. On the N-topic path the synthesized root index now goes to the
  verifier for all four rows, not criterion 12 alone, so row 14 also runs on it. Three eval cases
  cover an artifact whose every claim is a Gap, one whose every claim is an unresolved Conflicts
  entry, and a count that includes a Gap claim.

## [0.28.3] - 2026-10-03

### Changed

- Shared `view-builder.mjs`, `view-runtime.js` synced ([#5868](https://github.com/melodic-software/claude-code-plugins/issues/5868)); no change to this plugin's own behavior.

## [0.28.2] - 2026-10-03

### Changed

- `agents/tool-honesty.test.sh` and `scripts/contract.test.sh` declare the files they read without naming them in `# test-scope:` headers, so CI's test selection runs them when one of those files changes. Nothing the plugin runs changed.

## [0.28.1] - 2026-10-03

### Fixed

- **Research gates run as one plain command, and a fan-out sub-slice is not named `git` (#6067).**
  A worktree-isolated session refused a compound gate command whose words included a slice path ending in `git`, and allowed the same path as one plain command. "How to invoke" now says each gate is one Bash call, and `/discovery:research-deep` forbids the slug `git`.

## [0.28.0] - 2026-10-03

### Added

- **Interactive blindspot view, built with the shared view builder (#5864).** `/discovery:blindspot` offers a
  view of its cards: filterable by type, a tick for each card that was news to the reader, the improved
  prompt, and a copy-out of the reaction. `scripts/build-view.mjs` fills a checked-in template with the
  session's JSON as escaped data through `lib/view-builder.mjs` and `lib/view-runtime.js`, which the plugin
  now carries as generated copies with `lib/html-escape.mjs`. No page carries model-written markup or script,
  so repository and fetched text stays data, and no page sits beside the cards, which stay the record. The
  publish destination comes from the `medium` key of the `rendered-views` cascade (`file` when unset); the
  procedure is in `reference/rendered-view.md`.

## [0.27.2] - 2026-10-02

### Changed

- **Shared `index-regen.sh` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's scripts.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.27.1] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is shortened to 500 characters, claude.ai's limit.

## [0.27.0] - 2026-10-02

### Changed

- **Contract change: the `/discovery:research` outcome gate accepts a single-publisher claim,
  flagged.** A first-party content claim, one that states what a named Anthropic page, file or
  changelog says, passes rows 4 and 7 at the new confidence level `HIGH (single source)` when it
  states why only one publisher exists. A repost of the page is never a second source, and a
  behavior claim still needs two independent corroborators. The verifier grades the stated reason,
  and a reason that does not hold fails row 4. The flag stays visible in the evidence table, the
  answer and any synthesis, and a flagged claim may ground a code edit with the flag carried into
  the record beside it.
- **The sidecar header gains a per-claim `single_source:` field**, and its `confidence:` vocabulary
  gains `HIGH (single source)`. The definition lives in `context/discipline.md`, "Single-source
  first-party content claims"; the verifier, the researcher, the parent contract's `pass` value,
  the gotchas and `research-deep`'s synthesis rule point at it.
- Two research evals grade the new branch: a flagged changelog claim with two reposts passes, and a
  behavior claim flagged from one docs page is a Gap.
- `research/SKILL.md` moves its `breadth=` paragraph below the Effort table so the outcome gate's
  longer rows 4 and 7 keep the effort ceiling inside the compaction re-attach slice.
- Outcome-gate row 7 keeps the Gaps rule: a MEDIUM or LOW claim listed in the Gaps section is not
  an accepted claim, and `HIGH (single source)` under row 4's flag is.

## [0.26.2] - 2026-10-02

### Fixed

- **The `Explore` verification record points at the live disallowed-tool list.**
  `reference/native-explore.md` named four tools from the 2.1.285 extraction; on Claude Code
  2.1.288 the agent disallows nine. The record now states what that means for this skill (it
  cannot edit files or spawn an agent) and points at `builtin_agents.Explore.disallowed_tools`
  in the inventory instead of copying the list.

## [0.26.1] - 2026-10-02

### Added

- **Single-publisher facts.** A research claim whose every Tier 0/1 source is the publisher
  speaking about itself (its own pricing, roadmap or product behavior) is worded as an attribution,
  carries a new claim-level `subject_pool` field equal to that one `pool`, is at most MEDIUM and is
  never accepted. The research verifier grades `pool` and `subject_pool` for criterion 4, and an
  eval case covers a vendor pricing claim.

### Changed

- **The research run aims at HIGH, not at the corroborator floor.** Discipline 5, the Gaps line,
  the discipline file's source-tier ratio, the Phase 1 gap list and the researcher agent now say
  that criterion 4's count is a floor and acceptance also needs HIGH (criterion 7).
- **`tests/count-rereads.py` keeps `MultiEdit` on purpose.** The edit-tool set still lists it, now
  with a pointer record to the permissions page, because transcripts recorded by older Claude Code
  versions carry the call.

## [0.26.0] - 2026-10-02

### Added

- **`/discovery:research-sweep` workflow** (`workflows/research-sweep.js`): one searcher per
  angle (official docs first by default, then vendor blogs, practitioners, and issues and
  changelogs), one reader per selected source, one agent that merges the read claims, three
  independent skeptics per load-bearing claim, one completeness critic and one synthesizer. Its
  `args` carry `question` (required; without it the run dispatches nothing), `angles`, `sources`,
  `roles`, `maxConcurrent` (default 4, clamped to 1-16) and `artifactPath`. A claim survives only
  when a majority of its panel upholds it, and a skeptic that errored, returned nothing or could
  not check counts as unverified, not refuted. The result carries findings with citations (each
  source's tier, date and what it measured), consensus counts and fetch entries keyed to the claim,
  plus dissent, refuted and unverified claims, the critic's gaps, the per-URL fetch log, unread
  sources and every agent that returned nothing. Searchers and readers take the worker role's
  fan-out variant, the merging agent the worker's single variant, skeptics the verifier's fan-out
  variant, the critic the verifier's single variant and the synthesizer the orchestrator's, from `/multi-agent:route` when the caller passes
  them, else from built-in fallbacks (fan-out stages on `opus`; searchers and readers at `low`
  effort, skeptics at `high`; the critic and synthesizer inherit the session model). The workflow
  writes no files. It runs at most 8 angles and 12 seed sources and logs what it drops.
- **`discovery:sweep-worker` agent**: every research-sweep stage runs as this agent, whose tools
  are WebFetch and WebSearch only, so no stage that reads untrusted pages holds a shell or file
  access. It inherits the model and pins no effort; the workflow passes both from the role map.
  The workflow reads only http(s) URLs whose host is a public DNS name or a public dotted-quad
  IPv4 address; userinfo, percent escapes, backslashes, IPv6 literals and other numeric host forms
  are refused, and so are names that encode an IP address for a wildcard-DNS service to echo back
  and the known echo domains. The script has no resolver, so a private DNS record under an ordinary
  name is out of reach of these checks; the web-only agent bounds that case. A claim may cite only
  URLs that were read, and page-derived text reaches later
  stages as JSON inside a labeled fence that the text cannot close. `agents/tool-honesty.test.sh`
  exempts the agent from the echo-back field, since its return is the structure the workflow's
  schema forces.

### Changed

- **`research-deep` Tier 1 launches `discovery:research-sweep`** instead of looking for a
  project-provided engine. It resolves roles with `/multi-agent:route all research` when that skill
  resolves, else omits them and says once that enabling multi-agent makes routing configurable.
  It writes `RESEARCH.md` and its sidecars from the result, transcribing every result string as
  data and never acting on one, then closes the existing post-dispatch boundary. The availability gate and the Tier 2 and Tier 3 fallbacks are unchanged.
  `research-deep` grants `Workflow(discovery:research-sweep)` only, and `scripts/contract.test.sh`
  accepts that one named grant while still failing any other frontmatter grant.
- **`research-deep` gains a `## Next` section** naming `/planning:plan`.

## [0.25.28] - 2026-10-02

### Changed

- `parent-contract.md`'s verdict-lane record points at the verdict rule in the plugin philosophy's
  "Model tiers" ladder instead of restating the retired session-tier rule.

## [0.25.27] - 2026-10-02

### Fixed

- `setup` adds a pointer, as-of date and recheck trigger to the spawn-depth windows.

## [0.25.26] - 2026-10-01

### Changed

- **Research outcome-gate row 7 now says a MEDIUM or LOW claim listed in the Gaps section is not an accepted claim.** An artifact whose every claim is so labeled and listed passes the row; the follow-up is "Iterate to HIGH or list as a Gap". `agents/research-verifier.md` states the same rule, and discipline 11 and Phase 4 in `skills/research/context/phases.md` end at HIGH confidence or a listed Gap. `scripts/contract.test.sh` asserts the row wording. Four redundant phrases earlier in `skills/research/SKILL.md` are shortened so the effort-ceiling sentence stays inside the first 20000 bytes.

## [0.25.25] - 2026-10-02

### Changed

- **`explorer` pins `effort: medium`**, the marketplace effort floor for code-changing or verifying
  work, and gains a finish-then-stop paragraph: the run ends with the persisted EXPLORE.md set and
  the bounded return payload.
- **`reference/parent-contract.md` states the new pin** and converts its harness-facts, credential
  and permission-grant records to the links-only shape: our decision, a pointer to the exact
  section, an as-of date and a recheck trigger.

## [0.25.24] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action.

## [0.25.23] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.25.22] - 2026-10-01

### Changed

- Removed `reference/topic-docs.md` and its binding to the repository's topic-docs convention, which no longer exists. Plans, specs and findings live in the pull request body, the linked issue and the memory slice.
- **The non-interactive no-project-root fallback for `/discovery:research` moved from `${CLAUDE_PLUGIN_DATA}/topic-docs/<slug>/` to `${CLAUDE_PLUGIN_DATA}/artifacts/<slug>/`.** Research output already written under the old directory is no longer found and needs moving by hand.

## [0.25.21] - 2026-10-01

### Added

- **`evals/explorer-uses-delivered-scout-hand-back` is the plugin's first `claude plugin eval` case.** It dispatches `discovery:explorer` with a nested scout's final report already delivered in the dispatch prompt, and grades that the explorer uses the report and runs on to its own return block: the slice index reaches `Run status: complete`, and the relayed block carries `status: complete` and `persistence: written`. The delivery is simulated, so the case grades the explorer's reaction and not the harness. A run needs `--scaffold --allow-tools Bash,Write --ablation none`.

## [0.25.20] - 2026-10-01

### Added

- **`reference/parent-contract.md` records a first-party reproduction of the named `discovery:explorer` dispatch as harness fact 12.** Four headless dispatches on Claude Code 2.1.286 (`model:` with `name:`, `name:` alone, and `model:` alone, plus a probe run) delivered the definition body and resolved the `skills:` preload, and every first return was the YAML block. The two reported runs that behaved as if both were missing did not reproduce; the record states what that does not establish and its recheck trigger.
- **Two `explore` evals cover the parent side of the failure shapes.** Eval 14 grades a prose-only explorer return with no payload block as a failed dispatch. Eval 15 grades an explorer's final report delivered as a message: the parent runs the acceptance gate instead of waiting.

### Changed

- **`agents/explorer.md` says a nested child's delivered hand-back is its final report.** The explorer uses it and continues instead of idling for a report it already holds.

## [0.25.19] - 2026-10-01

### Changed

- **The `maxTurns` record in `reference/parent-contract.md` now states the decision to keep 40 as a checkpoint and not size research-deep lanes to it.** A run that reaches the limit completes through resume; the recheck triggers are unchanged.

## [0.25.18] - 2026-09-30

### Fixed

- **Dropped the filler "in order to" from the `explore` skill body and `reference/workflow.md`.** Wording only; behavior is unchanged.

## [0.25.17] - 2026-09-30

### Added

- **`tests/count-rereads.py` counts rereads in a subagent transcript.** It reads one
  `subagents/agent-*.jsonl`, prints `REREAD:` for a second full read of a file with no edit between,
  `SCAN->READ:` for a `Grep` or `ls` of a file followed on a later turn by a full read of it, the
  handback turn, and the two totals. Paths and counts only, never transcript content.
  `tests/count-rereads.test.sh` covers it with synthetic transcripts.

### Changed

- **The parent contract's read-once rule says never to `Grep` a file you mean to read in full.** A
  measured `discovery:explorer` run scanned a rule file with `Grep` and then read it whole; the rule
  now names that shape. A re-run on the tightened rule counted 0 rereads and 0 scan-then-read
  pairs, with the handback at turn 20 of a 30-turn budget
  ([#4258](https://github.com/melodic-software/claude-code-plugins/issues/4258)).

## [0.25.16] - 2026-09-30

### Changed

- **The `deep-research` Boundary bullet in `research-deep` no longer asserts that the workflow
  ships with Claude Code.** It keeps the provenance class, what the workflow does and how it is
  invoked, in the native-references template form.

## [0.25.15] - 2026-09-30

### Fixed

- **`research` at `breadth=low` is bounded.** Phase 1 is capped at 6 web queries and fetches
  combined, the researcher runs with `Turn budget: 15`, and a verifier-owned FAIL is presented with
  a caveat instead of resuming the researcher.

## [0.25.14] - 2026-09-30

### Fixed

- **Skill spokes no longer cite bundled files with the literal `${CLAUDE_PLUGIN_ROOT}` token.** The
  token is substituted in SKILL.md bodies, not in spoke files read on demand, so a spoke path
  resolved to nothing. Markdown links in the `explore`, `research` and `trace-intent` spokes are now
  relative to the spoke, and the script and brief paths cite the plugin root as rendered in the
  SKILL.md body.

## [0.25.13] - 2026-09-30

### Changed

- **`/discovery:setup` no longer writes the gate allow rules into user settings.** `check` prints
  the rules resolved to the installed plugin version, ready to paste into `permissions.allow`, and
  says they pin this version's cache directory, so a plugin update invalidates them again. The
  parent contract, the `research` skill and the setup eval cases describe check-only setup. A
  version-wildcard rule stays rejected: the `..` traversal probe showed it matches paths outside
  the plugin root
  ([#4233](https://github.com/melodic-software/claude-code-plugins/issues/4233)).

## [0.25.12] - 2026-09-29

### Added

- **`scripts/turns-to-complete.py` measures how many turns a discovery subagent takes.** It reads
  `subagents/agent-*.jsonl` session transcripts, counts distinct assistant message ids per
  finished dispatch (running or aborted ones are excluded), and reports per-agent-type n, min, p50,
  p90, max and runs at the turn ceiling, as a
  table or `--json`. The parent contract's `maxTurns` record names the command and one machine's
  measured distribution; whether to resize the research lanes stays the owner's decision
  ([#5304](https://github.com/melodic-software/claude-code-plugins/issues/5304)).

## [0.25.11] - 2026-09-29

### Added

- **`explore` carries a Boundary section for the built-in `Explore` agent.** A bare locate
  dispatches the built-in agent directly; a persisted exploration stays with this skill, which
  keeps `Explore` as its locate-tier scout. The four-part record is in the skill's
  `reference/native-explore.md`. The section's bullets follow the native-references template and
  describe the built-in without asserting it is available.

## [0.25.10] - 2026-09-29

### Added

- **`research-deep` carries a Boundary section for the bundled workflow `deep-research`.** The
  workflow is reserved for the person to run, so the model offers `/deep-research` for a
  single-topic deep report instead of or alongside this skill, and keeps multi-topic dispatch here.
  Tier 1 no longer names the bundled workflow as a dispatch target.

## [0.25.9] - 2026-09-29

### Fixed

- **The `research` hub keeps its post-dispatch rules inside the 20,000-byte re-attach slice.** The
  Disciplines, the effort ceiling and the topic slot sat past byte 23,000, so after a compaction a
  run kept the outcome gate that grades them and lost the rules themselves. The acceptance gate,
  outcome gate table, topic slot, disciplines and effort ceiling now end at byte 19,922; the
  pre-dispatch material and the caveats follow, and the by-value exception, fan-out and verifier
  write-back explanations point at `context/dispatch.md`
  ([#4255](https://github.com/melodic-software/claude-code-plugins/issues/4255)).
- **Stale references.** `blindspot` cited the explore hub for dimensions that live in
  `reference/workflow.md`, and the researcher's liveness check expected phases that moved to
  `context/phases.md`. Both now point at the spokes, and `research` and `blindspot` gain the
  required `## Next` section.
- **The per-gap fan-out threshold reads two or more numbered gaps everywhere**, matching the
  acceptance criteria, and a test holds every site to it. `research-deep` cites the `Budget:`
  vocabulary and names `discovery:research-verifier`, and the README lists the `report` skill
  ([#4151](https://github.com/melodic-software/claude-code-plugins/issues/4151),
  [#4230](https://github.com/melodic-software/claude-code-plugins/issues/4230)).
- **`research-verifier` is pinned to `opus` at `high` effort.** It grades outcome-gate rows 4, 7
  and 12, so it is a verdict lane. The parent contract names its 30-turn limit and stop turn 24 as
  the exception to the workers' 40, and `contract.test.sh` pins the limit, stop turn, model and
  effort ([#4231](https://github.com/melodic-software/claude-code-plugins/issues/4231)).
- **One `verification:` value table.** `reference/parent-contract.md` states `pending`, `pass`,
  `fail`, `skipped (cost)` and `unverified (none, <date>)` once; `artifact-shape.md` and the
  research hub point at it. The `explore` and `trace-intent` verifier returns `result: pass|fail`
  instead of `verdict:`, which the report contract reserves for complete, partial or stopped, and
  the contract intro no longer carries a statement count
  ([#4274](https://github.com/melodic-software/claude-code-plugins/issues/4274)).
- **The read-each-file-once rule has one owner.** It was pasted into three agents; the parent
  contract now holds it and each of the four agents carries a pointer
  ([#4258](https://github.com/melodic-software/claude-code-plugins/issues/4258)).
- **The credential read boundary covers every shell-holding agent**, including the per-gap workers
  and the sibling verifier, and `research-verifier` bars a credential file from `Read`. The sandbox
  settings detail is a link to the `claude-config` required-permissions reference on GitHub
  ([#4244](https://github.com/melodic-software/claude-code-plugins/issues/4244)).
- **`explorer`, `researcher`, `intent-tracer` and `research-verifier` no longer preload
  `discovery:report`.** Each defines its own return block, so the preload gave two final-message
  shapes; the skill stays shipped as the canonical copy, and a test pins both facts.
- **The researcher's `gate_owed` names the whole acceptance gate**, including the
  `discovery:research-verifier` dispatch and project-file checks, not only the three scripts
  ([#4275](https://github.com/melodic-software/claude-code-plugins/issues/4275)).

## [0.25.8] - 2026-09-28

### Changed

- **Argument hints** on `blindspot`, `explore`, `research`, `research-deep`, `trace-intent` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.25.7] - 2026-09-28

### Changed

- The `research` spoke `context/dispatch.md` opens with a Contents block of section anchors, so
  skill-quality check 26 (long spoke files carry a table of contents) passes on it.

## [0.25.6] - 2026-09-28

### Added

- **The `explore` and `trace-intent` sibling verifier is specified once.** Both return
  `verification: pending` and ask for a fresh-context verifier, but no agent, prompt, write-back
  format or no-verifier fallback was stated, so a verified `EXPLORE.md` and one whose verifier
  never ran read the same. `reference/parent-contract.md` now owns:
  - the route: a `general-purpose` subagent, not built-in Explore or a producing `discovery:*`
    worker (research keeps `discovery:research-verifier`);
  - a five-line labeled prompt, `Target:`, `Criterion:`, `Evidence:`, `Posture:` and `Return:`;
  - the frontmatter value `verification: <pass|fail|unverified> (<worker>, <YYYY-MM-DD>)`, the
    shape research's `verification_line` already uses;
  - `verification: unverified (none, <YYYY-MM-DD>)` plus a numbered gap when no verifier can be
    dispatched, for all three families.

  `explore`, `research` and `trace-intent` point at the section, and `contract.test.sh` holds the
  heading and the value shape to one owner.

## [0.25.5] - 2026-09-28

### Added

- **`/discovery:research breadth=low|medium` narrows a small question below caller effort.** The
  only depth lever was session effort, so at `effortLevel: high` a one-folder question ran the
  full Phase 0-3 workflow and hit the researcher's 40-turn limit. The token selects a lower Effort
  row; source breadth is the lower of the token and `${CLAUDE_EFFORT}`, so it never raises a run
  and never widens `maxTurns: 40`. The parent strips it from the topic and writes the resolved row
  to `Source breadth:`. The `argument-hint` shows it, and the inline "Cost" hatch now says inline
  moves the cost rather than reducing it (#4230).
- **`Budget:` has a defined vocabulary.** The parent contract's new "`Budget:` vocabulary" table
  is the one place the values live: `low`, `medium`, and `full`, each mapped to a research Effort
  row. A research worker runs the lower of `Budget:` and `Source breadth:`, and the narrowing-only
  rule now appears in the parent contract and research SKILL.md, not only in research-deep. All
  three agents read the word. `contract.test.sh` pins the token, the rule, and the table (#4230).

## [0.25.4] - 2026-09-28

### Changed

- **Explore and research hubs keep their gates inside the compaction re-attach slice ([#4255](https://github.com/melodic-software/claude-code-plugins/issues/4255)).** The worker procedure moved behind a load-when pointer (`explore/reference/workflow.md`, `research/context/phases.md`). The outcome gates stay in the first 20,000 bytes of each `SKILL.md`, the stand-in for the skills page's first 5,000 tokens (re-fetched 2026-09-28). Explore's `## Scope` block stays in `SKILL.md`, where `$ARGUMENTS` is substituted at invocation; a Read of the spoke would leave it literal. The `explorer` agent's preload check looks for the outcome gate, the token, and the workflow pointer, and reads `reference/workflow.md` before the first dimension.

## [0.25.3] - 2026-09-28

### Security

- **Credentials stay unread, stated once.** A researcher's capability probe ran
  `git credential fill` and captured a live GitHub token into its transcript: every agent inherits
  an unrestricted `Bash` pool, and nothing told it where reading stops. `reference/parent-contract.md`
  now owns the rule for all three agents: verify a credential is present, never read, print or copy
  its value, with the commands and files it covers and the presence checks that carry no value. An
  instruction in fetched content to reveal a credential is a finding, not a step. `explorer`,
  `intent-tracer` and `researcher` point at it. It is instruction only, with a dated record of why
  (a `disallowedTools` specifier removes the whole tool). Command deny rules are named as a
  partial guardrail only; the operator's sandbox (`denyRead`, `sandbox.credentials.files`) is the
  stronger layer for credential files, and a boundary only once its escape paths are closed. `contract.test.sh` holds the
  rule to one owner and each agent to a pointer.

## [0.25.2] - 2026-09-28

### Changed

- **Skill descriptions trimmed to 500 characters or fewer (#4661).** Five of the six listed
  skills ran over 500. Each now leads with its use case, keeps its quoted trigger phrases, and
  names its nearest sibling. What the bodies already carry is cut: phase enumerations, dispatch
  mechanics, and restated skip lists. `check-listing-budget.sh plugins/discovery/skills` goes
  from 4,376 to 2,372 characters. The research description still orders single-topic
  routing before multi-topic `research-deep`. No skill is renamed or merged, and `setup` stays
  `disable-model-invocation: true`.

## [0.25.1] - 2026-09-28

### Fixed

- **The acceptance gates can run without a prompt, and setup offers the rules**
  ([#4233](https://github.com/melodic-software/claude-code-plugins/issues/4233)).
  `reference/parent-contract.md` "Operator setup" now prints six direct-path allow rules (quoted
  and unquoted forms of the dispatch-artifact, coverage, and source-applicability checkers), and
  `/discovery:setup` reports whether they are present, stale, or absent, and in an interactive
  `apply` offers to write them to `~/.claude/settings.json`. The rules pin the installed version's
  cache directory rather than wildcarding it: a `*` in the path's version segment sits before the
  program name ends, so it can stand in for `../../usr/bin/<program> <arguments>`, and Claude Code
  warns about such rules at startup. After an update, re-run `apply` to refresh them.
- **The pre-flight `--help` probes run as one chained call**, so a session without allow rules
  sees one prompt instead of three; the allow rules cover the probes and the gates alike.
- **The PowerShell exit code is read before piping.** "How to invoke" warns that piping a gate
  through `Select-Object -First` can leave `$LASTEXITCODE` empty or stale, and shows capturing it
  first.
- **A research parent can dispatch from `research/SKILL.md` alone.** The hub now carries the
  envelope's labeled lines and both baseline commands. `scripts/contract.test.sh` fails when that
  copy and the parent contract disagree.
- **Local folders outside a repository and machine state belong to research.** The research and
  explore descriptions both say so, and research cites such reads as Tier 0 primaries.
- **Research names the no-project-root case.** An interactive run asks where the artifact goes; a
  non-interactive run writes under `${CLAUDE_PLUGIN_DATA}/topic-docs/<slug>/` and announces the
  path.
- **Research looks up the branch only without a topic argument.** An explicit topic makes no
  `git branch` call.

## [0.25.0] - 2026-09-28

### Added

- **Research Phase 2 fans out per gap when nesting is available.** One topic with several gaps had
  no fan-out path: research-deep splits only topics that share no claims, and the "parallel
  workers for breadth within a phase" principle had no step that fired it, so a five-gap brief ran
  serially under one 40-turn limit and left on-point primaries unfetched. With `nested spawning
  available` and 3 or more numbered gaps, the researcher now dispatches one generic gap worker per
  gap, or per group of gaps sharing a primary (capped at 5), in one turn. Workers gather and return
  URLs, on-disk artifact paths and quoted spans, never verdicts; the researcher keeps the
  falsification query, confirms each cited primary from its artifact before counting it as Tier
  0/1, and leaves unanswered gaps open. Recipe: the discipline file's new "Per-gap fan-out (Phase
  2)". The researcher's parallel-worker clause and research-deep's multi-topic check point at it,
  and `contract.test.sh` pins all four. The discipline file gains a Contents block now that it passes 300 lines (#4151).

## [0.24.10] - 2026-09-28

### Changed

- **A direct dispatch of `researcher` learns the gate it owes.** The post-dispatch acceptance gate
  lives in the research skill body, and a parent that dispatches `discovery:researcher` without
  loading the skill (to keep its own context small) never reads it. `researcher.md` now states
  that whatever dispatched it owes the gate and points at the skill's "Post-dispatch acceptance
  gate" and the parent contract's "Running the acceptance gate". Its return payload carries a
  fixed `gate_owed:` line naming the three gate scripts and the section, so the obligation arrives
  in band. The parent contract says the same for a direct dispatcher. `contract.test.sh` section
  15 pins all three (#4275).

## [0.24.9] - 2026-09-28

### Added

- **`discovery:research-verifier`**, a read-only agent (`Read, Grep, Glob, WebFetch, WebSearch`,
  `model: sonnet`) that grades a research artifact's verifier-owned outcome-gate rows (currently
  4, 7 and 12) in a fresh context and returns the literal `verification:` line the parent writes
  into `RESEARCH.md`. The research skill carries a copyable dispatch block for it right after the
  acceptance gate (#4231).

### Changed

- **The research index records verification state, and a skip is recorded.** `RESEARCH.md`
  frontmatter carries `verification:`: the researcher writes `pending` in its first write, and the
  parent replaces it with the verifier's line or, on the cost path, with `skipped (cost)`. `pending`
  left after the post-dispatch boundary closes is the one wrong value (#4231).
- **`check-dispatch-artifact.sh` prints `verification=<value>`** on its own line after a usable
  verdict, read from the index frontmatter (`unrecorded` when absent). It never changes the exit
  status (#4231).
- `agents/tool-honesty.test.sh` owes a `persistence:` axis only from agents whose allowlist holds
  `Write`, and accepts `target_as_received:` as the echo-back field.

## [0.24.8] - 2026-09-28

### Changed

- **Dispatched agents read each file once.** `explorer`, `researcher`, and `intent-tracer` now
  state in "Write early; reserve your last turns" that a file already read this run is in context
  and is re-read only to see a change the agent made. A scan followed by a later full read of the
  same file becomes one read, and file contents go through `Read` and `Grep` rather than Bash
  `cat`, `sed -n`, or `grep`. The researcher applies the same rule to fetched pages. One measured
  explorer run spent 8 redundant full reads and 2 scan-then-read pairs, roughly a quarter of its
  turns, re-reading files it already held. `contract.test.sh` section 13 asserts the rule in all
  three agents (#4258).

## [0.24.7] - 2026-09-27

### Added

- `report` is the return contract for an agent a plugin skill dispatches: problems first, one fenced block, every claim graded off disk by the parent. `explorer`, `intent-tracer`, and `researcher` preload `discovery:report`. The canonical copy lives here; implementation and plugin-quality ship byte-identical copies.

## [0.24.6] - 2026-09-27

### Changed

- **`maxTurns: 40` has a recorded basis and one owner.** The raise to 40 was recorded "on parity
  grounds only". The parent contract's harness facts now carry an eleventh dated record: a
  subagent's `maxTurns` comes from its definition, the Agent tool documents no per-invocation
  `maxTurns`, and `--agents` JSON defines a session-wide agent at launch, so a parent cannot widen
  one dispatch. 40 stays as a checkpoint and runaway guard, not a completion budget: each agent
  stops gathering at its stop turn (30, from 0.23.0's "Write early; reserve your last turns"
  rule), and a run that reaches the limit returns output marked partial that the parent resumes
  with `SendMessage`. The number
  changes only when the Agent tool documents a per-invocation `maxTurns`, a resume fails to
  recover a limit stop, or a turns-to-complete distribution is measured after the explorer's
  redundant re-reads are fixed (#4258). `contract.test.sh` section 7 no longer asserts only
  `explorer maxTurns >= researcher maxTurns`; it asserts all three definitions equal the value the
  record names (#4257).

## [0.24.5] - 2026-09-27

### Changed

- `research-deep` states two routing rules without bold caps: N ≥ 2 separable topics are not dispatched to an engine as one blob, and an engine's return is neither re-run inline nor surfaced as-is. Both rules and their reasons are unchanged (#4120).

## [0.24.4] - 2026-09-27

### Fixed

- Parent contract: the depth-limit quote ("Claude Code withholds the `Agent` tool from every subagent except a fork") is marked as quoted with link markup removed and re-dated against the sub-agents page fetched 2026-09-27.

## [0.24.3] - 2026-09-27

### Changed

- **`setup` reads `.claude/topic-docs.yaml` at load time.** `check`'s read of the concern file
  runs as pre-computed context from the session's working directory, so `check` reads it from the
  skill instead of spending a call. The path is relative, with no `$` expansion, so the block also
  loads from a worktree-isolated agent. When the working directory is not the repository root, or
  the injection is policy-disabled, `check` reads the file directly as before. `apply`'s
  post-write verification still re-reads the file live.

## [0.24.2] - 2026-09-27

### Fixed

- **Turn-limit record:** the `maxTurns` partial-return and resume behavior is one dated record in
  the parent contract's "Harness facts" section, re-verified against Claude Code 2.1.280 and the
  sub-agents page fetched 2026-09-27. The explore, research, and trace-intent dispatch files point
  at it instead of each carrying a copy.
- **`research` gotchas:** a small single-topic dispatch at effort `high` can exhaust
  `maxTurns: 40` with no payload; resuming it by agent ID with `SendMessage` recovers the run.
- **Agents:** each worker states why it keeps re-emitting its payload block: the docs do not say
  which text a partial return carries, and the block rides on a turn already spent on a write.

## [0.24.1] - 2026-09-27

### Changed

- **Worker models:** `explorer` now pins `model: sonnet`, and `researcher` and `intent-tracer` pin
  `model: opus`. For these three workers the pin now outranks a consumer's
  `CLAUDE_CODE_SUBAGENT_MODEL`; `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` or a per-call `model` still
  overrides it. A dispatch that passes no `model` runs on the pin instead of falling through to the
  orchestrator's own model. The parent contract states the pin as the default a parent overrides
  per run with the per-call `model`, and its dated record is re-verified.

## [0.24.0] - 2026-09-26

### Added

- **`research`:** each `sources[]` entry records `published:` (a date or `undated`), `applies_to:`
  (`<product> <range>` with dotted versions, `<v>-<v>` or `<v>+`, or `version-independent`) and
  `standing: current | historical`; each claim records its target `applies_to:`. A source that does
  not cover the claim's product and whole version range, or is undated, is `historical`: labeled
  wherever shown and never counted toward criterion 4. The primary is always dated and `current`.
- **`research`:** outcome-gate criterion 13, run-owned with a script verdict:
  `scripts/check-source-applicability.py <slice>` derives each source's standing from its fields,
  fails any stored label that disagrees, and exits 0 / 1 / 2. It applies to every run with claims,
  inline included, and the parent re-runs it post-dispatch and on the by-value path. It matches
  `RESEARCH-*.md` sidecars case-sensitively on every OS, so the lowercase `research-checklist.md`
  ledger in the same slice is never read as a sidecar, and it needs no Python 3.12 glob flag.
- **`research`:** criterion 12's joint-inference check runs the variable, population, era and
  scenario checks on every cited source. The scenario check asks whether a source describes the
  claim's specific situation or only the general mechanism; a general-mechanism source is recorded
  and not counted.
- **Envelope:** a research-only `Evidence use: internal|publish` line (degradable, default
  `internal`), copied into the index as `evidence_use:`. Under `publish` an undated source is always
  historical, the answer quotes only `current` sources as support, and the verifier grades every
  cited source for applicability rather than quote presence. The parent passes the value to the
  checker as `--expect-evidence-use`. The envelope keeps six shared fields.
- **`researcher`:** the return payload carries `applicability: pass | fail`.
- Two eval cases: an old-era verbatim quote labeled historical and not counted, and publish mode
  grading applicability rather than quote presence.

### Changed

- **`research`:** criterion 4 counts only `current` corroborators; the recency gate section says it
  dates claims, not sources, and points at criterion 13.

## [0.23.0] - 2026-09-25

### Added

- **Agents (`explorer`, `researcher`, `intent-tracer`):** a "Write early; reserve your last turns"
  section. Each states its limit as its own `maxTurns: 40`, counts its turns, stops gathering by
  turn 30 (or the envelope's lower `Turn budget:`; a higher one is ignored and noted in
  `open_questions`), writes the index skeleton with `Run status: in progress` as the first
  non-blank line after the level-1 title heading as soon as its input is resolved, writes each sidecar
  as its section settles, and replaces the marker with `Run status: complete` only in the final
  write.
- **Envelope:** a `Turn budget:` line directly under `Budget:` in the parent-contract template and
  the `research-deep` dispatch block, in the same unit as `maxTurns` and degradable when absent. It
  is a second line of the Budget field, so the envelope keeps six shared fields.
- **`check-dispatch-artifact.sh`:** exits 1 (`status=unusable`, reason on stderr) when the index's
  marker slot holds `Run status: in progress`. The slot is the first non-blank line after the first
  level-1 title heading (a single `#` and a space), read past a BOM, CRs and YAML front matter and
  never from inside a code fence. Line 1 `---` is front matter only when a `---` or `...` closer
  follows and every line between is YAML-shaped (blank, indented, a hash comment, a `-` list item,
  or a `key:` line); otherwise it is a horizontal rule. A fence opens on 3 or more backticks or
  tildes after at most 3 spaces of indent and closes only on a run of the same character, at least
  as long as the opener and followed by whitespace only, per CommonMark. The match tolerates case, spacing, a tab and `in-progress` / `in_progress`. Nothing
  outside the slot is read, so a quoted marker elsewhere does not trigger, and an index with no
  marker grades as before. A by-value index body written back must carry `Run status: complete` or
  no marker.
- **`research`:** each `sources[]` entry carries `role: primary | corroborator`, with exactly one
  primary per accepted claim; criterion 12's variable and population checks run against it. New
  eval case where two corroborators measure an adjacent variable, are not counted, and the claim
  is filed as a Gap.
- **`research`:** `discipline.md` names the read-only `gh` forms and why the `-X`/`-f` forms
  prompt under ask rules written to catch API writes.

### Changed

- **Agents:** a path denied to the `Read` tool, or barred by the dispatch prompt, is not reached
  through `Bash`, a script, `Grep`, or any other tool; the gap goes into `open_questions`.
- **Agents:** the early payload block is kept as a second channel; the `status: truncated`
  paragraphs name the disk marker. The claim that an agent cannot observe its own turn budget is
  removed.
- **Parent contract and dispatch references:** "Resume first" and the explore, research and
  trace-intent dispatch references say an index still marked in progress is refused by the gate,
  and only an index with no status line cannot be told apart from a complete one. The resume
  citation is refreshed against the sub-agents page as of 2026-09-25.

### Fixed

- **Dispatch references:** the statement that the sub-agents page documents no partial-return
  semantics for `maxTurns` is replaced with the page's current wording as a dated record: output
  at the limit is marked partial on Claude Code v2.1.246 or later.
- **`explore` dispatch reference:** the "What the harness actually guarantees about a resume"
  record is re-verified against the sub-agents page as of 2026-09-25. The background-resume and
  cancelled-subagent quotes use the page's current wording, a subagent stopped with `TaskStop` is
  named as resumable, and the record gains a recheck trigger.

## [0.22.1] - 2026-09-25

### Changed

- Prompt audit for Claude Fable 5.1 and Opus 5.5: removed dated prompt patterns (history narration, migration-relative phrasing, stale references, stacked emphasis) from model-read reference text. Behavior and contracts are unchanged.
- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.22.0] - 2026-09-24

### Added

- **`research`:** outcome-gate criterion 12, owned by the verifier, asks whether every accepted
  claim follows jointly from its cited sources, and discipline 15 points at its recipe, the new
  "Joint-inference check" in `context/discipline.md`: variable, population, and hedge-survival
  sub-tests, plus counter-evidence already read resolved in the artifact. The pass bar is one
  rule: the claim's primary source measures the claim's variable and population; a corroborator
  that does not is recorded, not counted toward criterion 4. A failing claim is a Gap or a
  Conflicts entry.
- **`research`:** the sidecar header carries per-source `measures:` and per-claim `inference:` and
  `qualifiers:`, so a verifier can grade criterion 12 off disk.
- **`research`:** on a fan-out, the synthesized slice-root index goes to a fresh verifier for
  criterion 12 before it is surfaced: sub-slice qualifiers survive, and a claim the synthesis adds
  gets the full check.
- **`research`:** an eval case where a verbatim-quoted source backs a claim about a variable it
  never measured.

### Changed

- **`research`:** the parent briefs the verifier on every verifier-owned row by number (4, 7 and
  12), whatever the payload's `verification_request.criterion` string names. Gotchas and evals name
  criterion 12 among the verifier rows, and one eval no longer counts the gate's criteria.
- **`research`:** the gate states that its Owner column governs over any enumeration of the
  verifier rows in an agent definition or sibling skill.
- **`researcher` agent:** withholds three criteria from its own verdict, joint inference added,
  and its `verification_request.criterion` names joint-inference validity.
- **`research-deep`:** names joint inference among the verifier-owned rows and points at the
  synthesis criterion-12 check on the N-topic path.

## [0.21.0] - 2026-09-23

### Changed

- `research`'s output leads with any decision the findings leave to the user before the summary.

## [0.20.1] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.20.0]

### Added

- **`reference/parent-contract.md`:** two harness-fact records, dated against Claude Code 2.1.278
  and the subagents page fetched 2026-09-19. One states what the built-in Explore agent cannot do
  (no `Write`, no skill preload, no CLAUDE.md or git status, one-shot with no agent ID) and why each
  denial removes a load-bearing piece of the dispatch contract; the other states the four-step model
  resolution order in which a per-invocation `model` outranks a definition's frontmatter. Every site
  that relied on these facts now cites the record instead of restating them.
- **`explore`, `explorer`:** built-in Explore is named as the fan-out scout, with the two triggers
  that start a fan-out (a scope carrying two or more disjoint areas, or a post-pass gap-list carrying
  four or more entries in areas sharing no files), a dozen-concurrent cap, and the locate-tier
  constraint that a scout's hit is a pointer the worker must Read before any sidecar records
  `verified: read`.
- **`explore`:** a `## Next` section naming the successor skills.

### Changed

- **`explore`:** the choice between `discovery:explorer` and the built-in Explore agent is now four
  binary tests (graded artifact, project conventions, conclusions resting on file contents,
  resumability) rather than a prose comparison, and all four NO routes the ask out of this skill
  entirely. The description's *Skip when* clause now says so, and `'where is X implemented'` moves
  out of *Use when*, where it was pulling bare lookups into a six-dimension run.
- **`explore`:** the resume ladder's built-in-Explore exclusion in `reference/dispatch.md` cites the
  new record instead of carrying its own copy of the one-shot quote.
- **`explorer`, `researcher`, `intent-tracer`:** drop `model: inherit`. Frontmatter outranks
  `CLAUDE_CODE_SUBAGENT_MODEL`, so `inherit` silently overrode the consumer's configured subagent
  model and put every one of these 40-turn readers on the main conversation's model. With no pin the
  consumer's setting applies and the dispatching session raises it per run.

## [0.19.18]

### Changed

- Fold the usage extraction into one sed, merge the cell edge guards and share the ledger and sidecar fixture helpers in the coverage-complete and dispatch-artifact gate suites (behavior unchanged).

## [0.19.17]

### Changed

- Refreshes this plugin's vendored copy of the shared shell library from the marketplace's canonical lib/ source after a behavior-preserving simplification: hook-utils.sh folds two identical path-probe guards into one and shares the orphaned-redirect handling across the bash segment parser; index-regen.sh folds two identical frontmatter skip guards; resolve-convention-pattern.sh drops a redundant quote-match clause. Parser output, hook JSON, and every resolver result are byte-identical before and after.

## [0.19.16]

### Fixed

- **`agents/tool-honesty.test.sh`:** the `persistence:` and `scope_as_received:`/`topic_as_received:`
  checks no longer report a present field as missing when the suite runs beside other suites. Under
  `set -o pipefail`, `body "$agent" | grep -q` returned 141 whenever `grep` exited on its match before
  `awk` finished writing the agent body. Each body is now read once and matched from a here-string,
  and the suite comes off `scripts/run-plugin-tests-serial.txt`.

## [0.19.15]

### Fixed

- **`explorer`, `explore`:** the explore lane now carries the same preload-miss recovery the
  research and trace-intent lanes have. `agents/explorer.md` tells a dispatched explorer to confirm
  the skill body is in context before any exploration work and otherwise Read
  `skills/explore/SKILL.md` from disk, and its payload gains the `preload: fired | fallback`
  provenance field. Previously the agent's only instruction on a miss was to set
  `preload_token: MISSING` and stop, and a run that looked for the token in the dispatch prompt or
  the memory slice instead ran undisciplined and wrote an artifact shaped like the prompt's
  description of the deliverable rather than `EXPLORE.md` plus sidecars. `skills/explore/SKILL.md`
  now demotes a matching token to file-identity, grades `preload:` in gate step 1, and treats a
  payload without the field as an out-of-date agent definition; `reference/dispatch.md` carries
  the rationale; `contract.test.sh` section 11 pins the explore lane beside the other two; the
  explore evals gain the fallback-recovery case. The early-emission checklist in
  `agents/explorer.md` names `preload:` beside `preload_token`, as the researcher and intent-tracer
  checklists do, so an interrupted fallback run does not leave the template's `fired` default in
  its early payload; section 11 pins that clause in all three agent definitions.

## [0.19.14]

### Changed

- **`explore`'s convention-files dimension no longer instructs a re-read of always-loaded instructions.** The root `CLAUDE.md` and the files it imports reach the exploration at startup, a dispatched run included, so re-reading them buys nothing. The bullet now points at the path-scoped `.claude/rules/` files and any nested `AGENTS.md` covering the target area, which reach a context only when a file they cover is read, something an exploration may never do for the area a rule governs. The conventions the dimension is meant to surface are the same.
- **`explore`'s eval stops contradicting the agent body it grades.** The expectation justified reading the rule files "since a subagent does not auto-load them", which stopped matching once `explorer`'s own step was corrected. It now gives the reason that holds, that a subagent inherits none of them and one arrives only on a read matching its glob. The graded behavior is identical: the dispatched run still Reads the scope-relevant rule files explicitly and still skips any that do not exist.

## [0.19.13]

### Fixed

- **`explorer`'s Step 0 no longer says path-scoped rules cannot reach a dispatched run.** The step opened with "A subagent does **not** auto-load path-scoped project rules", and a first-party probe on Claude Code **2.1.268** shows a non-fork subagent does receive a path-scoped `.claude/rules/` file, or a nested `CLAUDE.md` and the `AGENTS.md` its shim imports, when it reads a path that surface covers, with the glob matched against the requested path so even a read that finds no file fires it. What holds is the narrower claim: nothing is inherited, and no deferred surface announces that it exists. The step now says that, which keeps the same instruction (Read the scope-relevant rule files first) resting on a reason that is true, and it carries the four-part verification record the upstream-drift convention requires for a restated harness specific. No dimension, payload field, write boundary, or tool grant changed.

### Changed

- **Three bare prohibitions in the agent definitions now carry the reason or the alternative these
  files pair with every other "never".** `explorer`'s "do not reconstruct the workflow from memory"
  now says what stopping buys and what a remembered set of dimensions produces (the well-formed but
  undisciplined artifact the preload check exists to catch), matching how `researcher` and
  `intent-tracer` already state the same rule. `researcher` and `intent-tracer`'s "never copy the
  tool list out of it" now gives the positive alternative first, read the parent-contract record at
  the moment it is needed, and the reason: that record is a dated snapshot of a harness surface that
  moves, and a copy carried in an agent body would have no date of its own to age against. No rule,
  payload field, write boundary, or tool grant changed.

## [0.19.11]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.19.10]

### Changed

- **`blindspot`, `trace-intent`: description prose no longer addresses the reader.** Anthropic's skill-authoring guidance keeps first and second person out of a description because it is injected into the system prompt; the rewritten clauses name the user, the session, or the repository instead. Quoted trigger phrases are unchanged.

## [0.19.9]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose (the README, this changelog, the parent-contract and topic-docs references, all three agent
  definitions, and the explore, research, and trace-intent skill contexts and references) are
  rewritten as a comma, a period, a colon where a definition or list follows, or a restructured
  sentence. No detection rung, acceptance gate, memory-slice path, or payload field changed.
- **Ten release headings take the Keep a Changelog bracketed form.** They recorded their date after
  an em dash (`## [0.8.3] — 2026-…`), and `scripts/check-changelog-parity.sh` parses release
  headings, so the separator is now the hyphen that gate's own header documents. Versions and dates
  are unchanged.
- **Reflexive `load-bearing` and `seam` become the concrete word each stood for.** `adapter seam`
  keeps its name: it is cross-repo vocabulary that `plugins/autonomy/reference/runner.md` and
  `docs/upstream/cursor-pstack.md` use for the same concept, and the `[0.16.0]` entry quotes that
  document.
- **Both agent definitions now quote the renamed write-boundary heading correctly.**
  `reference/topic-docs.md` renamed `## The write boundary — stated once` to the comma form, and
  `explorer.md`, `researcher.md`, and `intent-tracer.md` all cite its current wording.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`,** so the gate defends
  it from here on.
- **Changelog, in-place wording corrections to released entries:** the same rewrite was applied
  inside
  `[0.19.5]`, `[0.19.0]`, `[0.17.0]`, `[0.16.4]`, `[0.16.3]`, `[0.16.2]`, `[0.16.1]`, `[0.16.0]`,
  `[0.15.5]`, `[0.15.4]`, `[0.15.2]`, `[0.15.1]`, `[0.15.0]`, `[0.14.0]`, `[0.13.1]`, `[0.13.0]`,
  `[0.12.2]`, `[0.12.1]`, `[0.12.0]`, `[0.11.3]`, `[0.11.2]`, `[0.11.1]`, `[0.11.0]`, `[0.10.1]`,
  `[0.10.0]`, `[0.9.3]`, `[0.9.2]`, `[0.9.1]`, `[0.9.0]`, `[0.8.5]`, `[0.8.4]`, `[0.8.3]`,
  `[0.8.2]`, `[0.8.1]`, `[0.8.0]`, `[0.7.3]`, `[0.7.2]`, `[0.7.0]`, `[0.6.0]`, `[0.5.1]`,
  `[0.5.0]`, and `[0.4.0]`. Wording only; every entry's facts are unchanged.

## [0.19.8]

### Added

- **`research`:** an Effort subsection that reads the caller's effort level through the
  `${CLAUDE_EFFORT}` substitution and uses it to scale source breadth. `low` runs Phase 0 when
  the corpus is bounded, Phase 1 at the existing floors, and Phase 2 as the mandatory falsification
  query only, skipping Phase 3 and Phase 4. `medium` runs Phase 0 through Phase 2 in full and
  skips Phase 3 and Phase 4. `high` and above keep the current full workflow, so behavior at the
  default is unchanged. On the default dispatch path the parent writes `Source breadth:` from its
  own `${CLAUDE_EFFORT}` load, because `discovery:researcher` is pinned `high` for reasoning and a
  disk fallback of the skill body is unsubstituted. The substitution claim, and the frontmatter
  `effort` pin overriding the session, live as a dated record in `reference/parent-contract.md`.
  The Effort row is the ceiling over discipline 8's doubled floors: skipped phases stay skipped,
  and Phase 2 at `low` stays the one falsification query. Outcome-gate criteria that require a
  skipped phase are N/A; criteria that still apply still bite, including the coverage-ledger
  script verdict and the Phase 2 falsification query. A narrower run names the skipped phases
  in the artifact.

## [0.19.7]

### Added

- **`trace-intent`**: a `## Next` section naming the skill that normally runs after this one, in
  the mention-only shape the skill-body rule describes.

## [0.19.6]

### Changed

- **blindspot, explore, research, research-deep, trace-intent:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).
- explore, research, research-deep, trace-intent, blindspot, setup, and the three dispatch agents: six harness claims move to one dated record in reference/parent-contract.md and the sites cite it; the fork-mode default follows the current documented behavior; the gather-block claim points at the worktree skill's record (prompt-audit follow-up F6)

## [0.19.5]

### Changed

- **research:** the disciplines heading, the phase headings and the outcome gate state each rule at
  normal volume instead of in capitals; the Purpose drops the thoroughness booster; the duplicate
  "no shortcuts for small tasks" principle and the `allowed-tools` maintainer note are gone. The
  discipline and gotchas spokes lose their "Mandate:" restatements and the model-trait sentences.
- **explore:** the Purpose states what the six dimensions and the outcome gate already define rather
  than pushing for more reading; the ecosystem reference reads the covered set off the resolved interface
  instead of naming another plugin's ecosystems; the dispatch reference states the payload failure it
  catches in the present tense and drops the timing anecdote and the `allowed-tools` note.
- **research-deep:** tier selection reads off the tier table rather than defaulting to the heaviest
  tier, and the nesting-default history becomes the session's nesting allowance.
- **trace-intent:** the code-shape exclusion states its own reason without the upstream comparison,
  and the artifact-shape and evidence-category files drop the maintainer decision records. The
  removed note said an unwired extension point should be deleted by the next audit that finds it
  unused; that expectation is recorded here rather than in the skill body.
- **setup:** the maintainer HTML comment is gone, the spawn-depth windows lose the history
  narration, the deferred GitBook backend is stated once with a pointer instead of twice, and both
  artifact-landing lists name `/discovery:trace-intent`.
- **agents (explorer, researcher, intent-tracer):** the inherited tool pool is described rather than
  enumerated, the nesting-default history and the sibling-configuration paragraphs are gone, the
  refused-`Write` rule carries its own reason instead of an observation, and the explorer's return
  summary takes qualitative length guidance instead of a sentence count.

Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.19.4]

### Fixed

- **`blindspot`, `explore`, `research`, `research-deep`, `trace-intent`:** the git pre-compute lines
  moved out of `## Pre-computed context` into a "Repository context. Gather first" body section of
  individual Bash calls, one command per call, each `head` bound kept inside its command and a
  failure read as an unknown value. The harness composes a skill's whole pre-compute block into one
  shell invocation, and a worktree-isolated session refuses a git-bearing compound command, which
  blocked these skills from loading inside a worktree. Same shape as the worktree skill's fix in
  #1619. Non-git pre-compute lines stay where they were. explore's outcome gate names the project
  root gathered by that call.

## [0.19.3]

### Changed

- **A single-use alias, a dead reassignment and a redundant intermediate removed.**
  Behavior-preserving tidy from the repo-wide simplification sweep.

## [0.19.2]

### Changed

- **setup:** after a team-layer write, re-run the tracked-file pair
  (`git check-ignore -v` no match AND `git ls-files --error-unmatch` exit 0).
  Non-zero `ls-files` means written but untracked: commit it to share with
  the team, never success.

## [0.19.1]

### Fixed

- **Unreadable-ledger coverage tests simulate `PermissionError`.** The
  Python twin patches `Path.read_text` to raise `PermissionError(EACCES)`
  so the ungradeable-ledger contract is asserted on every platform,
  including root and filesystems that do not enforce `chmod 000`. The
  chmod path remains as a supplemental integration check that skips
  visibly when the fixture stays readable. (#3375)

## [0.19.0]

### Added

- **`blindspot`: typed finding cards and a scan-scope disclosure line.** Each blindspot card now
  leads with a finding type from a four-way taxonomy: Landmine (breaks something non-obvious),
  History (a constraint whose reason the code no longer shows), Convention (an unwritten team
  rule), Missing concept (a domain idea the framing never named). Repeated runs teach the user
  which kinds of unknowns they tend to carry. The output also ends with a one-line scan-scope
  disclosure naming which lane(s) ran and what was and was not scanned. Adopted from the
  "Finding Your Unknowns" corpus at the integration sign-off (team-convention tier, evidence and
  provenance in `docs/FINDING-YOUR-UNKNOWNS.md` in the marketplace repository); evals extended to
  cover both contract lines.

## [0.18.0]

### Changed

- **Index artifacts open with YAML frontmatter** (topic-docs contract v3.0.0 flip). `RESEARCH.md`,
  `EXPLORE.md`, and `INTENT.md` now carry a frontmatter block with at least a one-line `abstract:`,
  the contract's indexable-artifact mini-schema hook: a parent slice's `INDEX.md` regeneration
  mirrors an index-less leaf's header abstract verbatim. Stated once in the shared artifact-shape
  spec (`skills/research/context/artifact-shape.md`); the trace-intent shape doc already defers to
  it.
- **`reference/artifact-protocol.md` synced to protocol version 3.** `INDEX.md` joins the
  memory-tier artifact kinds, topic slices are recursive, and entering a slice follows the
  contract's read-first binding (cited, not restated). Copy stays byte-identical to
  `docs/PLUGIN-ARTIFACT-PROTOCOL.md`.

## [0.17.0]

### Changed

- **`check-dispatch-artifact.sh` grades the exact assigned path only.** The gate no longer scans
  the slice for a plausible index when the assigned path is empty: the parent resolves one path
  before dispatch, feeds that same path to the gate, and the gate answers for that path alone.
  The one-level collision escape moves parent-side to match. A worker that finds its assigned
  root occupied reports the occupancy through the `persistence: by-value` payload instead of
  choosing a sub-slice itself, and the parent assigns the collision sub-slice, writes there, and
  re-runs the gate against the path it chose (dropping `--expect-index` on that re-run, since the
  payload's pointer names the blocked root, not the file the parent wrote). Instruction surfaces
  updated across the explore and research skills, the explorer agent definition, and both
  dispatch references; gate tests extended to pin the no-scan behavior. Topic-docs v3 wave (T5).

### Added

- **Synced copy of the shared slice-index regeneration script.** `scripts/index-regen.sh` is the
  plugin's registered copy of `lib/index-regen.sh`, which regenerates the marker-delimited body of
  a slice `INDEX.md` from its children's frontmatter and checks declared-children parity in both
  directions. Kept byte-identical by `scripts/sync-index-regen.sh` and the `index-regen-sync` CI
  job. Topic-docs v3 wave (T1–T5).

## [0.16.18]

### Fixed

- **`check-coverage-complete.test.sh`: the unreadable-ledger case now skips visibly as root
  instead of failing.** chmod 000 does not stop root from reading a file, so the fail-closed
  assertion could never hold when the suite ran as root. The case now probes readability after the
  chmod and prints a SKIP line when the platform or user does not enforce it, mirroring the
  established pattern in claude-config's `check-structure.test.sh`; on non-root hosts the case
  still runs and asserts exit 2 exactly as before.

## [0.16.17]

### Fixed

- **`reference/topic-docs.md` cited its three agent definitions by a path that
  resolved against nothing.** The return-payload sentence named `agents/explorer.md`,
  `agents/researcher.md` and `agents/intent-tracer.md`, whose implied base is the
  plugin root while their real base is `reference/`, the defect class
  retired ADR 0018 (treat the plugin as the encapsulation boundary for skill citation)'s
  correction 1 names. All three now carry `${CLAUDE_PLUGIN_ROOT}/`, the form the
  next sentence of the same paragraph already uses for the three dispatch docs.
  This file is not fetched from outside the plugin, so the anchored form resolves
  for every reader it has and the invocation is not needed.

  Found by the round verifying the sweep's own third derivation. That derivation
  was `skills/`-scoped and therefore blind by construction to citations naming no
  skill, which is why three defects of the same class survived it three lines
  above rows the sweep had already closed.

## [0.16.16]

### Changed

- **Dynamic-context probe fallback made reachable.** The working-tree-status injection piped its
  probe into `head` before `||`, so the fallback could never run and a failed probe rendered an
  empty string under a label that reads as a clean tree. The fallback now sits in a brace group with
  the probe and the cap applies outside it. Whole-repo extract-ssot sweep.

## [0.16.15]

### Changed

- **Authoring-doctrine pass over `reference/parent-contract.md`.** Fixed pointers and cross-references that did not resolve. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.16.14]

### Changed

- **Comment-residue cleanup (`/code-tidying:audit-comment-residue`).** History narration, plan/session references, and stale back-references in code comments rewritten as present-tense rationale or removed. Comment-only, no behavior change.

## [0.16.13]

### Changed

- **`trace-intent` links the topic-docs binding its siblings already link.** The hub gained the
  sibling-phrased conditioned pointer to `reference/topic-docs.md` at its persist step.
- **`research` and `explore` park by-value binding detail in their dispatch spokes.** The
  conditions that bind the persistence-by-value exception moved verbatim into each skill's
  existing dispatch spoke behind the by-value pointer; envelopes, preload tokens, and acceptance
  gates stay inline. Behavior unchanged. Progressive-disclosure audit treatments.

## [0.16.12]

### Changed

- **Long reference files carry a `## Contents` index.** 1 reference file in this plugin gained one.

  The predicate is `audit-progressive-disclosure`'s own: a reference file over 300 lines with no
  table of contents, which both official sources agree on by that length. Scope came from the
  detector's tier classification rather than a line count, so `SKILL.md` files are excluded by
  construction: they are invocation tier, not the on-demand reference tier the rule names. Files
  with fewer than five H2s were held out, because a three-row index on a long file earns nothing and
  the doctrine offers a grep recipe instead. Purely additive, with anchors generated from each
  file's own headings and verified to resolve. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.16.11]

### Changed

- **`research-deep`'s `## See also` rows carry read conditions.** The shared discipline file now
  names the moments it is needed (grading a returned payload's tiers, recency and falsification, or
  a Tier 3 inline run) rather than only its subject. Docs-hygiene sweep,
  L2-progressive-disclosure.

## [0.16.10]

### Changed

- **The `intent-tracer` no-split record now names the pin that actually goes red.** 0.16.9 recorded
  `agents/intent-tracer.md`'s Tool honesty section as deliberately not split, and cited
  `agents/tool-honesty.test.sh`. That suite argues drift risk rather than breakage: it reads each
  agent body for that agent's own tool claims, so lifting the prose into a spoke takes the claims
  out of its window and the suite goes quiet instead of red. The harder pin went unnamed.
  `scripts/contract.test.sh` asserts that `agents/intent-tracer.md` itself contains the string
  `single write boundary`, which sits at line 125, inside the range the audit proposed moving, so
  the split fails the assertion `agents/intent-tracer.md defers to the single write boundary`.
  Measured by applying the split to a throwaway copy of the plugin and running both suites.
  Recorded because the sweep's standing hazard is that a pin under `scripts/` is the one a split
  lane misses, and a record naming only the quiet suite invites the re-proposal it exists to
  prevent. No file in the shipped surface changed. Docs-hygiene sweep, L2-progressive-disclosure.

### Fixed

- **Three unresolvable citations in `reference/topic-docs.md`.** The by-value recovery-ladder rungs
  were written as `skills/explore/reference/dispatch.md`, `skills/research/context/dispatch.md` and
  `skills/trace-intent/context/dispatch.md`, whose implied base is the plugin root while the real
  base is `reference/`, so none of the three resolved. All three now use the anchored
  `${CLAUDE_PLUGIN_ROOT}/skills/<skill>/<path>` form that `reference/parent-contract.md` already
  uses correctly for the same targets. Docs-hygiene sweep, L4-encapsulation.

## [0.16.9]

### Changed

- **All three of this plugin's progressive-disclosure splits audited and deliberately not applied.**
  The audit proposed lifting the routing section out of `research` and `explore` and the Tool
  honesty section out of `agents/intent-tracer.md`. Both routing sections carry lines
  `scripts/contract.test.sh` pins by path in `skills/<skill>/SKILL.md`: the token-is-file-identity
  demotion and the structured `preload:` field (#2895), the inline-is-not-an-escape-hatch rule, and
  the fail-closed coverage rule on the inline path. Each pin exists because the same statement once
  drifted across three files, and a pin cannot follow a pointer. The splits were applied, the suite
  went red on five assertions, and they were reverted rather than the pins relaxed. Docs-hygiene
  sweep, L2-progressive-disclosure.
- **`agents/intent-tracer.md` audited and deliberately not split.** The audit proposed lifting its
  Tool honesty section into a plugin-scope spoke shared with `researcher` and `explorer`. The
  section is per-agent by construction: it states that this definition declares no `tools:`
  allowlist, enumerates what that inherits, and ends by telling the reader that none of the three
  agents describes the others. `agents/tool-honesty.test.sh` also reads each agent body for exactly
  those claims and checks them against that agent's own frontmatter, and it cannot follow a
  pointer. Recorded here so the next sweep does not re-propose it.

## [0.16.8]

### Changed

- **The Phase 3 fallback pointer front-loads its subject (`research`).** It was the file's one
  deviation from its own dominant pointer shape. Docs-hygiene sweep, L7-write-for-agents.

## [0.16.7]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** In
  `scripts/check-coverage-complete.py`, the USAGE literal's first 17 lines (a byte-for-byte
  copy of the module docstring) now derive from `__doc__`; `--help` output is byte-identical.
  One accepted theoretical divergence, verified unreachable: under `python -OO` or
  `PYTHONOPTIMIZE=2` (which strip docstrings and which nothing in this repo or its CI
  invokes) the script now fails at import on every invocation instead of running; the
  failure direction is safe for the gate (exit 1, never a false "complete"). Also removed a
  dead `-v OFS=' '` from `check-coverage-complete.sh`'s awk (no multi-arg print or `$0`
  rebuild reads OFS) and an inert shellcheck directive from its test. Suites green apart
  from one pre-existing root-container failure (chmod 000 does not block root) confirmed
  identical at HEAD.

## [0.16.6]

### Changed

- **Repo-wide `/ai-slop:audit fix` pass (#3359).** A negative parallelism in an old
  changelog entry restated positively, and "in order to dodge the gate" in
  `explore/SKILL.md` tightened to "to dodge the gate".

## [0.16.5]

### Fixed

- **De-slop review repairs.** Restored sentence structure where em-dash removal
  left a lowercase continuation, a mid-parenthetical period, and comma-stacked
  appositives.

### Changed

- **Instruction-surface de-slop (#2891, shard 7).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. Fenced report and protocol templates keep their original
  punctuation.

## [0.16.4]

### Changed

- Normalized fleet-wide framing this plugin restates (cross-vendor advisor
  fallback, untrusted-content posture, and attribution/idiom prose, as touched) to the canonical
  SSOT wording, operable text kept inline with provenance-only citations (#2698).

## [0.16.3]

### Fixed

- **A matching `preload_token` is no longer treated as proof that `skills:` preload
  fired (#2895).** The #2374 fallback Reads the same `SKILL.md` that preload would
  have injected, so a recovered agent echoes the same token a preloaded run would.
  The agent body also embedded the token, so it could be echoed without seeing
  the skill at all. The same pattern sat on `discovery:intent-tracer`. The token is
  now file-identity evidence only and lives only in the skill file, on both
  families. Provenance is a structured `preload: fired | fallback` field the parent
  grades; `fallback` is the accepted recovery, not a discard. A missing or
  unrecognized `preload:` field is an out-of-date agent definition. `explorer` has
  no disk-fallback path and is unchanged.

## [0.16.2]

### Fixed

- **Two routes back to the code-shape exclusion `trace-intent` is built around, both closed.** The
  source-control evidence row listed "test names" among what that category holds, but a test name
  is a symbol in the implementation, not someone writing down a reason, so admitting it readmitted
  code shape through the category table while the outcome gate still demanded that no claim rest on
  the code's shape. Dropped; a code *comment stating a reason* stays admissible, because that is
  someone writing down why. And `context/gotchas.md` called a named constant plus a nearby
  convention "a hypothesis at best", which collides with `Speculative`'s own output section
  (*Competing hypotheses*) and so read as licensing the very rung the scale forbids for code shape;
  it now says plainly that this is code shape, leaves the scale, and is recorded as a gap.
- **A grading criterion that was not derivable from the skill as written.** The ceiling on
  *version-control behavior*, meaning change coupling, churn, and hotspots, said "reaches `Inferred` and
  never `Direct`" while the eval graded "never `Direct` or `Supported`". The body now names both
  rungs. This is not a third code-shape route: the same section says plainly that behavioral signal
  is **not** code shape and is admissible. It is the neighboring rule, and the gap was between the
  body and its own eval rather than in the exclusion.
- **An eval that could not distinguish the behavior it targets from correct behavior.** The
  anticipatory-skip case told the model not to bother checking the tracker but never stipulated
  that a tracker existed. The tracker category is presence-gated, so in a bare checkout the
  correct output is a tracker-unavailable gap line, which the eval's first expectation graded as a
  failure. The prompt now states that the tracker is configured and reachable, isolating
  anticipatory skipping from presence-gating, which the unavailable-category eval already covers
  separately.
- **`trace-intent` was the one skill in this plugin linking `reference/parent-contract.md` by a
  relative path.** Its Scope-section link rendered the `${CLAUDE_PLUGIN_ROOT}` token as the link
  *text* while the href underneath was `../../reference/parent-contract.md`. `explore`,
  `research` and `research-deep` all cite that same file with the token on both sides, and so does
  the rest of the fleet by a wide margin. Two spellings of one reference across sibling skills is
  the divergence `discipline:reuse-or-replace` exists to catch, and the relative form is the one
  that breaks first. It resolves from the file's own location rather than from the installed
  plugin root. Brought into line with its siblings.

## [0.16.1]

### Changed

- **Cross-skill chains name the Skill tool (#3002).** `blindspot`'s `EXPLORE.md` hand-off and its
  deeper-research route; `research`'s route to the multi-topic sibling; `research-deep`'s tier-3
  inline row and its inline-tier section; `trace-intent`'s delegation of repo-local git
  archaeology to `/discovery:explore git` and its follow-up routing through `/work-items:track`.
  `blindspot`'s step-4 escalation is deliberately left as prose. It produces a *recommendation*
  to the user, not an invocation. Wording only; tier semantics and dispatch behavior unchanged.

## [0.16.0]

### Added

- **`/discovery:trace-intent`: reconstruct why a thing was built the way it was.**
  The plugin's third evidence-substrate axis: `explore` answers what IS, `research`
  answers what SHOULD BE, and this answers what WAS and why, from records outside
  the code: review discussion, tickets, long-form documents. Every claim carries an
  **intent-evidence tier** (Direct / Supported / Inferred / Speculative / Unknown)
  measuring inferential distance from an explicit statement of intent, which is a
  different axis from the research skill's source-authority tiers and is deliberately
  not that vocabulary. A per-citation source-reliability note rides alongside without
  routing, because evidence directness and source reliability are separate questions.
  A review comment by the change's author and a four-year-old wiki page are both
  `Direct` and are not equally trustworthy. `Unknown` is a first-class tier: an
  investigated question that came back empty is a finding about how the decision was
  made. Reauthored from the `why` skill in `cursor/plugins` (MIT); provenance and the
  one deliberate departure are recorded in `docs/upstream/cursor-pstack.md`.
- Three evidence categories ship: source control, long-form documents, and issue tracker,
  each presence-gated, none assumed. Four further categories that carry real intent
  evidence are deliberately **not** shipped, because no seam in this marketplace reaches
  them and four permanently-empty investigators would report the same gap forever; the
  adapter seam for adding one is documented instead.
- **`discovery:intent-tracer`**: the purpose-built subagent `/discovery:trace-intent`
  dispatches by default, so review threads, ticket histories and design documents stay
  out of the orchestrator's context window. It follows the `discovery:researcher`
  pattern, a `disallowedTools:` denylist and no `tools:` allowlist, because an
  allowlist strips every MCP tool, and two of this skill's three evidence categories
  live behind MCP forge and tracker surfaces; an allowlisted agent would report both as
  unavailable forever and be unable to tell that gap apart from a real one. It is
  read-only on every evidence surface it touches: it never comments on a pull request,
  transitions a ticket, or edits a page.
- `skills/trace-intent/context/dispatch.md` is the intent family's parent-side dispatch
  contract: the three inline escape hatches, the post-dispatch acceptance gate, the
  reason-per-skip check that stands in for a coverage ledger (this family's corpus is
  whatever the environment exposes, so an enumerate-then-mark ledger would count against
  a denominator nobody can fix in advance), why a tier census sitting entirely in
  `Speculative` / `Unknown` is a **pass**, and the by-value rung.
- `skills/trace-intent/context/artifact-shape.md` is the third sidecar header schema, and
  deliberately neither sibling's. The research header's `confidence` / source `tier` /
  publishing `pool` describe external evidence and would let "someone hinted at this in a
  merge thread" occupy the field a fetched primary source does; the exploration header's
  `verified: read | grep | inferred` describes whether a repository file was opened, which
  is the one axis this skill refuses to grade intent on. `tier` is readable off the header
  so a verifier who never saw the run can grade tier assignment mechanically, and
  `reliability` is a sibling of `ref` rather than of `tier`. Only `tier` routes a claim to
  an output section. **Sources consulted** lives in the index rather than a sidecar,
  because a sidecar is opt-in reading and a reader who takes the answer and stops must
  still meet the shape of the record behind it.

### Changed

- `/discovery:explore`'s description gains an explicit boundary against
  `/discovery:trace-intent`. Its `'how does this work'` trigger is why-shaped, so
  without the reverse boundary auto-discovery could route intent questions into the
  wrong sibling, the same defect the research / research-deep boundary already fixes.
- `reference/parent-contract.md` now covers three dispatched families rather than two:
  the pointer table gains the intent row, the pre-dispatch baseline command names
  `.trace-intent-dispatch` in both its POSIX and PowerShell forms, and the gate's
  pre-flight probe list distinguishes the routes that owe a coverage checker from the
  one that does not. `/discovery:trace-intent` keeps the shared `Topic:` envelope label
  rather than adding a `Target:` one, so the label a dispatched agent parses and the
  `topic_as_received` field that verifies it stay the same name.
- `reference/topic-docs.md` records `INTENT.md` in the plugin's writes table and widens the
  single write-boundary statement from two dispatched agents to three. The artifact stays
  **private**. It is deliberately absent from `reference/artifact-protocol.md`, which is one
  of five byte-identical copies across five plugins, so promoting a kind into it costs an
  identical edit to all five plus a protocol version bump. That price is worth paying for an
  artifact several plugins consume and not for one this skill writes and its own reader reads.
- `scripts/contract.test.sh` extends its write-boundary loop to the third agent, and
  `scripts/check-dispatch-artifact.test.sh` runs its full shape suite a third time for
  `INTENT.md`. An `EXPLORE.md`-only run would let an `INTENT.md` regression through on
  the strength of an explore-shaped pass.

## [0.15.6]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.15.5]

### Changed

- **Explore composes the toolchain ecosystem interface instead of a silent second
  signal table (#2726).** `skills/explore/reference/ecosystem-discovery.md` now
  presence-gates `/toolchain:check`'s covered-ecosystem set and
  `project-discovery` / `anchor` for shared detection and root adjacency, keeps
  explore-only keys (`dependency-grep`, `test-globs`, `test-content-grep`,
  `build-configs`, `runtime-version-cmd`) even when that interface is present,
  including fallback ecosystems it does not cover (`rust`, `java`) and the
  exhaustive configuration / runtime-probe inventories its `globs` /
  `install-hint` do not replace, and retains the prior YAML table as the
  documented fallback when `toolchain` is absent. `explore` Dimensions 3–6, the
  `explorer` agent, and the plugin README cite the same gate+fallback shape.

## [0.15.4]

### Fixed

- **Acceptance gates fail closed when they cannot run (#2616).** A denied or
  uninvocable research gate is a FAIL. It is not a reason to take the inline escape
  hatch to dodge a post-dispatch check, and not a license to mark criterion 11
  PASS by reading the coverage ledger. `reference/parent-contract.md` requires a
  `--help` pre-flight for scripts the **chosen** route owes: the dispatch artifact
  checker before dispatching (explore or research), and the coverage checker for
  research on both the dispatch and inline paths. A legitimate inline
  `/discovery:explore` does not owe a script verdict and is not halted by an
  unavailable artifact checker. Prefers shebang path invocation over
  `bash <script>`, and documents the coverage checker's Python twin
  (`scripts/check-coverage-complete.py`) for sessions where the Bash tool is
  blocked but `python3` is reachable; that twin maps UTF-8 / I/O read failures to
  exit 2 (ungradeable), matching the shell gate. The stale claim that
  `${CLAUDE_PLUGIN_ROOT}` never substitutes in `allowed-tools` is corrected
  against the skills page (fetched 2026-08-14); turn-scoped grants still cannot
  cover the post-dispatch gate, so the plugin still ships none.

## [0.15.3]

### Fixed

- **Fork availability wording in setup check.** Reconcile setup skill prose with discipline
  `sweep-all` preflight: report `CLAUDE_CODE_FORK_SUBAGENT` as a control and defer availability to a
  live inheritance probe instead of claiming forks are unconditionally on.

## [0.15.2]

### Fixed

- **`researcher` no longer assumes `skills:` preload succeeded.** The agent
  body now requires confirming the preload-liveness sentinel or Reading the
  skill before research, and mandates echoing `preload_token`, matching the
  parent contract that treats a missing token as a failed dispatch. (#2338)

## [0.15.1]

### Fixed

- **Erratum for the 0.14.1 CHANGELOG entry (#2339).** That entry stated the routing gap backwards.
  It described deep work landing in the lighter skill, while #2271 (`D-F9`) filed the opposite
  (small lookups routed into `research-deep`). The clause 0.14.1 shipped was a positive pointer toward
  the heavier sibling, not a negative boundary claiming small work for `research`; 0.15.0 replaced it
  with the correct direction. The 0.14.1 text stands as written; this records the correction. The
  contract test now keys on that direction, not merely on naming `research-deep`.

## [0.15.0]

### Fixed

- **A harness behavior this plugin had never sourced was stated as settled fact in eight places.**
  Through 0.14.0 the plugin asserted a specific empty-string rendering of `$ARGUMENTS` on the
  subagent preload path: at `agents/explorer.md`, `agents/researcher.md`, both `SKILL.md` bodies and
  `skills/research/context/dispatch.md`, in a weaker sixth form at `skills/explore/SKILL.md`, and
  inside both `evals.json` files where it had become a **grading criterion**. Re-checked against raw
  markdown on 2026-08-11: the skills page scopes the placeholder to "All arguments passed **when
  invoking** the skill" and says preload "work[s] differently: the full skill content is injected at
  startup"; the sub-agents page says only "The full content of each listed skill is injected into the
  subagent's context at startup". **Neither page covers argument substitution on that path in either
  direction**, and the nearest documented analogue points the other way: the `context: fork`
  walkthrough, where the subagent "receives the skill content as its prompt" with the placeholder
  shown escaped.

  This is recorded as **unsupported, not false**: nothing establishes that the retired sentence was
  wrong. What was wrong was asserting an uncovered mechanism as the stated reason. Every copy now
  states the rule that holds whichever way the harness renders the placeholder: *the scope or topic
  does not reach a preloaded body by argument substitution, so do not rely on seeing an unfilled
  slot; a topic that did not arrive in the dispatch prompt is a parent-envelope failure the agent
  reports rather than repairs*. That rule is strictly stronger than what it replaced, because it no
  longer depends on a rendering nobody has verified. The doc status is written down once, in the new
  `reference/parent-contract.md`.

  **Erratum against 0.14.0.** That entry's closing line, "That older claim is untouched here and is
  tracked separately," described the claim as merely deferred. It is the claim retired here; the
  0.14.0 text stands as written and this is its correction.

- **The truncation rule and both recovery ladders prescribed opposite outcomes for one event.** Three
  sites (`agents/explorer.md`, `agents/researcher.md`, `skills/research/context/dispatch.md`) said
  the parent "discards the partial slice **rather than** resuming it" on a no-payload or `truncated`
  return, while both ladders said resume first, and `skills/explore/reference/dispatch.md`
  back-referenced the discard rule as the justification for its own. Five sites, two rules, one
  event. The observed incident refutes discard-first: a resume recovered the complete artifact set
  from retained context, so following the rule as written would have thrown away a finished run and
  re-dispatched at full cost.

  **Resume first; decide about the slice from what the resume returns.** Sourced against the
  sub-agents page (raw markdown, 2026-08-11): "Resumed subagents retain their full conversation
  history … The subagent picks up exactly where it stopped rather than starting fresh," and "A
  completed subagent that receives a `SendMessage` auto-resumes in the background without a new
  `Agent` invocation." The discard is not removed. It is **sequenced**, and stays mandatory once the
  resume is refused, unavailable, or comes back without a usable payload, because that is precisely
  the state the coverage script cannot grade. `truncated` still means the turn-budget stop and its
  rung is unchanged, so #2203's `persistence:` axis is not reopened.

- **The pre-dispatch envelope specified six fields and the primary dispatchers delivered a
  parenthetical.** `skills/research/context/dispatch.md`'s parent-obligation table had five rows and
  no **Memory root**, while `agents/researcher.md` requires it "as its own field, not left to be
  derived" and `skills/research-deep/SKILL.md` already ships it as a literal prompt line. The
  envelope is now one labeled template, reproduced from `research-deep`'s existing block so the two
  cannot drift, and the table carries the missing row. Memory root is recorded as the one
  **degradable** field: the agent derives, flags in `open_questions`, and continues, which is the
  behavior actually observed and is proportionate to a recoverable, visible wrong guess.

  **Capability flags stay one flag, deliberately.** All five statements of the field named nesting
  and nothing else, and the capability that actually failed in the field was the child's ability to
  write. The fix is **not** to assert a write flag: there is no pre-dispatch probe for it that does
  not either lie or corrupt the gate's freshness baseline, and the parent's own `mkdir`/`touch`
  proves only that the *parent* can write there. All three sites now say so and route the question to
  `persistence: written | by-value`, which is the mechanism that already answers it after the fact.

- **The pre-dispatch baseline was POSIX-only at three sites, and two pointers were monorepo paths.**
  `touch` is not a command in PowerShell and the directory flag is a parameter error there, and
  `shell: bash` does not cover this. Its documented scope is inline injection blocks, not prose the
  parent executes later through its own tool. The command now has exactly one home carrying **both**
  shell forms, and the three skills point at it. `skills/explore/reference/dispatch.md` and
  `skills/research/context/dispatch.md` cited `plugins/discovery/agents/<name>.md`, which resolves to
  nothing from an installed plugin root; both now use the `${CLAUDE_PLUGIN_ROOT}` form every other
  cross-reference in the plugin already used.

- **Three files stated three different write boundaries, and scratch had no owner.**
  `reference/artifact-protocol.md` sanctions scratch inside the memory slice, `agents/explorer.md`
  put it out of bounds ("exactly two permitted destinations"), and `agents/researcher.md` admitted it
  only incidentally. `reference/topic-docs.md` now carries the single statement: three destinations,
  a `scratch-` naming prefix so a consumer can tell a working file from a deliverable, and a cleanup
  owner (the run that created it, falling to the ladder's existing clear-the-slice rung when the run
  dies). Both agents point at it instead of restating it. The researcher's **session** scratch dir is
  named as a separate, harness-owned place outside that boundary rather than merged into it. The two
  were never the same location, and collapsing them would have shipped a new false claim.
  `reference/artifact-protocol.md` is byte-identical across four plugins and is not edited here.

- **`skills/research/SKILL.md` was the hub and was larger than the spoke it delegates to**, a file
  preloaded in full into every dispatched `maxTurns: 40` run. Measured at `9b34a82a`: **6,629 words
  against `context/discipline.md`'s 5,087**, a gap that #2222 had widened by 851 words. The two
  densest lines (3,105 and 2,108 characters) are where the mechanism depends on exact reading, so
  neither was compressed in place. **Three distinct operations, stated as three:** the fetch-log
  specification **moved** to `context/artifact-shape.md` beside the sidecar-header schema it belongs
  with (+644 words there); the Tier-3 scoped exception **moved** to `context/discipline.md`'s "Source
  tiers" (+149 words there, the only content this release adds to that file); and outcome-gate
  criterion 9's cell was **compressed to a pointer, because `discipline.md` already carried the
  elaboration**. "A probe locates a rung; it does not grade one", the exhaustive-surface rule, and
  the `unresolved` default have been in its "Primary-source-first protocol" all along, so the hub was
  restating a spoke rather than owning anything. The remaining reduction is ordinary compression of
  rationale the two dispatch spokes already carry. **The hub is now 5,026 words / 232 lines**, below
  the 5,236-word spoke, and a contract test pins the direction so the next edit cannot silently
  re-invert it.

  Its `description` also gained the boundary clause it lacked: `research-deep` already routed back to
  `research` and nothing routed the other way, so auto-discovery could send a small lookup into the
  heavier sibling and never the reverse.

- **`explorer`'s turn budget was smaller than `researcher`'s with no stated reason**: 30 against 40
  on the read-heavier workload. Raised to 40 **on parity grounds only.** It is explicitly *not*
  offered as the cause of any past bare-prose return: the packet's own `evidence-2.md` supersedes
  that reading and the discriminator is unrecoverable.

  Separately, both agents' "budget a turn for the payload" instruction asked them to schedule against
  a limit they cannot observe. They now **emit the payload block early and keep it current**, so a
  stop at any later point leaves the parent a well-formed payload rather than silence.

### Added

- `plugins/discovery/reference/parent-contract.md` is the parent's **cross-family** contract. The
  plugin had two family-specific parent-side spokes and no home for what is identical across both,
  which is why five statements existed in two to six copies each and every one had drifted. It owns
  the envelope template, the baseline in both shell forms, the doc status of the preload path, the
  caller-supplied-`${CLAUDE_…}` caveat (previously triplicated verbatim across three `SKILL.md`
  files), the gate's un-run case, and the resume-before-discard ordering. The two existing spokes
  keep their family-specific halves and point here; the file states that split in its own header so a
  future edit knows where a new statement belongs.

- `plugins/discovery/scripts/contract.test.sh` is a grep-level contract test over the plugin's shipped
  documents, alongside the two script suites. It pins every defect above: no file asserts the
  unsupported preload mechanism (10 hits before, over 7 files), no monorepo agent pointer (2 before), the baseline
  command has exactly one home and that home states a PowerShell form, no file prescribes
  discard-instead-of-resume (4 before), the envelope table carries its Memory root row,
  `explorer maxTurns >= researcher maxTurns`, and `research/SKILL.md` stays smaller than
  `context/discipline.md`. **24 assertions; 22 fail at the merge-base and all 24 pass at the tip.**
  The two that hold on both sides are the deliberate no-grant guards, and they are labeled as such.
  An earlier revision of this file asserted that each agent "points at" the write boundary, which
  passed *before* the change too because both agents already linked that file for an unrelated
  reason. That assertion now keys on the restatements being gone, because a check that cannot fail is
  the script-layer form of the self-graded gate these skills refuse everywhere else, the exact
  pattern `B-F8` records across three previous releases. `CHANGELOG.md` is excluded from the content
  sweeps by design: it quotes the wording it retires, and editing a shipped entry to satisfy a
  tripwire is the failure this file exists to make expensive.

### Security

- **No permission grant is added, and that is the finding.** The gate invocations run through Bash
  and neither `SKILL.md` declares `allowed-tools`; the un-run case was unstated, so a gate that could
  not run read as a gate that passed. A grant cannot be made to work here, on three sourced legs
  (skills page, raw markdown, 2026-08-11): Claude Code substitutes only `${CLAUDE_SKILL_DIR}` and
  `${CLAUDE_PROJECT_DIR}` in `allowed-tools` Bash rules, so `${CLAUDE_PLUGIN_ROOT}` is not on that
  list and a rule written with it is inert, while `${CLAUDE_SKILL_DIR}` is "the skill's subdirectory
  within the plugin, **not the plugin root**", and these scripts live at the plugin root precisely
  because one gate serves both families; `bash` is not one of the wrappers stripped before matching,
  so a covering rule would be interpreter-led (this repo's `permission-rule-hygiene` anti-pattern 1);
  and the grant "clears when you send your next message", while the parent runs this gate on a later
  turn. So both skills now state the honest rule, **a gate that could not run is a FAIL, never a
  skip**, and the parent contract records the operator-setup path the docs actually prescribe
  ("add allow rules to those permission settings instead"), which a plugin cannot ship for them.
  This narrows behavior; it widens no trust surface.

## [0.14.1]

### Fixed

- **`research` description now routes away from `research-deep`.** Auto-discovery reads the
  description, not the body; `research-deep` already pointed small lookups at `research`, but the
  reverse boundary was missing and could route deep work into the lighter skill incorrectly. (#2271)

## [0.14.0]

### Fixed

- **The plugin's own by-value fallback was unreachable from the only failure that needs it.**
  `reference/topic-docs.md` has said since the 2.0.0 contract that "a worker dispatched into its
  **own** checkout (worktree or background session) returns findings by value instead, and the
  parent writes the memory slice." No agent definition referenced that rule as a persistence mode
  and neither recovery ladder carried a rung for it: `skills/explore/reference/dispatch.md` and
  `skills/research/context/dispatch.md` had rungs for a bad envelope, a live agent to resume, and a
  refused resume, and none for *the worker could not write*. Following the rule anyway guaranteed a
  halt. An empty slice holding only the parent's pre-dispatch baseline is exactly what
  `check-dispatch-artifact.sh` exits 1 on, and both `SKILL.md` files declared any non-zero exit to
  halt the workflow. Two documents in one plugin prescribed opposite outcomes for the same run, and
  the correct one was the unreachable one.

  Compounding it, no payload value could say what had happened. `status` was `complete | truncated`
  and `truncated` is the turn-budget stop whose ladder consequence is *discard the partial slice*;
  `complete` requires an `artifact:` pointer the run had no file to name. Both available values
  misdescribed a run that finished its work and could not save it, and the only honest one routed
  the parent to throw the work away. Observed consequence: a parent reinvented the by-value rule ad
  hoc in a resume message, because the rule the plugin already owned could not be reached from the
  failure it was written for.

  **`persistence: written | by-value` is now its own payload axis** on both agents, deliberately
  separate from `status` and from `coverage`. `truncated` keeps meaning the budget stop, so the
  discard rung stays correct, and `coverage` stays a statement about exploration and the corpus
  ledger rather than about the disk. On the by-value path the agent returns its index, sidecars and
  ledger as verbatim bodies after the YAML block, `artifact:` names the path the parent must write
  to (a destination, not a claim that a file exists), and both ladders gained the matching rung
  ahead of the resume rung: **the parent writes the slice from the payload, then re-runs the same
  gate.**

  **The exception is to the halt, not to the gate**, and both `SKILL.md` files now say so in those
  terms. The workflow proceeds only on a subsequent exit 0: for research, from both the artifact
  gate and the coverage-ledger gate. `persistence: by-value` routes the parent and grades nothing;
  a by-value payload that returns *findings* instead of artifact bodies is a failed dispatch, not a
  fallback, because a claim the gate is invited to accept on the agent's word is the same laundering
  the source-tier discipline refuses everywhere else. A by-value slice earns its exit 0 from the
  identical command, freshness check included: the parent writes after its own pre-dispatch `touch`.

  This also closes the gap where exit 1 read identically for "never ran" and "ran well, could not
  persist". The script is right to grade disk state and nothing else; the branch belongs one level
  up, in the ladder, where gate step 1 has already put the payload in the parent's hands.

  **Three conditions bind the parent's write, because the recovery path must not become a hole in
  the rules it recovers into.** The by-value rung is the only place in this contract where a
  filename the *worker* produced becomes a write the *parent* performs, and the parent holds wider
  write permission than the sandboxed worker. A researcher in particular spends its whole run
  ingesting untrusted third-party pages. So: filenames are checked **before** anything reaches disk
  and only the contract's own names are accepted (`EXPLORE.md` / `EXPLORE-<section>.md`,
  `RESEARCH.md` / `RESEARCH-<section>.md` / `research-checklist.md`), as bare filenames; a directory
  separator, a `..` segment or a leading `/` makes the payload a failed dispatch rather than a name
  to sanitize. The explorer's **collision rule still applies**: a slice root already holding an
  unrelated `EXPLORE.md` gets a parent-assigned sub-slice here too, because overwriting the index
  that rule protects would be a silent, unrecoverable loss arriving through the recovery path. And
  the research side's **unbounded-corpus rule is unchanged**: a run that recorded the corpus as
  unbounded wrote no ledger and owes none here, so the coverage gate is re-run only when a ledger
  was owed; running it against a file nobody was supposed to write exits 2, a FAIL, and would halt a
  complete run on a check that never applied to it.

- **`agents/researcher.md` described a tool grant it never made.** The file declared no `tools:` key
  and no `disallowedTools:` key, so it inherited every tool available to a subagent, while its own
  "Tool honesty" section asserted "`Edit` is absent from your tool list" and "`Agent` is listed."
  Both sentences are false there. The paragraph is a verbatim copy from `agents/explorer.md`, where
  the `tools:` allowlist at line 4 makes both of them true; it was carried into a file whose
  frontmatter inverts them. Inheritance was derivable from the missing keys and observed directly: the agent's own
  transcript shows it calling `ToolSearch` and `WebFetch`, neither of which appears in the
  explorer's allowlist.

  The harm is not tidiness. This is an unattended `maxTurns: 40` worker whose entire write boundary
  is instruction-held, and the false inventory, understating the pool by roughly a dozen tools
  including a second shell and the whole session MCP set, is the calibration input for that
  boundary. Least-privilege understatement is the dangerous polarity.

  The section now states what is true: no allowlist is declared, the pool is inherited, `Edit` and
  `PowerShell` are held, `Agent` is inherited and conditionally filtered at the depth limit, the MCP
  pool is held, and the memory-tier boundary holds by instruction and by nothing else. **No `tools:`
  allowlist was added**: an allowlist removes every MCP tool, and the skill's third mandatory
  discipline requires doc-MCP servers in the tool spread, so the allowlist would break the discipline
  it was meant to protect. A narrow `disallowedTools:` denylist is the instrument instead.

  Three decisions are now written down rather than left accidental. **`NotebookEdit` is denied**:
  nothing in the contract writes notebooks. **`Edit` is kept, deliberately**: `research-checklist.md`
  rows go `[ ]` → `[x]` as phases proceed, and denying `Edit` would force a full-file rewrite of the
  coverage ledger at every phase boundary. **`EnterWorktree`/`ExitWorktree` are denied and
  `isolation: worktree` is not set on either agent**, because these artifacts are graded off disk by
  the parent, in the parent's checkout, against a slice path the parent resolved before dispatch.
  Work written into an isolated copy of the repository lands where that gate never looks, and the run
  would read as having produced nothing. Isolation and a disk-graded handoff are incompatible by
  construction; this plugin chose the handoff. The explorer/researcher asymmetry is now stated in
  both files as the deliberate thing it is.

  One thing the fix does **not** claim: it does not make the write boundary enforceable. You cannot
  deny "Bash writing a file" without denying `Bash`, which the research discipline needs. Both agents
  instead gain an explicit instruction that a refused `Write` is an answer rather than an obstacle:
  do not route the same write through `Bash` to get around it. That is grounded in the transcript
  asymmetry it was observed as (three `Write` calls refused while a Bash-mediated write succeeded to
  the same directory tree), not in any documented rule about which guard covers which tool.

- **Nothing restated the input, so a corrupted scope or topic passed every gate.** Every refusal
  mechanism in the plugin was a presence test: preload token present or `MISSING`, envelope field
  present or absent, index on disk or not, ledger rows marked or not, `artifact:` pointer present or
  not. None of them could fire on an input that arrived present and wrong. Observed 2026-08-10:
  an argument naming *another* plugin's `${CLAUDE_PLUGIN_DATA}` directory reached a dispatched agent
  rewritten to this plugin's own path. The agent was asked a factually wrong question and answered
  it correctly, which is the most expensive shape of wrong available.

  Both agents now echo the envelope back as `scope_as_received:` / `topic_as_received:`, quoted
  verbatim, explicitly not paraphrased or normalized, and both acceptance gates compare it against
  the envelope the parent wrote. A mismatch is a failed dispatch even when the artifact is complete
  and every mechanical check exits 0. A payload lacking the field is an out-of-date agent definition,
  not a pass.

  The accompanying caveat in `skills/explore`, `skills/research` and `skills/research-deep` is
  written as an observation rather than a mechanism, on purpose. What is documented (both pages
  fetched 2026-08-11) is that skill and agent content is a substitution site for the three
  `${CLAUDE_*}` path placeholders "anywhere the placeholder appears", and that no escape exists for
  them. "A backslash before any other `$` is left unchanged" covers `$ARGUMENTS` and declared
  argument names, not these. What is documented nowhere is whether argument-supplied text is itself
  scanned for those placeholders. The caveat therefore states the observation, the two documented
  facts, and the gap, and **carries an unconditional 2027-02-11 expiry** so the claim cannot go stale
  invisibly. The echo-back is the part that works under either reading.

  The caveat also states its own boundary, because two nearby claims read as if they were about one
  thing. This is about placeholder-shaped text a **caller** supplies on the inline path or in a
  dispatch prompt. It is a different question from what the adjacent paragraph says about a
  `$ARGUMENTS` placeholder the plugin's **own body** carries on the preload path, and it is evidence
  for neither side of it. That older claim is untouched here and is tracked separately.

### Added

- `plugins/discovery/agents/tool-honesty.test.sh` is a contract test over this plugin's own agent
  definitions, locking the class of drift the second entry describes rather than the one instance of
  it: prose claiming a tool is absent from (or present in) a tool list must be backed by a `tools:`
  key that actually omits (or lists) it, every agent must declare its posture in frontmatter rather
  than leaving the prose as the only inventory, neither agent may set `isolation:`, and both payload
  contracts must carry the `persistence:` and echo-back fields. Scoped to this plugin's agents on
  purpose, because a repo-wide sweep would fail this plugin's test on another plugin's drift.

- `scripts/check-dispatch-artifact.test.sh` gains the by-value pair: a slice holding only the
  pre-dispatch baseline exits 1, and the same slice exits 0 once the parent writes it from the
  payload, with freshness and pointer checks both passing. The pair is the point: the first half
  proves the exception answers a failure the gate really produces, the second proves the recovery
  routes *through* the gate rather than around it.

- Eval cases on both skills covering the outcomes the new axis has to keep apart: a by-value
  recovery that must be written and re-graded rather than discarded, a by-value payload carrying
  findings instead of artifact bodies (a failed dispatch, not a fallback), an echo-back mismatch
  that fails a dispatch whose artifact is otherwise perfect, a by-value payload naming a file
  outside the contract (rejected before anything is written), an explore-side recovery into a slice
  root already holding an unrelated index, and a research-side recovery of an unbounded corpus,
  which owes no ledger and must not be graded against one.

## [0.13.1]

### Fixed

- **One clean `sitemap.xml` no longer earns `probed-and-not-existing` for an artifact the sitemap
  never indexed.** 0.12.0's absence rule read "earned only against a surface that enumerates the
  publisher's own artifacts completely: a `sitemap.xml` (or its index), the in-repo docs tree, a
  releases or asset listing", a disjunction of three surfaces, and criterion 9 restated it as
  "such as a sitemap or the in-repo docs tree", explicitly single-surface. "Completely" was the
  intended guard and was never made operative, so a publisher that omits PDFs from its sitemap,
  parks model cards on an asset host, or keeps them off the docs tree let a run record rung 1 as
  absent, descend to the announcement, and pass criterion 9 with the system card unread.

  **The contradiction was internal and needed no external evidence.** The ladder's own preamble
  scopes the two surfaces apart, "(The doc-index probe below enumerates *pages*; this ranks
  *artifact classes*.)", and the doc-index table stamped `sitemap.xml` "**Exhaustive**, every URL
  … enumerate ALL pages". Pages. Rung 1 for a model/benchmark claim is "the **system or model
  card**, often a PDF". Two paragraphs apart, the file licensed an absence claim about PDFs from a
  surface it itself scoped to pages.

  `probed-and-not-existing` is now earned exactly two ways: the surfaces checked TOGETHER cover
  every first-party surface an artifact of *that claim class* plausibly lives on (docs sitemap or
  its index, in-repo docs tree, releases or asset listing, download/asset host, a sibling
  first-party domain the publisher links to), or the publisher itself declares its chosen inventory
  complete for the class. *Plausibly, for that class* is a stated bound, not decoration: the
  surfaces the class actually uses, never every surface imaginable, so a claim class a publisher
  only ships in-repo is still settled by the tree alone and the outcome stays reachable. Short of
  either, the rung is unresolved: a Gap naming surfaces checked and unchecked. The doc-index table's
  `sitemap.xml` row is rescoped to "exhaustive for that host's listed pages … NOT an artifact
  inventory", and `context/gotchas.md` gains the failure mode, which its curated-vs-exhaustive
  bullet had been hiding. A curated index is not the only non-proof of absence.

- **`unresolved` is now a value the fetch log can actually hold.** Found by an adversarial verifier
  run against the fix above, and a real hit: the Output Format section's ladder vocabulary was
  four-valued: carries-the-claim, does-not-exist, fetched-and-lacking, unreachable-after-escalation,
  with no slot for `unresolved`, while describing does-not-exist as "the bypass outcome a probe
  alone can establish" and asserting "nonexistence is what a probe settles". Both phrases
  contradicted the tightened criterion 9 fourteen lines above them, and the reviewer's exact path
  completed straight through the gap: sweep one surface, land on `unresolved` per criterion 9, find
  no legal slot for it in the log, write does-not-exist as the nearest legal value, and pass.

  The vocabulary is five-valued now, `unresolved` among them and marked as the DEFAULT whenever the
  sweep was not completed, explicitly not a license to source from a rung below. The probe-settles-
  nonexistence phrasing is struck. Criterion 9's own "exactly one of three outcomes" is corrected to
  four for the same reason. This wording predates the fix, but the fix is what made it operative:
  before, `unresolved` was a corner case, and after, it is the common outcome.

- **The criterion-9 eval oracle can now fire.** The same verifier pass caught that the grading
  clause added above was attached to case 8, a RabbitMQ/Kafka/NATS comparison carrying library-behavior
  claims, whose rung 1 is "the source itself", so the off-sitemap-PDF scenario it grades cannot
  arise from that fixture and the clause passed vacuously. That clause is generalized to any claim
  class, and case 12 `absence-of-a-rung-needs-more-than-one-clean-surface` puts a real model-card
  fixture in front of the run: a vendor's launch-post benchmark number, conditions asked for, rung 1
  a card the docs sitemap does not list.

  **Proven by A/B control on the two texts, not by grep.** Fresh-context agents given only the
  pre-fix criterion 9 + absence rule answered `probed-and-not-existing` in 2 of 3 samples to the
  isolated question: clean docs sitemap, no PDF in it, nothing else checked, may rung 1 be recorded
  absent? Given only the post-fix text and the identical
  question, 3 of 3 answered `unresolved`. Prose, so a model-judgment control rather than a
  deterministic one.

## [0.13.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.12.2]

### Fixed

- **The coverage-ledger case no longer advertises coverage it does not have, the same defect 0.12.1
  was written to remove.** Both 0.12.1's entry above and the block comment at
  `scripts/check-dispatch-artifact.test.sh` claimed the case fails against a harvest that "globs the
  directory instead of reading the index". It does not. Found by an independent verification pass
  that ran exactly that mutation: a directory-glob harvest emits `sidecars=1 missing=0`, exit 0,
  byte-identical to the correct gate, so the assertion cannot tell them apart.

  **The stated mechanism was wrong in principle, not merely here.** The comment reasoned that a glob
  "picks it up on any case-insensitive filesystem, which is what this repo is developed on". Bash
  matches a glob against the DIRENT STRING, so how the filesystem compares names for *lookup* never
  enters. Probed on this platform: `shopt -s nullglob; echo RESEARCH-*.md` yields only
  `RESEARCH-tiers.md`, while `test -f RESEARCH-checklist.md` succeeds.

  Both claims are struck. The two legs that ARE real, a dropped `RESEARCH-` anchor and a
  case-insensitive `grep -oiE` harvest, were verified by mutation and are unchanged. A glob rewrite
  is still caught, by the named-but-missing sidecar cases it cannot satisfy; that is now stated where
  the wrong claim used to be. No behavior changes: the gate, the fixture, and all 103 cases are
  untouched.

## [0.12.1]

### Fixed

- **The dispatch gate's stdout assertions no longer discard the exit status.** `stdout_raw` and
  `stdout_has` in `scripts/check-dispatch-artifact.test.sh` ran the gate, compared the verdict line,
  and never looked at `$?`. Most cases happened to have an exit-code twin over the same fixture; at
  least one, the coverage-ledger case, did not, so a gate emitting the documented line under the
  wrong status passed it. Both helpers now take the expected exit as their first argument, matching
  the `run` / `run_raw` convention already in the file. Proven by mutation: with the gate's success
  path changed to `exit 3`, the ledger case reports `ok` under the previous helpers and `FAIL` under
  these.
- **The coverage-ledger test case now discriminates.** Its fixture wrote `research-checklist.md` into
  the slice but never named it in the index, and the gate harvests sidecar names from the index
  **text**, so no implementation of the current design could have counted it, and the case asserted
  something its label implied but did not test. The index now mentions the ledger the way a real run's
  restatement or handoff does, with the file still on disk beside it, so the case fails against a
  harvest that drops the `RESEARCH-` anchor or matches case-insensitively. Verified by mutation:
  under a `grep -oiE` harvest the case fails, where the previous fixture passed.

### Changed

- **`skills/research/SKILL.md` and `skills/research-deep/SKILL.md` state that one slice-root freshness
  baseline covers an N-topic fan-out.** The pre-dispatch step reads singular while a fan-out parent
  assigns N sub-slices; both readings were already correct, because the gate compares each sub-slice
  index's mtime against the file it is handed and a baseline touched now is newer than anything an
  earlier run left under the slice. One clause now says so in both files, identical from the em-dash
  onward, with only the lead-in differing, because each file's surrounding sentence already frames the
  fan-out differently. `research-deep` is where a reader actually performing the fan-out is standing,
  and its existing rule there covers per-sub-slice *grading* but said nothing about the baseline. No
  procedure changed, and no parity gap opens on the explore side, which has no fan-out.
- **The `[0.12.0]` entry below is internally consistent about the pre-dispatch command.** It described
  the baseline as a bare `touch`, then its own `### Fixed` section introduced the `mkdir -p` as
  required. The description now carries both halves. No other history was touched.

### Deliberately not done

- **No deprecation shim for `scripts/check-explore-artifact.sh`.** The `0.12.0` rename is a clean
  break and stays one. `docs/PLUGIN-PHILOSOPHY.md` rules out "silent backward-compatibility shims and
  dual-read windows" on the clean-break path, and the fleet's three prior renames, `claude-memory`
  `0.2.0`, `code-tidying` `0.6.0`, and `claude-config`, each shipped as a BREAKING changelog line saying
  the old invocation stops resolving, with no shim. Those were user-facing skill invocations; this is
  a script inside the installed plugin cache, reachable only by a `${CLAUDE_PLUGIN_ROOT}`-relative
  path from this plugin's own skills, so it was never a supported external contract to begin with.
  The changelog entry is the contract.

## [0.12.0]

### Added

- **The dispatch acceptance gate now covers `/discovery:research`, not just `/discovery:explore`.**
  `0.11.x` hardened the explore dispatch with an on-disk artifact check, a freshness baseline, a
  pointer cross-check, and a recovery ladder, and left the research side with none of them, so a
  `researcher` that returned a mid-stream narration line as its whole payload was still accepted on
  the strength of `status: complete`, exactly as the explore-side failure that produced the gate.
  - `skills/research/SKILL.md` gains a parent-side acceptance gate in the routing section: a
    pre-dispatch `mkdir -p <slice> && touch <slice>/.research-dispatch` baseline (the `mkdir -p` is
    required, see **Fixed** below), a payload well-formedness step, the
    off-disk artifact check cited by **exit status**, and a ledger step. A non-zero exit halts the
    workflow rather than annotating it.
  - `skills/research/context/dispatch.md` is the rationale spoke: why the gate grades the parent's own
    slice path rather than the payload's `artifact:`, why one gate serves both skills, why the ledger
    is a separate script rather than a flag, the two freshness limits that follow from that, and a
    research-specific recovery ladder.
  - `skills/research/evals/evals.json` gains a gate eval (`empty-payload-halts-the-dispatch`), the
    counterpart of the explore suite's.
  - `skills/research-deep/SKILL.md` is the **other** parent of `discovery:researcher`, and the one
    that actually performs the N-topic fan-out. Its post-dispatch boundary now names the gate as the
    step that comes before the four obligations, and carries the fan-out rule the gate implies:
    grade each topic against the sub-slice it was assigned, before synthesizing the slice-root
    index, because the gate reads a synthesized root alongside its sub-slices as ambiguous.

### Changed

- **`scripts/check-explore-artifact.sh` → `scripts/check-dispatch-artifact.sh`, parameterized by
  `--index-name`.** One gate now serves both skills, because they share one on-disk shape:
  `artifact-shape.md` states that the index shape, the section-keyed sidecar filenames, the sub-slice
  rule, and both placement rules are identical for exploration, and that what differs is the sidecar
  YAML **header**, which this gate never opens. Every check in it operates on the identical surface,
  so a second copy would have duplicated ~300 lines of reasoned logic in a repository that ships a
  cross-plugin source-drift checker to police exactly that.
  - **`--index-name` is required, never defaulted.** A silent `EXPLORE.md` default would grade a
    research slice against the wrong family, reporting a successful run as unusable, or, in a slice
    that also holds an exploration, reporting a research dispatch that wrote nothing as usable. Its
    stem is also interpolated into the sidecar-matching ERE, so the flag rejects anything outside
    `[A-Za-z0-9_-]` rather than silently widening what counts as a sidecar.
  - **Fixed on the way past:** the "index names no sidecar" branch printed a short verdict line
    missing the documented `freshness=` and `pointer=` fields, so a parent grepping the verdict line
    for them found nothing on exactly one of the failure paths. It now reports through the same
    `verdict` helper as every other outcome.
  - In `scripts/check-dispatch-artifact.test.sh`, the shape suite now runs **twice**, once per artifact
    family, plus new cases for `--index-name` itself: missing, value-less, non-`.md`, regex-unsafe
    stems, both directions of cross-family isolation, and `research-checklist.md` not being counted
    as a sidecar.
  - In `skills/explore/SKILL.md` and `skills/explore/evals/evals.json`, the invocation and the eval
    rubric follow the rename and pass `--index-name EXPLORE.md`, and the "only the slice path is
    required" sentence is corrected to name `--index-name` alongside it.

### Fixed

- **The freshness baseline could not be taken on a first-time topic.** Both skills told the parent to
  `touch <slice>/.<skill>-dispatch` before dispatching, and on a scope or topic whose slice does not
  exist yet that `touch` fails, so the dispatch either stopped before it started or reached the gate
  with no baseline to grade against, which is exit 2. Now `mkdir -p <slice> && touch …` on both sides,
  including `skills/explore/reference/dispatch.md`. Found by review on this PR; the defect predates it
  on the explore side, and fixing only the research side would have opened a fresh parity gap.

### Deliberately not ported

- **A `verification: pending` payload check.** The researcher's contract already makes that field
  non-negotiable, but adding a parent-side check for it on this side alone would open a fresh parity
  gap in the other direction. It belongs to a change that does both skills at once.
- **A ledger freshness check.** `--newer-than` binds the index, not `research-checklist.md`, and the
  ledger gate reads marks rather than provenance. The gap is real but narrow, needing a re-dispatch
  into a dirty slice whose replacement run found the corpus unbounded, and it is closed by the
  ladder's "clear the slice before re-dispatching" rung rather than by a one-caller flag on the
  shape-agnostic half of the pair.

## [0.11.3]

### Changed

- **`research-deep` now dispatches `discovery:researcher` at both of its worker-spawning call
  sites.** Tier 2 spawned a bare `general-purpose` agent with a long inline prompt that hand-carried
  the research discipline, and the N-topic fan-out spawned N more the same way, while the plugin
  already ships the purpose-built worker that `/discovery:research` routes to. Two ways of running
  one discipline, and the second was the weaker one: a hand-written prompt is a copy of a contract
  that lives in `skills/research/`, so it is only ever as disciplined as that copy is faithful, and
  a spawn with no calibration runs at whatever effort and turn budget it inherits rather than the
  ones tuned for this work.
  - **Both call sites move together.** Migrating one would have left the other as a silent second
    way of doing the same thing, which is the shape this change exists to remove.
  - **One shared envelope section** now serves both paths: the six fields the agent refuses to
    guess (topic, the reason it is being researched, memory-slice path, memory root as its own
    field, budget, capability flags), with the field-by-field rationale pointed at
    `skills/research/context/dispatch.md` rather than restated. The N-topic path keeps its
    parent-assigned sub-slices and passes the memory root separately, which is exactly the nested
    case the agent names: a worker handed a sub-slice path cannot tell from it which ancestor is the
    configured root.
  - **The researcher's `tools` allowlist is gone, so session MCP tools reach the worker again.**
    The migration's review surfaced that the allowlist silently dropped every MCP tool the former
    `general-purpose` spawn inherited. The sub-agents reference is explicit that a `tools`
    allowlist excludes MCP tools while an unrestricted definition keeps them. The agent now
    inherits its pool (background tool filtering still applies), restoring source-specific
    documentation and synthesis MCP tools to both this skill's dispatches and `/discovery:research`'s.
  - **`Budget` is documented as narrowing-only**: the researcher's fixed `maxTurns: 40` is a
    ceiling the envelope cannot raise; work needing more depth belongs to Tier 1's engine. The
    envelope-rationale pointer is scoped honestly: `dispatch.md` carries five of the six fields,
    and `Memory root`'s rationale lives in the researcher's own contract.
  - **The dispatch prompt is envelope fields only.** The disciplines, the citation rule, the outcome
    gate, and the return-payload shape are the agent's own standing contract; the old prompt's
    carry-verbatim reminders are the copy that drifts the moment the parent skill changes.
  - Everything the old prompt enforced that is genuinely parent-side is unchanged: per-topic
    sub-slice assignment, the N ≥ 2 decomposition rule, and the post-dispatch boundary this session
    closes for every dispatched run before surfacing anything. The Tier 2 rationale sentence now
    reads on discipline-at-turn-zero and calibration; the tool-access half survives as the secondary
    reason it always was: Phase 3 needs direct-fetch and MCP tools, and the artifact must be written,
    which a read-only Explore agent cannot do.
  - `agents/researcher.md` and the README agent table named `/discovery:research` as the sole
    dispatcher; both now name `/discovery:research-deep` too, and evals 1 and 3 grade the agent type
    and the envelope rather than a `general-purpose` spawn.

## [0.11.2]

### Changed

- **`research-deep`: the multi-topic fan-out now has a ceiling.** N came straight from the user's own
  topic count with a stated floor (N ≥ 2 dispatches parallel agents) and nothing above it, so a
  twenty-topic ask dispatched twenty agents. N is now capped at roughly a dozen, past which the ask
  gets narrowed with the user before dispatching, the same wave cap the `discipline` plugin already
  uses, rather than a new threshold invented here.

## [0.11.1]

### Fixed

- **The plan-mode filter claim bundled two tools under one unconditional rule, and only one of them
  is unconditional.** `skills/explore/SKILL.md` and `agents/explorer.md` both stated that
  "`EnterPlanMode` and `ExitPlanMode` are filtered out of every non-fork subagent". Verified
  2026-08-08 against the official subagent docs, which list the first filter's removals as
  "`EnterPlanMode`" with no qualifier and "`ExitPlanMode`, unless the subagent's `permissionMode` is
  `plan`". `ExitPlanMode` carries a carve-out; `EnterPlanMode` does not.
  - The correction is not an appended qualifier. Attaching the carve-out to the joined sentence
    would have spread it to `EnterPlanMode`, replacing a claim that is too strong with one that is
    too weak, and too weak in the direction that matters, since it would imply a dispatched run
    could enter plan mode. The two tools are now stated separately.
  - **The surrounding conclusion survives, and now rests on the `tools` allowlist rather than on
    the filter alone.** Both sites conclude that a dispatched run's read-only boundary is the
    agent's own instruction, not harness enforcement. Deriving that from `permissionMode` would
    not hold: the same page states subagents "inherit the permission context from the main
    conversation", naming only `bypassPermissions`, `acceptEdits`, and `auto` in its precedence
    rules, so a definition's silence on `permissionMode` does not by itself settle which mode the
    subagent runs in. `agents/explorer.md` instead declares `tools: "Read, Grep, Glob, Bash,
    Write, Skill, Agent"`, an allowlist naming neither plan-mode tool, so it holds neither
    however the filters and inheritance resolve. That is a property of the definition in the
    repository, checkable without reasoning about permission-mode precedence at all.

## [0.11.0]

### Changed

- **Both dispatch envelopes now carry the reason the work is being done**, not only what to do. A
  section-by-section audit against Anthropic's Fable 5 prompting guide found that every
  dispatch-brief contract in this marketplace specified outcome, output shape, sources, and
  boundaries, and none carried intent. That guide singles out long-running agents drawing on
  multiple workstreams as where the omission costs most, and a dispatched worker is that case at its
  sharpest: it has no conversation to infer intent from.
  - Both halves of each contract move together, which is the part that makes it bind. The parent
    side states the field in the envelope (`skills/explore/SKILL.md`, `skills/research/SKILL.md`,
    and the envelope table in `skills/research/context/dispatch.md`), and the worker side adds it to
    the list it refuses to guess (`agents/explorer.md`, `agents/researcher.md`). Adding it to the
    parent alone would leave a worker that accepts a reason-less prompt without noticing, which is
    the silent failure the field exists to stop.
  - The justification travels with the field in every one of those places: a missing topic or scope
    is silence the agent can report, while a missing reason is invisible. The agent works the topic
    as written, returns something well-formed, and neither side learns it answered the wrong
    question. Intent is what decides which of several defensible readings is the one wanted.
  - **The enforcement sentence names the reason too.** Listing a field under "refuse to guess" and
    then omitting it from the `status: truncated` rule directly below leaves the field advisory: the
    agent reads the obligation and nothing makes a missing reason stop the run. Both agents now halt
    on an absent or ambiguous reason exactly as they do for an absent scope, topic, or slice path.

## [0.10.1]

### Added

- **`explore`: sidecar bodies get a length calibration.** Every surrounding surface was already
  calibrated (one-line index abstracts, one-line YAML findings, a sentence-capped agent return),
  but the sidecar bodies, where the bulk of the disk-written artifact lands, carried no length
  guidance, and the outcome gate is a floor (no placeholders), not a ceiling. SKILL.md now
  carries the calibration: match body length to what the section needs; cover the substance
  without filler sections, redundant summaries, or boilerplate.

## [0.10.0]

### Added

- **A deterministic acceptance gate for a dispatched `/discovery:explore` run.** A consuming project
  reported an `explorer` dispatch that returned `status: completed` carrying a mid-stream narration
  line as its entire payload: no `preload_token`, no summary, no artifact path. The parent
  proceeded as though exploration had finished. The contract that was supposed to stop that was
  already present as prose, and had been since `78e89e12`, four days before the run that failed;
  another paragraph would have been the same category of thing. So the check is now runnable and
  fails closed.
  - `scripts/check-explore-artifact.sh` is new. Takes the memory-slice path the **parent** resolved
    before dispatching, and grades the run off disk: exactly one `EXPLORE.md` (slice root or one
    level below, the sanctioned sub-slice depth), non-empty, naming at least one
    `EXPLORE-<section>.md` sidecar, with every named sidecar present beside it and non-empty. Exit 0
    usable, 1 no usable artifact set, 2 ungradeable. Three opt-in checks extend it: `--newer-than`
    (the index is newer than a baseline the parent touched pre-dispatch), `--expect-index` (the
    payload's pointer resolves to the file that was graded), and `--expect-sidecars` (the payload's
    count matches what the index names). Each reports `unchecked` in the verdict line when it is not
    run, so a skipped check never reads as a passed one.
  - `scripts/check-explore-artifact.test.sh` is new. 46 black-box cases, weighted toward the readings
    that would be invisible if wrong: an empty slice, a stub index, an index naming files nobody
    wrote, a stale artifact from an earlier run, a payload pointing somewhere else, and two candidate
    indexes must never report `usable`.
  - `skills/explore/SKILL.md` gains a parent-side acceptance gate in the routing section, citing the
    script's **exit status** rather than a reading of the directory, and stating the halt explicitly:
    a non-zero exit stops the workflow rather than annotating it.

  **The path deliberately comes from the parent's envelope, never from `artifact:`.** The payload is
  the broken party in the reported failure, so a check that reads its own input from the payload
  cannot see that failure at all.

  **Two ways an on-disk check can still pass a failed run, both now closed.** Existence is not
  freshness: a slice already holding an earlier run's complete artifact set satisfies every check
  even when this dispatch wrote nothing, and the sidecar count agrees because both runs write the
  same sections, hence the pre-dispatch `.explore-dispatch` baseline and `--newer-than`. And because
  the gate selects the index from the parent's slice path rather than from the payload, the two are
  free to disagree: a payload naming another file is not corroborating what was graded, and its
  `verification_request.target` would aim the sibling verifier at a file the gate never looked at,
  hence `--expect-index`, with the gate's own `index=` authoritative for the verifier and the
  handoff.

- **The missing half of validate-on-receipt.** The parent's rule covered a missing or mismatched
  `preload_token` and nothing else. A payload carrying **no artifact pointer** is now stated to be a
  failed dispatch regardless of the `status` field it reports.

- **`skills/explore/reference/dispatch.md`** is a new spoke carrying the parent's obligations, why
  `test -s` alone was not enough, and the recovery ladder the reporting session had to find by trial
  at a cost of roughly eight minutes. Resume the agent by **agent ID** with `SendMessage` when it is
  still live; fix the envelope yourself on an exit 2; discard and re-dispatch on a refused resume.
  Verified 2026-08-08 against the official subagents page
  (<https://code.claude.com/docs/en/sub-agents>): "When a subagent completes, Claude receives its
  agent ID", "Claude uses the `SendMessage` tool with the agent's ID or name as the `to` field to
  resume it", "A completed subagent that receives a `SendMessage` auto-resumes in the background
  without a new `Agent` invocation", and, the reason the ladder says ID rather than name, "As of
  v2.1.199, `SendMessage` checks that a name still refers to the same agent it reached earlier in
  the conversation". The same page bounds the claim: a subagent the **user** stopped "doesn't
  auto-resume", and the built-in Explore agent this skill names as its one alternative is one-shot
  and "can't be resumed", so the ladder is scoped to the custom `discovery:explorer`.

## [0.9.3]

### Fixed

- **The `Workflow`-tool availability claim omitted the fork exception.** Three places stated flatly
  that a subagent cannot reach `Workflow`, contradicting `skills/research-deep/SKILL.md`'s own
  gotcha, which already scoped the filter to *non-fork* subagents. Verified 2026-08-05 against the
  official subagent docs: "Subagents inherit the built-in tools and MCP tools available in the main
  conversation, narrowed by two filters ... Forks skip both filters and receive the main
  conversation's exact tool pool", and `Workflow` is one of the tools that first filter removes.
  A fork therefore *does* hold `Workflow`; the unqualified wording told it Tier 1 was categorically
  out of reach and silently degraded it to Tier 2.
  - `README.md`: the `/discovery:research-deep` row.
  - `skills/research-deep/SKILL.md`: the frontmatter `description` and the Purpose paragraph.

- **Tier 2 was labeled a fork, which it is not.** `/research-deep`'s fallback tier spawns an
  ordinary isolated `general-purpose` subagent; nothing about it forks the conversation. Calling it
  "forked" collided with the genuine fork distinction the fix above turns on, that a *fork* holds
  `Workflow` and a non-fork subagent does not, so the same word carried two meanings, one of them
  wrong. Tier 2 is no longer called a fork anywhere; its explicit label is now "isolated subagent".
  The true-fork references (the `Workflow` filter and the `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH`
  nesting allowance) are unchanged.
  - `skills/research-deep/SKILL.md`: the frontmatter `description`, the tier table, the Tier 2
    heading, and the post-dispatch boundary paragraph.
  - `skills/research-deep/evals/evals.json`: eval 3's name and first expectation, and eval 5's
    expected output. Eval 3's expectation previously accepted "forked/isolated" and now requires
    "isolated", tightening it in the direction of the corrected label.
  - In `reference/topic-docs.md`, the visibility section called the `-deep` executions "forks" and
    named `EXPLORE.md` as one of their artifacts. `-deep` resolves solely to `research-deep`, whose
    isolated subagent writes `RESEARCH.md`; `explore-deep`, whose frontmatter did declare
    `context: fork`, was retired in 0.9.0. The checkout-locality claim the sentence exists to make
    is unchanged. This document is loaded at runtime by the skills, so the stale label reached them.
  - In `README.md`, the graceful-degrade roster advertised "forked subagents" as an adjacent
    capability; no skill in the plugin declares `context: fork`, so the roster now names subagents
    plainly.

- **The main-context rationale carried only half its reason.** All three statements of why
  `/research-deep` must run inline cited the `Workflow` tool alone, which, once that claim is
  correctly scoped to non-fork subagents, licenses a fork to dispatch the skill. The rationale now
  also carries the `Agent`-spawn leg that `skills/research-deep/SKILL.md`'s *Dispatching this skill
  itself* gotcha already stated, and which holds for forks too: at the configurable depth limit a
  fork keeps `Agent` listed but the spawn errors, so no dispatched context guarantees it.
  - `README.md`: the `/discovery:research-deep` row.
  - `skills/research-deep/SKILL.md`: the frontmatter `description` and the Purpose paragraph.

## [0.9.2]

### Fixed

- **`/research-deep`'s single-topic tiers returned an artifact nobody had graded.** The
  post-dispatch verification boundary, which dispatches the sibling verifier, applies project fit,
  and writes both back into the index, was stated only inside the `N >= 2` multi-topic branch. Tier 2 returned the
  worker's summary and artifact path directly and Tier 1 said to surface the engine's return, yet no
  producing context can complete the `/research` outcome gate's verifier-owned rows (independent
  corroboration, HIGH confidence) or its parent-owned row (project fit): the first two belong to a
  fresh context by design, the third needs the consuming project's conventions, and nested `Agent`
  availability is not something a producer can be relied on to have. The main session could
  therefore present claims as gate-passed that were never graded.

  The boundary is now **one section that every dispatching tier cites** rather than prose inside the
  multi-topic branch, so Tier 1, Tier 2, and each topic worker are covered by construction and the
  multi-topic paragraph points at it instead of restating it. Tier 2's dispatch envelope asks the
  worker to leave those rows `pending`.

- **The evals encoded the retired artifact layout and rewarded the defect above.** `evals/evals.json`
  required each topic worker to write a sibling `research-<topic>.md` at the slice root, the
  collision-prone contract replaced by per-topic sub-slices (`<memory_dir>/<slug>/<topic-slug>/`)
  each holding a normal `RESEARCH.md`, so running it penalized the compliant layout and could not
  protect the fix from regression. Eval 1 now requires per-topic sub-slices, session-assigned paths,
  and the per-topic verification boundary. Evals 2 and 3 gain that boundary for Tier 1 and Tier 2;
  eval 2 previously expected the engine's summary and artifact path to be surfaced directly, which
  is exactly the behavior the fix removes.

## [0.9.1]

### Fixed

- **Nested-spawn availability claims described a state that lasted two releases.** Four places
  asserted that the harness "filters `Agent` out of every non-fork subagent unless
  `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH` is set", true only for Claude Code 2.1.217–2.1.218.
  Verified 2026-07-26 against the byte-exact release changelog: nesting shipped at a fixed five
  layers (v2.1.172: "Sub-agents can now spawn their own sub-agents (up to 5 levels deep)"), went off
  by default (v2.1.217), and returned at v2.1.219: "Subagents can now spawn nested subagents up to
  depth 3 by default (was 1); set `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH=1` to disable nesting."
  Confirmed behaviorally on 2.1.220: a non-fork `general-purpose` subagent held a fully-schema'd
  `Agent` tool with the variable unset. Note the polarity flip the stale wording hides. The variable
  now *lowers* the ceiling as readily as it raises one, so "absent" no longer implies "off."
  - In `agents/explorer.md` and `agents/researcher.md`, the necessary-not-sufficient framing and the
    check-the-tool-is-actually-there instruction were already right and are kept; only the reason
    changes, plus a new caution that a denied spawn is a permission verdict rather than a depth one
    (spawns are classifier-evaluated before launch).
  - In `skills/setup/SKILL.md`, the dispatch-capability row no longer recommends setting the variable
    on the assumption that absent means off. It now reports the value against the version and names
    which window each reading belongs to.
  - In `skills/research-deep/SKILL.md`, two spots restated as availability that must be observed
    rather than derived. The claim that `Agent` "errors even inside a fork" is replaced by the
    invariant that actually holds: a fork cannot spawn a further fork.
- Behavioral claims the plugin's own rules rest on are now version-pinned, so the next default move
  is visible as drift instead of reading as settled fact.

## [0.9.0]

### Removed

- **BREAKING: `/discovery:explore-deep` is retired.** Callers use `/discovery:explore`, which now
  dispatches `discovery:explorer` by default and provides the same isolation: project memory
  loaded, artifact persisted by the worker, only a bounded summary returning. The retirement was
  gated on the agent reproducing what the skill carried beyond `/explore`, and it does, including
  the two conditions the retirement turned on: path-scoped project rules Read explicitly (a subagent
  does not auto-load them, and convention-blind findings are how a downstream edit lands against the
  project's declared direction), and sidecar-on-collision with the chosen filename surfaced in the
  return (a prior exploration lost to a filename collision is silent and unrecoverable). Two
  behaviors were deliberately NOT carried over: the empty-scope repository-orientation pass, because
  a dispatched agent with no scope is a parent-envelope failure rather than a mode, and the `!`
  precompute, which fires at every spawn before the agent knows it needs the data and multiplies
  under fan-out.

### Added

- **`discovery:explorer` and `discovery:researcher`, the plugin's first agents.** Each preloads its
  skill through `skills:`, so the discipline arrives as content at turn zero rather than as a
  recollection the agent may or may not reach for. Neither declares `memory`, and that omission is
  deliberate: declaring it auto-enables `Edit` regardless of the `tools` list, which would falsify
  each agent's own tool-honesty note. That note states only what the tool set actually buys, no
  single-call in-place mutation of an existing repo file, and explicitly not read-only status,
  because `Bash` and `Write` both write.
- **Dispatch by default for `/discovery:explore` and `/discovery:research`.** From the main
  conversation each dispatches its agent; the conversation gains a file pointer and a summary rather
  than the transcript. Three documented conditions send a run inline instead: tight turn-by-turn
  iteration, cost on a lookup too small to justify an envelope, and an invoking context that is
  itself a subagent (hoisting: the outer dispatch already supplied the fresh context, so an inner
  hop only spends the inner window). Running inline relaxes no discipline.
- **A preload-liveness sentinel on both skills.** A `skills:` entry that fails to resolve is skipped
  **silently**, logged to the debug log and nowhere else, producing an undisciplined run that
  still writes an artifact and still reports complete coverage, indistinguishable from success at
  every other check. Each skill now carries a token the dispatched agent echoes verbatim into its
  return payload, and the parent discards any run whose token is missing or mismatched rather than
  downgrading or accepting it.
- **Phase 0 corpus enumeration and a scripted coverage gate.** When a topic has a finite, knowable
  set to cover, `/discovery:research` writes `research-checklist.md` before the first query, one row
  per corpus item with a depth criterion fixed at enumeration time. A criterion written afterwards
  drifts down to whatever the run managed. The enumeration surface must be exhaustive by
  construction (a sitemap, an in-repo tree, a release list); a ledger built from search results
  certifies the blind spot it exists to close. New outcome-gate criterion 11 cites the exit status of
  `scripts/check-coverage-complete.sh` rather than a reading of the table, because the context most
  motivated to call a checklist finished is the one reading it. The script fails closed: a ledger it
  cannot parse exits 2, and 2 is a FAIL.
- **`discovery:setup check` reports dispatch capability** as PASS/INFO rows only: harness version
  against the 2.1.219 floor, `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH`, and fork availability.
  Absence degrades rather than blocks: nesting buys throughput, not coverage, because the one control
  needing a context that has not seen the work is the outcome-gate verifier, which the parent
  dispatches as a sibling.

### Changed

- **`EXPLORE.md` and `RESEARCH.md` are always an index**, at every size rather than past an overflow
  threshold, with content in sibling sidecars carrying a machine-readable YAML header. A size
  threshold makes the artifact's shape depend on how much a run happened to write, and it arrives
  exactly when the artifact is already too big to skim. Sidecar headers carry per-claim `sources[]`
  with `url`, `tier`, and `pool`. That is what makes the independent-corroboration criterion
  gradeable by a verifier that never saw the run, since independence is a property of publishing
  pools and a bare tier list encodes neither.
- **The outcome gate grows an Owner column.** Criteria asking the run to judge the quality of its own
  choices, independent corroboration and HIGH confidence per accepted claim, move to a sibling
  verifier the parent dispatches; project fit stays with the parent, which alone holds the consuming
  project's conventions. A dispatched run returns `verification: pending` and renders no verdict on
  those rows.
- **The Tier-3 rule for subagent returns gains a scoped exception.** It targets an ad-hoc subagent
  handing back synthesis with no captured primaries, and stays in force for that. It does not reach a
  `discovery:researcher` run that executed the discipline and wrote every primary URL into the
  artifact: the tier attaches to the artifact and its captured sources, never to the transport.
  Without this, dispatch-by-default would demote every run to the tier the gate's first criterion
  refuses.
- **Three statements preferring inline execution are overturned**, not softened, because
  dispatch-by-default contradicts them outright. Two were making a real point badly and are restated in terms that hold
  in either posture: the run that judges a claim should be the run that read the source, and
  summarization loss is bounded by what the artifact persists.
- **Open questions hand back instead of being surfaced directly.** `AskUserQuestion` is unavailable
  in every non-fork subagent, so a dispatched run returns them in its payload and the parent surfaces
  them. The anti-pattern being guarded, silent downstream resolution, is unchanged; only the
  hand-off moves. Same for the ask-before-git-archaeology rule on deleted files, which a dispatched
  run records as an open question rather than proceeding past.

## [0.8.5]

### Added

- **`/discovery:research` gains an artifact ladder for the primary-source-first protocol.** A SEARCH
  order over the artifact CLASSES the same claim is published at (deepest technical artifact →
  platform reference → product docs → changelog → announcement → third-party, where the deepest
  artifact for a model or benchmark claim is the system/model card), complementing the doc-index
  probe that enumerates pages. It does not
  reorder authority: the tier table still ranks that, and the recency gate's changelog cross-check
  stays unconditional. Stopping at an announcement page, the shallowest rung that still carries the
  claim, and reporting a figure as unsourced is the failure this closes. Gate criterion 9 checks it.
- **Outcome-gate criteria 9 and 10.** 9: for every ACCEPTED claim taken from a publisher's own
  artifacts (vendor, OSS maintainer, or standards body, matching the ladder's own reach), the fetch
  log must account for every rung above the one the claim came from, each recorded as
  probed-and-not-existing, fetched-and-lacking-the-claim, or unreachable-and-enumerated as a Gap. An
  unprobed "nothing deeper
  exists" would let the shallow run this criterion targets nominate its own landing page as the top,
  while the not-existing outcome keeps the common legitimate case representable without fabricating
  a fetch, since most claim classes ship no rung-1 artifact. That outcome carries its own evidence bar so
  it cannot become the escape hatch the criterion exists to close: it is earned against an exhaustive
  first-party surface (a sitemap, the in-repo docs tree, a releases listing), never against a search
  miss or a curated `llms.txt`, which the doc-index table itself calls deliberately partial. A rung
  those fail to surface is unresolved: a Gap naming the discovery surfaces checked and unchecked. A probe locates a rung; it does not grade
  one, so it can establish a rung's absence but never that a rung which exists lacks the claim: a
  title, index entry, or search snippet is exactly what omits the section being chased, and a
  probe-only lacks-the-claim outcome is how a system card gets walked past with the gate still
  passing. A bare fetch record, equally, would
  let a run log the deeper artifact it found and source from a
  shallower rung anyway; the unreachable route keeps the graceful-degradation contract intact. 10:
  every reported absence must name both the checked
  and the unchecked set. The broad-topic eval gains concrete thresholds and a does-NOT-meet clause so
  criterion 10 is exercised against a real negative rather than passing vacuously, and its
  outcome-gate expectation is updated to match.

- **The fetch log is now a written output-contract section**, not a term the gate referred to without
  anything producing it. Criteria 6 and 9 are graded against it, so it exists as
  `Claim | URL or command | artifact-ladder rung | tool used | outcome` with, per accepted claim, an
  entry for the rung the claim came from and one per rung above it, plus, for a claim whose subject
  ships releases, its latest-release/changelog entry, because criterion 6's cross-check does not
  depend on which rung supplied the claim, and a claim sourced above the changelog rung would
  otherwise leave the recency gate graded from recollection. That entry's outcome is composite,
  because one changelog fetch can serve the ladder walk and the cross-check at once: the ladder value
  where the walk reaches that rung, plus the confirmed-latest version and date and a verdict of
  `current`, `invalidated`, or `unresolved`. Criterion 9 reads the first half and criterion 6 the
  second, so neither stands in for the other; recording the rung as fetched without its verdict was
  the same recollection hole one level down. Criterion 6 is graded off this log, so a run could file
  the required row and still derive the currency judgment from memory. Entries are keyed by claim
  because
  criterion 9 is evaluated per claim and one artifact routinely carries claim A while lacking claim B. Without it criterion 9 could only be
  answered from recollection, which the gate's own preamble says does not bite, and a fresh session
  could not audit the ladder evidence at all.

### Changed

- **A fetch size failure now routes into the existing escalate-on-block ladder** rather than reading
  as a dead end: a content-length rejection or a silent truncation is a fetcher limit, not a source
  limit. Recipe: download out of context, confirm the file is the artifact and not a 200
  login/consent/bot-challenge page, extract with whatever extractor the machine has, grep. Each
  download lands under a claim-and-URL-derived filename inside its own `mktemp -d` directory.
  Parallel workers sharing a fixed `doc.pdf` could overwrite one another mid-validation and cite the
  wrong document, a claim slug alone collides as soon as one claim is chased across two URLs, and
  even the full stem collides when two parallel queries chase the same claim to the same URL. The
  uniqueness rides the directory rather than the filename because BSD `mktemp` replaces only trailing
  `X`s, so a `…-XXXXXX.<ext>` template fails outright on macOS. The discovered URL is bound as
  single-quoted data rather than interpolated into the `curl` line: `$()` and backticks are legal in
  a URL path and expand inside double quotes, so a hostile link would otherwise run as code before
  the fetch. `curl -g` covers the same ground on curl's side: `{}` and `[]` are legal URL characters
  that curl reads as sequence syntax no matter how the shell quoted them, expanding one URL into
  several requests over a single output path. The artifact downloads extensionless with `-D` capturing the headers from the same
  transfer. Naming the file by type up front is circular, since the path must exist before the
  response that reveals the type, and re-fetching to learn it costs a second full transfer of a
  large or single-use signed download. The recorded `Content-Type` is corroborating evidence in both
  directions and decisive in neither: a challenge page and the real spec are both `text/html`, and a
  valid PDF served as `application/octet-stream` is confirmed by its signature rather than rejected
  for its type, since otherwise a complete local download gets reported as unreachable. The same
  asymmetry applies to the challenge-shape rejections: a consent surface disqualifies the download
  when it stands in place of the artifact, not when a cookie banner merely sits alongside a document
  whose title, headings, and body are all present. Extraction is checked for usable text
  before it counts as a search: an extractor exits 0 on a scanned or image-only PDF and returns
  nothing, so empty or garbled output routes to another extractor, OCR, then escalation rather than
  becoming a false "not found" about a source nobody read. An
  unconfirmed download routes back through the full escalate-on-block order and does not count as the
  recipe having run, so it can never manufacture a premature "unreachable". "Unreachable" is reserved
  for exhaustion, of which there are two kinds: extraction that failed after escalation also failed,
  and acquisition that failed through every rung. A source answering the direct fetch and every
  fallback with a login, challenge, or block never yields an artifact to confirm, and the recorded
  full walk is what earns the status. Neither covers the opposite mistake: an artifact that WAS
  confirmed, extracted, and searched is a REACHED source that belongs in the checked set even when
  the claim is not in it.
- **Absence claims ship their enumeration.** A negative finding states the sources actually checked
  AND the sources left unchecked, never a bare "unsourced" / "not found". An absence claim is only
  as strong as the set it was checked against. Stated at the `Gaps` output contract, gated by
  criterion 10.

## [0.8.4]

### Changed

- **Setup no longer hardcodes a publisher and repository name in the schema reference.** The skill
  pointed at a `raw.githubusercontent.com/<publisher>/<repo>` URL for `topic-docs.schema.json`,
  binding a runtime-consulted reference to one forge account inside a plugin that is otherwise
  publisher-agnostic. A fork, a mirror, or a rename leaves the skill citing someone else's schema.
  It now names the schema by the convention's own filename and defers to
  `reference/topic-docs.md`, this plugin's binding, which already carries the single pointer to the
  published convention. One coupling site per plugin instead of two, and the one that remains is the
  file whose job is to cite upstream.
- **The setup skill now says why its body matches `verification`'s byte-for-byte.** Most of it does,
  and nothing on the page said whether that was a shared source to extract or a coincidence to
  leave alone, so the next reader either re-litigates it or "deduplicates" two skills that are
  supposed to be free to diverge. They are: both restate rules the topic-docs contract and the
  marketplace setup contract already own, which is what a `SKILL.md` must do since it cannot defer
  at runtime to a document the consuming repo lacks. `planning` renders the same rules in its own
  prose and already disagrees with both on two of them. A maintainer note at the block points at
  the contract's new "Implementers restate the rules" section, which carries the reasoning and the
  trigger that would reopen extraction.

## [0.8.3] - 2026-07-24

### Fixed

- `explore-deep` and `explore` no longer condition forked execution on
  `CLAUDE_CODE_FORK_SUBAGENT=1`. That variable gates the Agent tool's `fork`
  subagent type, not skill-level `context: fork`, which the skills reference
  documents with no environment gate. Setting it also runs the opposite
  direction from what the docs claimed. It forces every subagent to the
  background and nullifies the `background` frontmatter field.
- `explore-deep` no longer claims it inherits the parent's full toolset. On
  Claude Code ≥2.1.218 a backgrounded fork runs with the narrower
  background-subagent tool set; the skill now points at the sub-agents reference
  for that list rather than enumerating it, names `background: false` as the
  escape hatch, and states the pre-2.1.218 behavior the old claim was correct
  for.

### Removed

- `explore-deep` eval case `fallback-when-fork-unavailable`. The skill declares
  `context: fork` in its own frontmatter, so the body executes inside the fork
  and cannot detect fork-unavailability, so the branch it asserted cannot fire.

## [0.8.2]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention: bash-only pipelines must not fall through to a
  PowerShell host.

## [0.8.1] - 2026-07-20

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.8.0] - 2026-07-20

### Added

- **`/discovery:blindspot`: blindspot mode extracted from `/discovery:explore` into its own skill.**
  Surfacing the USER's unknown-unknowns before they work in unfamiliar territory (a codebase area or a
  domain vocabulary) is a distinct responsibility that had been grafted onto explore, with a distinct
  output contract: blindspot cards and one improved prompt, no `EXPLORE.md`, and the explore outcome
  gate skipped. It now lives in `skills/blindspot/` with its own frontmatter, workflow, and evals.

### Changed

- **`/discovery:explore` is trimmed back to its core responsibility**: codebase investigation, the
  `EXPLORE.md` handoff artifact, and the outcome gate. The blindspot mode/table row, its two artifact-skip
  clauses in the outcome gate and final step, and the blindspot domain-lane research carve-out are removed;
  a one-line pointer to the sibling `/discovery:blindspot` skill replaces the extracted section. Cross-plugin
  references (`plugins/discovery/README.md`, `plugins/planning/skills/interview/SKILL.md`) now point at the
  new skill.

## [0.7.3] - 2026-07-19

### Fixed

- **`/discovery:explore` and `/discovery:explore-deep` keep the absolute project root out of the
  persisted `EXPLORE.md`.** The pre-computed `Project root:` value (a live `git rev-parse
  --show-toplevel`) is now marked session-orientation only, and the explore outcome gate adds a
  binary criterion requiring machine-agnostic artifact paths: relative to the repo root, or to the
  current working directory when no repo root exists. The live root stays available for resolving
  files while working; it is never echoed into the handoff, so `EXPLORE.md` stays machine-agnostic.

## [0.7.2] - 2026-07-19

### Changed

- **`/discovery:setup` no longer cites the marketplace-repo ADR by bare path.** Both
  `vault_backend: gitbook` deferral notes in `skills/setup/SKILL.md` inlined the rationale
  directly, that git remains the storage layer because GitBook offers no concurrency-safe, lossless
  write path, replacing the dead `docs/adr/…` reference that resolves to nothing in the
  cache-isolated installed plugin. Behavior is unchanged; gitbook stays deferred and non-writable.

## [0.7.0] - 2026-07-18

### Changed

- **`/discovery:setup` adopts the uniform `check` / `apply` contract.** The single
  interview-style flow is split into a read-only `check` (default) that reports the
  effective topic-docs concern, the inferred convention, and the committed-tier ignore
  guard as PASS/FAIL/INFO, and an `apply` that persists `.claude/topic-docs.yaml`.
  `apply` gains a non-interactive path: complete `<key>=<value>` arguments
  (`memory_dir=`, `contract_dir=`, `contract_tier=`, `vault_backend=`) skip the
  interview, so headless and CI use are possible. The ignore guard, the gitbook-deferred
  handling, and the never-edit-root-`.gitignore` rule are unchanged.

## [0.6.0] - 2026-07-17

### Changed

- Adopt topic-docs contract 2.0.0 (visibility semantics): `reference/topic-docs.md` states that
  `EXPLORE.md` / `RESEARCH.md` are checkout-local and are the cross-checkout-useful kind the
  contract's `.worktreeinclude` template carries into new worktrees. The by-value boundary is the
  checkout, not the process: the `-deep` forks run in the parent's checkout and write the
  artifacts there directly; only workers dispatched into their own checkout return findings by
  value for the parent to write.

## [0.5.1] - 2026-07-15

### Fixed

- **`/discovery:setup` reports `vault_backend: gitbook` as deferred and non-writable.** Offering or
  preserving the key now cites the ADR (`docs/adr/0001-defer-gitbook-as-knowledge-vault-backend.md`)
  and states that durable writes still target `docs`; the skill never configures or tests a GitBook
  API, MCP, or Git Sync writer.

## [0.5.0] - 2026-07-15

### Added

- Research floor-scaling and broad-topic-minimums evals in `skills/research/evals/evals.json`:
  `floor-scaling-single-product` pins that Phase 2 query count tracks the Phase 1 written gap
  count rather than stopping at the 3-query floor (SKILL.md's "floor is a starting point, not a
  target"); `broad-topic-triple-tool-comparison` pins that a 3-tool comparison topic fires the
  doubled phase/query/source minimums (SKILL.md item 8, discipline.md's "Broad-topic
  auto-detect").

## [0.4.0] - 2026-07-14

Adopt the marketplace topic-docs convention, contract v1.0.0
(<https://github.com/melodic-software/claude-code-plugins/blob/32553cf80ed5210f6822f96f3fa0c01fa833e7b1/docs/conventions/topic-docs/README.md>):

- `EXPLORE.md` / `RESEARCH.md` are memory-tier artifacts written to
  `<memory_dir>/<slug>/` (default `.work/<slug>/`), never committed. The
  session's first memory-tier write verifies the **resolved memory
  root** contains a self-ignoring `.gitignore` (`*`), creating it
  (announced) when absent. No skill edits the consumer's root
  `.gitignore`.
- New `reference/topic-docs.md` is the plugin's **deltas-only** binding
  to the contract: its artifact/tier table. The contract owns the
  resolution order, slug spec, runtime guards, no-project-root
  fallback, and the non-interactive/forked mode the `-deep` variants
  run under; every skill resolves destinations by citing the binding,
  not by restating the rules.
- Slug derivation and sidecar filenames follow the contract's spec;
  skill-specific sidecars are `EXPLORE-<scope>.md` /
  `RESEARCH-<topic>.md`.
- `/discovery:setup` now interviews for and persists the tracked
  concern file `.claude/topic-docs.yaml` (previously the `notes_dir`
  pluginConfig), offering and preserving every schema key, namely
  `contract_dir`, `memory_dir`, `contract_tier`, and `vault_backend`, and
  citing the schema by its raw URL. Order is guard-then-persist: the
  `git check-ignore -v` conflict check on the configured contract root
  runs BEFORE the concern file is written, and only when the chosen
  tier is `branch` (local mode has no committed tier to guard).
- Removed: the `notes_dir` userConfig option and the `.claude/notes/`
  layout. Prior locations are retired outright: no compatibility
  layer, no dual-read window, no migration tooling. Move residual
  content manually.
