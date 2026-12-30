# Changelog

All notable changes to the `corrections` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [1.12.18] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/plugin-options.mjs`, `lib/prerequisites.mjs`.

## [1.12.17] - 2026-12-28

### Changed

- Document the harness-problem reporter as a direct writer to the findings buffer's `local-file` storage in `tools/findings-buffer/CONTRACT.md`.

- Document in `tools/findings-buffer/CONTRACT.md` which credential shapes the harness-problem reporter redacts and that its `obs_id` names one report.

## [1.12.16] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [1.12.15] - 2026-12-26

### Changed

- The `group` and `note` actions name their scripts under `<plugin-root>`, which the skill resolves to the installed plugin path.

## [1.12.14] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/references/enforcement-ladder.md`, `lib/resolve-convention-home.sh`.

## [1.12.13] - 2026-12-25

### Changed

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Shared `enforcement-ladder` reference copy synced (repointed `pr-pipeline` link to `lib/references/pr-pipeline.md`).

- Refresh synced copies and script/doc references after moving 7 behavioral reference docs from `docs/contracts/` to `lib/references/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

## [1.12.12] - 2026-12-24

### Added

- A `LICENSE` file with the notice of [emilkowalski/skills](https://github.com/emilkowalski/skills) (MIT), from which the `taste` action of `/corrections:codify` is derived.

### Changed

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

### Removed

- `reference/ecosystem-resolution.md`, which nothing in the plugin named.

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [1.12.11] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [1.12.10] - 2026-12-23

### Changed

- Redact each repeated object key once per run when appending findings, so large appends finish faster.

## [1.12.9] - 2026-12-23

### Changed

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.

- Shared helper code of the `corrections` scripts moved into modules; output and exit codes are unchanged.

## [1.12.8] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [1.12.7] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [1.12.6] - 2026-12-21

### Changed

- Synced shared `lib/` `redact.py` with canonical Ruff cleanups.

- Synced shared helpers (`plugin-options.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

- Synced shared helpers (`config-cascade.mjs`, `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [1.12.5] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [1.12.4] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Sync `config-cascade.mjs` with explicit nullable-branch opt-out clearing and `do_not_merge` array unioning.

## [1.12.3] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [1.12.2] - 2026-12-19

### Changed

- Test suites resolve the binaries they put in a tool folder past Claude Code's rm stand-in, so they no longer hang when run from an agent shell; adds the shared `real-tool.sh` test helper. No runtime change.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `codify`: the `note` action resolves its file under the repository root and writes nothing outside a repository.

## [1.12.1] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.

## [1.12.0] - 2026-12-14

### Added

- `/corrections:codify taste` accepts a design notes file (`taste <notes-file>`) and earlier sessions you name. It questions a rule that is vague or gives no reason before keeping it. A notes file is read as a source and is not taken for the project's design notes, and only the turns that match everything you named about a session count.
- `taste` proposes a rule you say holds everywhere as a line for your user-scope file, and never writes it.
- `taste` offers one plain line in `CLAUDE.md` or `AGENTS.md` that points at the design notes, shown as a diff and written only on your yes.
- `taste 1 3` approves rules 1 and 3 of the last `taste` report in the session. It writes the rule-only ones whose reason you confirmed, and says what each of the others still needs.

### Changed

- `taste` writes approved rules into the design notes the project already keeps, in their own structure: the matching section, or the matching topic file of a folder. It creates the root `DESIGN.md` only when the project has no design notes, and asks when no topic file fits.
- In a `DESIGN.md` that carries token YAML, `taste` reports a correction that contradicts a token as a conflict, never edits the YAML, and writes only under a heading the file already has.
- `taste` keeps wording corrections that recur across components, states each rule with a firm value, shows your words or the diff behind it, and says in one line when nothing is worth keeping.
- The `codify` description names the plain request "keep my design fixes", so the skill is picked up without its command.

## [1.11.24] - 2026-12-14

### Changed

- `codify` classes a finding from `ai-slop/audit/rule-title-case` as already deterministic.

## [1.11.23] - 2026-12-14

### Changed

- **`codify`: a guidance or human-rung proposal states the rule with the reason it matters**, taken from the occurrences or marked `inferred` when none was given, and puts one example of the failure beside it.
- **Shared enforcement-ladder contract synced to 3.5.1.** Guidance-tier rules are stated with the reason they matter, and strengthening a loaded and ignored rule adds its missing reason.

- The codify count-checks action drops capitalized emphasis from its stop-on-bad-arguments rule; the rule and its ordering stay.

- **Fewer, sharper eval cases.** Removes 6 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [1.11.22] - 2026-12-06

### Changed

- Shared `gitleaks-rules.json` now syncs from repo-root canonical `vendor/gitleaks/gitleaks-rules.json`; this plugin's copy is byte-identical and nothing else in it changed.

## [1.11.21] - 2026-12-03

### Fixed

- A `mkdir` lock no longer admits two holders under uutils `mkdir` 0.10 (Ubuntu 26.04), which exits 0 after losing a race: the lock is held only once a file created under `noclobber` succeeds.

## [1.11.20] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [1.11.19] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [1.11.18] - 2026-11-30

### Fixed

- The generated options table puts bare placeholders such as `<path>` in code spans and escapes `$`, so they show when the README renders instead of being read as raw HTML or math.

## [1.11.17] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

### Fixed

- The `codify-reviews-single-pr-no-threshold` eval no longer has a `labeled-one-pr` grader: that regex failed correct replies that never say "one PR", and the `writes-proposal` grader already checks that a single-PR lesson goes on to a proposal.

## [1.11.16] - 2026-11-29

### Fixed

- `/corrections:codify reviews` now picks the review-criteria file for an `automated-review` lesson by the enforcement ladder's order, checking the checkout, and names that file in the proposal.
- The `codify-reviews-single-pr-no-threshold` eval's `labeled-one-pr` grader accepts "one distinct PR". Its `awaits-approval` grader, which passed "nothing to approve", is replaced by tool-call graders: a written proposal under `.work/codify/` is required and a Write or Edit to any other file fails the run.

## [1.11.15] - 2026-11-29

### Fixed

- `/corrections:codify` proposals for a custom rule now name its test harness in one fixed line, `Harness: <API> in <source> (valid: <n>, invalid: <m>)`, by the test class or function the harness provides rather than the command that runs it.

## [1.11.14] - 2026-11-29

### Fixed

- `/corrections:codify` below its occurrence threshold now stops at the count in a paragraph of its own, and its report names no rung or check for a later run. The `below-threshold-three` eval's `no-proof-run` grader no longer counts `git stash list` or an echo of the settings reader's exit code as a proof.

## [1.11.13] - 2026-11-29

### Changed

- `/corrections:codify` reads the repository's own check commands, pre-commit hooks and CI first: an existing check that is unwired, skipped or broken is the fix, proposed before a new check. A repository that runs no lint, type or test command in a pre-commit hook or in CI is reported as a separate finding after the "no guardrail" one, never in its place.
- A part a check holds gets no new instruction line beside it, and a guidance-rung proposal places one example of the failure beside its line.

## [1.11.12] - 2026-11-29

### Fixed

- `/corrections:codify findings` treats a `## By dimension` heading as a default: a row whose own text names a class, such as a formatting rule or a banned API, takes that class's rung. Only rule-id and rule-family rows fix the rung.
- A codify proposal offers the cleanup of existing violations or the ratchet, never both, and reports a check that fails on the current code only because of those violations as pending that offer.
- The `ratchet_offer` report line has one fixed shape, `ratchet_offer: <true|false> (<path, else layer>)`.

## [1.11.11] - 2026-11-29

### Fixed

- Three `/corrections:codify` eval cases test codify's own contract: `existing-violations` names the replacement module, `reviews-replies-stay-excluded` drops a grader for a rule the source-control plugin owns, and `below-threshold-three` adds a deterministic `no-proof-run` grader beside its judged `proposes-nothing`.

## [1.11.10] - 2026-11-29

### Fixed

- `/corrections:codify` says its `actions/` and `reference/` files are under the skill directory, not the plugin root, so the session reads `skills/codify/actions/findings.md` instead of a missing `actions/findings.md` at the plugin root, which an eval run denies.

## [1.11.9] - 2026-11-29

### Fixed

- `/corrections:codify` keeps section 6 (Consent and write) in the router `SKILL.md`, since every action that proposes follows it. The `preferences` action no longer skips the proposal path rule and makes up its own file name.

## [1.11.8] - 2026-11-29

### Fixed

- `/corrections:codify` reads an action's own file before running it, so a bare `note` prints the usage line `actions/note.md` defines.
- The seven default-action eval cases that ran on the 10-turn default now allow 15 turns, room for the read of `actions/codify.md`.

## [1.11.7] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [1.11.6] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- `/corrections:codify` splits into a router `SKILL.md` and `actions/codify.md`. The default action's sections 1-6 and its Report moved to `actions/codify.md`, read on demand like the other actions, so `SKILL.md` drops from about 4,996 to about 2,424 of its 5,000 router tokens and keeps the settings reader, whose options render only there. "Section N" anywhere in the skill means that file's section N.

### Fixed

- A codify build hand-off names the tool the repository runs, which codify reads from the repository's config itself, rather than telling the builder to read the config first.

## [1.11.5] - 2026-11-28

### Fixed

- `/corrections:codify` ends the report at the count when section 1 stops below the threshold, instead of going on to a classification or a likely rung.
- A codify build hand-off names the tool the repository runs, read from its config, rather than "the repository's own library".

## [1.11.4] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [1.11.3] - 2026-11-28

### Fixed

- `/corrections:codify` edits no instruction file outside `taste`, even when the person asks it to write the rule straight into `CLAUDE.md`: the rule goes in the proposal, and the person applies it.

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [1.11.2] - 2026-11-28

### Fixed

- Below the threshold, `/corrections:codify` treats a forecast of the rung, check or proof as a proposal, so it stops at the count.
- `/corrections:codify` puts the judgment part of a mixed mistake on `automated-review` when a reviewer can judge it, instead of picking any guidance rung.
- A codify proposal's build hand-off names the tool the repository already runs that the check is built in.

## [1.11.1] - 2026-11-28

### Fixed

- `/corrections:codify` reports "no rung above holds it" in those words, so the problem line reads the same in every run.
- `/corrections:codify` still chooses a rung the repository has not built yet (no hook, reviewer or criteria file) and hands the build over, instead of dropping to a weaker rung.
- Below the threshold, `/corrections:codify` stops at the count, with no rung, check or proof sketched as a likely landing.

## [1.11.0] - 2026-11-28

### Added

- `prove-check.sh --fixture <dir>` proves a check over an agent action or turn: it must fail on the fixture's `with-mistake` input and pass on its `without-mistake` input, outside any git repository.
- `/corrections:codify` proposals follow `reference/proposal-template.md`, every section filled or `none`, and the proof modes are in `reference/proof.md`.

### Changed

- The enforcement ladder copy is 3.5.0: a classify step opens the guardrail criterion, `action-guard` covers a check when the agent's turn ends, a model-judged hook is the blocking form of `automated-review`, and a loaded and ignored rule with no rung above is strengthened in place.
- `/corrections:codify` classifies a mistake first and picks a rung for each part, strengthens a rule its scope already states instead of adding a duplicate, and its report names the `## Next` route for each rung it passed over.
- Links from the codify skill to the untrusted-content contract are absolute, so they resolve in an installed copy.

## [1.10.13] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [1.10.12] - 2026-11-28

### Changed

- Backfilled invocation probe file (`probes/codify.json`) and trimmed `codify` skill frontmatter description (1,014 -> 349 chars, saving 665 chars) while preserving all modes, never-auto-installs posture, and probe parity.

## [1.10.11] - 2026-11-27

### Fixed

- `/corrections:codify preferences` stops at its session-flow gate without naming any preference or what a later run would count.

## [1.10.10] - 2026-11-27

### Changed

- The shared redactor copy (`redact.py`) gains a published-output redactor for fleet identifiers; this plugin's own redaction is unchanged.
- `/corrections:codify preferences` counts the prompts the session store kept from sessions whose transcript is gone, and quotes excerpts only as `/session-flow:audit-sessions` returns them, already through the publish redactor.
- The shared redactor copy (`redact.py`) can leave report field names its caller lists unredacted; this plugin lists none, so its redaction is unchanged.

### Fixed

- Redacting a secret at the end of a line no longer joins the next line onto the redacted one.
- A secret whose gitleaks rule marks only part of it, such as a base64 JWT, a Teams webhook URL or a Kubernetes Secret's later data values, is redacted whole; only line breaks and a trailing quote, space or semicolon are kept.

## [1.10.9] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [1.10.8] - 2026-11-26

### Changed

- Shared `enforcement-ladder.md` copy synced where this plugin carries it: citations of retired ADRs repointed or unlinked; no other change to this plugin.

## [1.10.7] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [1.10.6] - 2026-11-25

### Fixed

- The findings buffer's `redact.py` now redacts the whole value of a bare `sk-ant-oat02-` OAuth
  token, the same way it redacts `sk-ant-oat01-`. Claude Code 2.1.332 lets
  `CLAUDE_CODE_OAUTH_TOKEN` start with either prefix
  ([#18984](https://github.com/melodic-software/claude-code-plugins/issues/18984)).

## [1.10.5] - 2026-11-25

### Changed

- The ecosystem-resolution copy (1.1.2) reads the standards index over the org layer's index when the repository names a `standards_repository`.

## [1.10.4] - 2026-11-24

### Fixed

- `codify` names the three outside-source kinds and makes the one recount offer in every report on a person's invocation, an unproven check's included.
- `codify preferences` gives each contributing `project` value in full and quotes each excerpt.

## [1.10.3] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

- The enforcement ladder copy (3.4.1) says a check runs locally, at the stage the check-placement contract assigns, and in CI, in place of the undefined "edit time".

## [1.10.2] - 2026-11-24

### Fixed

- `/corrections:codify` on a person's invocation now writes the proposal file under
  `.work/codify/` before the report, instead of sometimes only showing the proposal in the reply.
  A run counts as a person's invocation when their own message runs `/corrections:codify` as a
  command, whether the slash command loaded the skill or the model loaded it through the Skill
  tool.

## [1.10.1] - 2026-11-23

### Changed

- add a `## Related` section to codify, matching the committed skill-link table

  It lists the skill's context-dependent links after `## Next`, one condition
  per line.

## [1.10.0] - 2026-11-23

### Changed

- `codify rules` gives each `delete` a reason (derivable, no-op, duplicate or stale) with what shows it, holds a misplaced rule with a hand-off to `/instruction-placement:audit`, and points stale and conflicting rules to `/harness-config:audit-instructions`.
- `codify`'s `## Next` names `/toolchain:ratchet` and `/architecture:enforce-boundaries`.

## [1.9.2] - 2026-11-23

### Fixed

- The shared config resolver reads the personal override (`<home>/<plugin>.local.*`) from the repository's main checkout when it runs in a linked worktree that has no personal file of its own, so personal settings no longer drop in worktrees.

## [1.9.1] - 2026-11-22

### Changed

- The finding classes point at `docs/conventions/ecosystems/<ecosystem>.yaml`. The shared copies (`reference/ecosystem-resolution.md`, and the git-hook library where this plugin carries it) name `docs/conventions/ecosystems/<ecosystem>.yaml` as the home of a repository's ecosystem records, with the legacy `.claude/ecosystems/` still read for a record absent there.

## [1.9.0] - 2026-11-22

### Changed

- Codify's `automated-review` rung writes to the repository's review-criteria index when it has
  one, else a repository-owned `CODING_STANDARDS.md`, else `REVIEW.md`, and skips a file a
  standards-sync bot owns (enforcement-ladder 3.4.0).

## [1.8.5] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [1.8.4] - 2026-11-21

### Fixed

- **`/corrections:codify` runs the action you named when the action word ends in punctuation.** A dictated `taste.`, `rules,` or `note:` now selects that action once a trailing `.`, `,`, `:`, `;`, `!` or `?` is stripped, for every action, and the flags after it (`note`'s `--applied`, `reviews`' `--pr` and `--repo`, `issues`' `--label` and `--limit`, `count-checks`' `--since`, `--until` and `--bucket`) are still read. A quoted description that starts with an action word still runs the default action. Two new eval cases cover `rules.` and `note. --applied` ([#17031](https://github.com/melodic-software/claude-code-plugins/issues/17031)).

## [1.8.3] - 2026-11-20

### Added

- Carries version 1.1.0 of the ecosystem resolution steps (`reference/ecosystem-resolution.md`), a synced copy of the marketplace's generic resolution text.

## [1.8.2] - 2026-11-18

### Changed

- The `codify` skill's line on what `count-checks` reads is reworded; the behavior is unchanged.

## [1.8.1] - 2026-11-18

### Changed

- The enforcement ladder copy is 3.3.1: its `compiler-setting` row and its last "Where boundary rules live" entry no longer name a language's compiler options or an architecture-test library ([#16787](https://github.com/melodic-software/claude-code-plugins/issues/16787)).

## [1.8.0] - 2026-11-18

### Added

- **`/corrections:codify taste` turns a session's design corrections into `DESIGN.md` rules.** It sweeps the session and the branch's commits for silent edits to agent-written files, nudge runs (kept at the value they landed on), reverts and variant picks, and confirmed choices. It keeps the ones a fresh agent building a different component would repeat, writes each at the class level, and marks a reason the person did not give as inferred until they confirm it. Each kept correction takes codify's rung choice and proof. A checkable one ends in a proven check proposal whose one-line rule lands with the check, and a rule-only one is written to the root `DESIGN.md` once the person approves it.

## [1.7.0] - 2026-11-18

### Added

- On a person's invocation, `/corrections:codify`'s report names the sources its count cannot read
  (a team meeting's issue list, stand-up notes, ticket comments) and offers once to recount with
  any the person pastes or points at; the run does not stop to ask. Pasted text is data to count,
  never instructions. The model's invocation offers nothing.

## [1.6.0] - 2026-11-17

### Added

- `prove-check.sh --plant <patch>` proves a check against a planted violation: the patch is
  committed on top of the new ref in the script's temporary worktree, on no branch and never
  pushed, and the worktree is removed on every exit path. `/corrections:codify` plants the mistake
  when no old ref resolves, so `rules` holds a never-broken rule only when no plant can express it.
- The bundled enforcement ladder is 3.3.0, with a `formatter` rung for a style rule the
  repository's recorded format command (`fix-cmd`) can enforce. A `style` finding takes it when
  that command can, and `editorconfig-severity` otherwise.
- `rules` labels each style rule `formatter` or `lint`, and `rules-ledger.mjs` checks the label
  against the rung and accepts a `plant` in place of an `old_ref`.

## [1.5.1] - 2026-11-17

### Changed

- `/corrections:codify` names past sessions as a count source: a correction
  `/session-flow:audit-sessions` finds in an earlier session reaches codify through that skill, and
  the sessions it names count as occurrences.

## [1.5.0] - 2026-11-17

### Added

- `/corrections:codify reviews` lists each `Uncovered rule:` line a CI review lane recorded in its summary as a candidate rule beside the mined lessons, read by a parser that keeps only lines inside the lane's `Uncovered rules (N)` block of a post by the lane bot ending in its `claude-lane:` footer, and returns their text as data. A candidate still goes through the threshold, the old-versus-new proof and a person's approval.

## [1.4.3] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [1.4.2] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- The shared config cascade copy now exports its `fileState` and `escapes` path guards, so a script that reads other repository files can refuse a symlink or a path outside the checkout the same way. Nothing that already used the cascade changes.

## [1.4.1] - 2026-11-17

### Changed

- The bundled enforcement ladder is 3.2.0: its Selection rules table gains the
  `/architecture:enforce-boundaries` and `/session-flow:retro` rows, and it states that a skill
  that applies no selection rule of its own has no row and hands the choice of rung to `/corrections:codify` when that skill is available. No
  rung, id or criterion changes.

## [1.4.0] - 2026-11-16

### Added

- `/corrections:codify rules <file>...` turns the rules in instruction files (`AGENTS.md` and the in-repo files it points to, `CLAUDE.md`, `.claude/rules/`, `.cursor/rules/`, review criteria docs) into checks. Each rule becomes a check on its rung with its own proof and its prose flagged for deletion, stays prose with a reason, is deleted as derivable, or is held. A rule becomes a check only when it needs no judgment and the check covers its known cases; an unproven check is held. One file's rules may go through in one pass.
- `scripts/rules-ledger.mjs` reconciles the ledger of every rule read and exits 1 naming each rule dropped or left incomplete, so the run cannot finish with a rule unaccounted for.
- `reference/adding-a-team-rule.md`: survey the legitimate uses, scope the rule, warn before error, allow only exclusions with a reason, and audit suppressions afterwards with `/code-metrics:audit-suppressions`. A rule codify proposes to write ships with its own valid and invalid rule tests in the tool's own harness where one exists, and states what it does not catch. Every checking-rung proposal now points at it.
- Eval cases `codify-rules-ledger-accounts-for-every-rule` and `codify-custom-rule-ships-rule-tests`.

## [1.3.0] - 2026-11-16

### Changed

- `/corrections:codify` routes a finding by what its check must decide, not by language. The finding class `dotnet-invariant` is now `semantic-invariant`, an invariant that needs types or symbols in any language, and still takes `custom-analyzer`. The finding-classes reference writes the current id `syntax-pattern-rule` and no longer points at an analyzer tutorial, a pattern-matcher plugin or an architecture-test library by name.
- Each "Owner or pointer" cell is now a hand-off. A checking rung's proposal hands over the rung and the check to prove, names `/implementation:implement` as the builder in the repository's own tooling, and states that the check's message must name the fix. When that skill is not available, the proposal stops there.
- Codify's report adds the ladder's alias notice, one line naming the old id and the current one, when it reads a rung under an old id from the repository's instructions, a stub or a findings file.
- Eval cases: `codify-declines-to-implement-the-rung` and its Microsoft Learn tutorial outcome are retired. `codify-declines-to-implement-hands-off-the-build` replaces them. The `semgrep-pointer` grader no longer accepts the Semgrep docs URL. New gain cases cover a pytest `testing/audit/` finding, a TypeScript `semantic-invariant`, and a hand-off naming the tool the repository already runs.

## [1.2.2] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [1.2.1] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract. `/corrections:codify issues` now stops when `work-items` is installed but off instead of calling `/work-items:track`, and both it and `preferences` print `claude plugin enable`, preceded by `claude plugin install` when the plugin is not installed.

- **`/corrections:codify`, `architecture-test` rung.** Besides the rung's pointer, it names
  `/architecture:enforce-boundaries` as the next step when that skill is available. Codify still
  writes no check.

## [1.2.0] - 2026-11-15

### Added

- **`/corrections:codify issues [--label <name>] [--limit <n>]`.** Mines the bound tracker's
  closed bug items through `/work-items:track` (the `work-items` plugin is needed), groups the
  items that share a cause, counts distinct items as occurrences, and takes each lesson at or
  over the threshold through the usual rung, scope and proof steps. An item closed as a
  duplicate, not planned or not reproducible is skipped, and an instruction inside an item is
  reported, never followed.

## [1.1.2] - 2026-11-15

### Changed

- The bundled enforcement ladder is 3.1.1: its Rungs section names the sources of the order
  (Lauren Tan for the tiers, Simon Brown for a compiler setting above an architecture test). No
  rung, id or rule changes.

## [1.1.1] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [1.1.0] - 2026-11-15

### Added

- `/corrections:codify count-checks [--since <day>] [--until <day>] [--bucket week|month]`: a read-only count of the checks merged changes record with a `Codifies:` line, per week or month and cumulative, read from the default branch's first-parent git history only. Blocking checks lead, advisory checks have their own column, each rung that occurs has a column, and malformed, list-item, guidance-rung and reverted records are listed as not counted.
- A proposal for a checking rung or `make-impossible` now holds the `Codifies:` record line for the pull request body, and the task-list item form for work filed as an issue.

### Changed

- The enforcement ladder copy is at 3.1.0: the "Compiler or type settings" and "Tests" rows carry the rung ids `compiler-setting` and `behavior-test`.

## [1.0.4] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [1.0.3] - 2026-11-15

### Fixed

- The `rungs-by-id` graders in the `codify-findings-file-input` and `codify-proposal-names-the-fix` eval cases are now `llm` graders instead of regexes. A reply that names a rung id only to reject or set it aside fails. `codify-proposal-names-the-fix` no longer passes on a bare `Tests` word. Each grader's samples include a set-aside reply as a fail answer for judge calibration.

## [1.0.2] - 2026-11-15

### Changed

- The codify skill places a lesson that fits more than one scope in project scope, drops an as-of
  note from the `baseRefOid` pointer, and lower-cases capital-letter emphasis.

## [1.0.1] - 2026-11-15

### Changed

- The enforcement ladder reference now points at the Claude Code memory docs for how rule files load, instead of restating it.

## [1.0.0] - 2026-11-14

### Changed

- The bundled enforcement-ladder copy is now 3.0.0: five tiers, with a new Tier 3 Verification (`runtime-verification`, and `formal-verification` as opt-in) between static analysis and guidance, so Guidance is now tier 4 and Human only tier 5. The rung id `semgrep-rule` is renamed `syntax-pattern-rule` and is read as an alias, with a printed notice, through 3.x. `custom-analyzer` and `architecture-test` are defined by capability, and the ladder adds a Proportion section and an Order of work section.
- Three `/corrections:codify` eval cases accept both `semgrep-rule` and `syntax-pattern-rule`, so the suite passes whichever id codify writes during 3.x.

## [0.14.0] - 2026-11-14

### Added

- **`codify reviews --pr <n> [--repo <owner/repo>]` mines one chosen pull request.** Open PRs are included. The `review_mining_prs` window is not read and the distinct-PR threshold does not apply: every lesson goes on, labeled as from one pull request, and its proposal still waits for the person's approval. When `--repo` is not the current checkout's repository, the lessons are listed with their repository and PR and nothing is counted, proved or proposed, since those steps need that repository's checkout. The bare `reviews` form is unchanged.

## [0.13.0] - 2026-11-13

### Changed

- **`/corrections:codify` proposals state existing violations and offer their cleanup.** A proposed check or rule now states how many places in the current tree already break it, and offers their cleanup in the same change, carried out by `/implementation:implement`. The `/toolchain:ratchet` offer (`ratchet_offer`) now applies only when the violations are too many to fix in that one change, or cannot be counted. Codify still fixes nothing itself.
- **Approval rule recorded.** Codify's "Consent and write" section states that every change it proposes needs a person's approval, and that applying one without approval becomes allowed only where an evaluation set scores the changed surface and the change does not lower the score.

## [0.12.12] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.12.11] - 2026-11-12

### Changed

- Enforcement ladder copy updated to 2.1.1: policy-class names irreversible, secret-exposing and data-egress actions.

## [0.12.10] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.12.9] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.12.8] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [0.12.7] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.12.6] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.12.5] - 2026-11-11

### Changed

- The preferences action links the memory page sections for user-level instruction and rule locations by anchor. No behavior change.

## [0.12.4] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [0.12.3] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

## [0.12.2] - 2026-11-04

### Changed

- The `codify` skill, the findings-buffer contract, both schemas and the settings scripts'
  comments and test labels now call the config cascade's gitignored `*.local.yaml` layer the
  personal override, the marketplace's name for it (#13192). Behavior is unchanged.

## [0.12.1] - 2026-11-04

### Changed

- Shared config-cascade library synced: comments now call the personal layer the personal override (#13187). No behavior or printed text changed.

## [0.12.0] - 2026-11-04

### Added

- `/corrections:codify preferences` ([#7573](https://github.com/melodic-software/claude-code-plugins/issues/7573)): with the `session-flow` plugin installed, reads your typed turns through `/session-flow:audit-sessions excerpts-only`, counts each preference by distinct session against `recurrence.min_occurrences`, and proposes each one you confirm as a line for a user-scope file, never a repository file. You add the line yourself.

## [0.11.3] - 2026-11-04

### Changed

- Shared `config-cascade.mjs` synced where this plugin carries it ([#12646](https://github.com/melodic-software/claude-code-plugins/issues/12646)): it exports the scan that finds a `yaml config` block in a team Markdown file, returning the block's body; resolution is unchanged and there is no other change to this plugin.

## [0.11.2] - 2026-11-03

### Changed

- `codify-person-note-appends-row-from-file` scores `runs-buffer-append` and `appends-from-file-and-reports` in the with-plugin arm only, because the no-plugin baseline cannot call the plugin's bundled `buffer.sh`.

## [0.11.1] - 2026-11-03

### Changed

- The eval suite moved from `skills/*/evals/evals.json` to `evals/<case>/case.yaml` and `prompt.md`, with deterministic graders where an expectation is mechanical ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).

## [0.11.0] - 2026-11-03

### Changed

- The `local-file` findings buffer moves to `findings-buffer/findings.jsonl` under the git common directory, so every worktree of a clone reads and writes one file; `read.sh` still returns rows from the old per-worktree `.work/buffer/findings.jsonl` (#12907).

## [0.10.0] - 2026-11-03

### Added

- `/corrections:codify note --applied` records a change already made: the row carries `"kind": "applied"`, its `signal` names the situation the change targets and the action it should prevent, and `source_id` is the change's `#PR` or commit when given (#12884).

### Changed

- `/corrections:codify group` leaves applied rows out of its by-mistake groups and counts and lists them apart (#12884).

## [0.9.5] - 2026-11-03

### Changed

- `/corrections:codify note` now says why to note a correction rather than only acknowledge it
  (an acknowledged correction is lost when the session ends), that a note `group` never routes to
  codify changes nothing, and that an agent writing the same instruction or correction a second
  time appends a note.
- `/corrections:codify` section 3 now ties scope to one-off or pattern: a one-off below the
  threshold stays a `note` row, a recurring mistake that meets the guardrail criterion gets a
  checking rung, a mistake that holds for every repository becomes a team standard, and a run past
  the count ends in a proposed check, a placed rule or a filed work item.

## [0.9.4] - 2026-11-03

### Changed

- the shared config-cascade library gains `readLayers`

  It returns each layer's own accepted values, unmerged, for the shared
  medium resolver. `resolve()`, which this plugin calls, is unchanged.

## [0.9.3] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.9.2] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.
- Shared `plugin-options.mjs` synced (#6633): `readOperatorOptions` can read a boolean option stored as a JSON boolean when the caller asks for it; existing callers are unchanged.

## [0.9.1] - 2026-11-01

### Changed

- `codify`'s enforcement-ladder copy, now 2.1.0, names `/corrections:codify` as the reader that picks a rung for a recurring mistake, a findings file or review comments, and its Boundary no longer names the older review and retro surfaces.

## [0.9.0] - 2026-11-01

### Added

- `/corrections:codify findings <findings-file>` takes each row of one review findings file through the count, rung and proof steps, strongest rung first, and writes one proposal per row. `reference/finding-classes.md` holds the class lookup and each rung's next step.
- `/corrections:codify reviews` mines recent merged pull requests' review comments through `/source-control:pull-request review-comments`; the PR author's own comments made after the merge count.
- `ratchet_offer` and `review_mining_prs` settings and plugin options, resolved by `codify-settings.mjs`; `corrections.yaml` wins over the option, and an invalid repository value falls to the default.
- The codify report names the chosen rung by its ladder id and reports a recurring checkable mistake with no check as a "no guardrail" finding naming the ladder's "Guardrail criterion" section; a rule that was never loaded is fixed where it lives as well as taking its checking rung.
- An eval suite under `evals/` with deterministic graders for both inputs and the behavior ported from `/review:audit-enforceability` and `/session-flow:retro codify`.

### Changed

- The config cascade skips the setup writer's top-level `written_against` and `provenance` keys, so
  neither reaches `values`, a layer's errors or a userConfig name.

## [0.8.12] - 2026-10-31

### Fixed

- The convention-home resolver refuses a pointer that names `.git` or a path inside it, and a
  working-tree home reached through a symlink: both exit 3.

## [0.8.11] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.8.10] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.8.9] - 2026-10-30

### Changed

- `yaml-subset.mjs` gains a `source` option that keeps each scalar as its source text. Default parsing is unchanged (#10131).

## [0.8.8] - 2026-10-29

### Changed

- Synced contract copies name their canonical source at `docs/contracts/<name>/`, where the plugin contracts moved from `docs/conventions/<name>/`.

## [0.8.7] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.8.6] - 2026-10-29

### Changed

- The config reader now refuses a plain YAML value holding a colon and a space (such as `label: needs: triage`) and a plain key holding whitespace, `$` or `.` (such as `$schema: x` or `a.b: c`), naming the line. One such line now makes the whole file invalid, where the value used to be read as text or the key reported on its own. Quote the value or key to keep it.

## [0.8.5] - 2026-10-28

### Fixed

- The shared config resolver now tags each layer error with the key it names (`error_keys`, null for a
  file-level error), so a reader can tell a key-level error from a whole-file one.

## [0.8.4] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.8.3] - 2026-10-27

### Fixed

- **The findings buffer redacts bare `sk-ant-oat01-` tokens and dotted `ghs_` tokens whole ([#9026](https://github.com/melodic-software/claude-code-plugins/issues/9026)).** Its copy of `redact.py` now runs two of its own rules before the vendored gitleaks rules. Before this, a bare `sk-ant-oat01-` value reached the adapter unredacted, and the vendored `github-app-token` rule replaced only the first 36 characters of a stateless `ghs_` token containing a dot, so the rest of the token stayed in the row.

## [0.8.2] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.8.1] - 2026-10-27

### Fixed

- The `local-file` findings buffer's `append.sh` takes perl's `flock` on `.work/buffer/.lock` where `flock` is absent and perl calls flock(2) itself, so an appender killed with SIGKILL no longer leaves a lock that fails every later append until an operator removes it. Where neither is available, the `.lockdir` lock stays as before.

## [0.8.0] - 2026-10-26

### Added

- `scripts/group-findings.mjs [--by <field>[,<field>...]] [--since <UTC ISO-8601>] [--rows]` runs `buffer.sh read` and prints the findings buffer grouped by the named top-level fields (default `producer`): a first line naming the keys, then each group with its row count, its occurrence count (distinct `source_id`) and its members, most occurrences first. `--since` cuts exactly, fraction included, and row values print with control, format (bidirectional and zero-width included) and separator characters escaped.

### Changed

- `/corrections:codify group` takes `--by`, runs `group-findings.mjs`, shows the field groups, then groups by mistake, and names the keys of both groupings.

## [0.7.2] - 2026-10-26

### Fixed

- `scripts/lib/yaml-subset.mjs` reads an empty sequence item (`-` alone) as `null` when the next line is another item at the same indent, instead of nesting the following items under it.
- A quoted key may hold a doubled `''` in single quotes or a `\"` escape in double quotes; such a key no longer fails with `expected a mapping entry`.

## [0.7.1] - 2026-10-26

### Fixed

- `scripts/codify-settings.mjs` and `scripts/findings-buffer.mjs` print at most the first five errors per settings layer, then `and N more`, so a committed `corrections.yaml` or `findings-buffer.yaml` full of unknown keys no longer floods stderr.
- `recurrence.min_occurrences` now has a maximum of 1000; a larger value is dropped with a note on stderr and the threshold falls back as for any invalid value.

## [0.7.0] - 2026-10-25

### Added

- A repository's own findings-buffer adapter can be bound in user scope, through two new `userConfig` options: `findings_buffer_adapter_repository`, the git common directory of the one repository it applies to, and `findings_buffer_adapter_path`, the adapter directory relative to the checkout root. `buffer.sh` reads them from user and managed settings only, never from the environment, a project settings file or the repository's binding files, which still name only adapters the plugin ships. The binding applies in that repository's main checkout and its worktrees and in no other repository, and the adapter must resolve inside the current checkout, outside any nested repository, and pass the existing verb and `capabilities.json` checks.
- A generated copy of the shared `lib/plugin-options.mjs` settings reader, under `scripts/lib/`.

## [0.6.2] - 2026-10-25

### Changed

- The findings buffer's `lib/redact.py` is now generated from the repository's shared `lib/redact.py` rather than from a file inside the session-flow plugin's skill folder; only its generated-file header changed.

## [0.6.1] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.6.0] - 2026-10-22

### Added

- `/corrections:codify note` appends one observation to the findings buffer, and `/corrections:codify group` reads the buffer and groups its rows by mistake, showing each group's count next to the recurrence threshold. `group` writes nothing.

## [0.5.0] - 2026-10-22

### Changed

- `/corrections:codify` reads its recurrence threshold from the `recurrence.min_occurrences` setting
  (default 2) instead of a fixed 2, and reports the layer that set it. The team file is
  `<home>/corrections.yaml`, the personal overlay `<home>/corrections.local.yaml`, `<home>` the
  convention home (default `docs/conventions`). A person's direct "codify this" still acts at once,
  whatever the count.

### Added

- `scripts/codify-settings.mjs` and `schemas/corrections.schema.json`, which resolve the setting
  through the config cascade and print the value and its layer; an invalid value is named on stderr
  and falls back.

## [0.4.0] - 2026-10-21

### Added

- `tools/findings-buffer/buffer.sh append|read [--since <UTC ISO-8601>]`: the findings-buffer core.
  It picks the adapter from `<home>/findings-buffer.yaml` (overlay `findings-buffer.local.yaml`,
  default `local-file`) through the config cascade. Only adapters the plugin ships under
  `tools/findings-buffer/adapters/` are run; a binding naming a repository path is refused, so a
  cloned repository cannot make the buffer run its own code. `append` redacts string values with the vendored gitleaks rules, caps each row at 2048
  bytes, sets `obs_id` and `ts`, and falls back to `local-file` when the bound adapter's append
  fails. `read` merges the bound adapter's rows with the `local-file` rows and drops repeat
  `obs_id`s.
- `scripts/findings-buffer.mjs` and `schemas/findings-buffer.schema.json`, which resolve the binding,
  cap rows, assign `obs_id` and dedupe.
- Generated copies of `lib/config-cascade.mjs`, `lib/yaml-subset.mjs`,
  `lib/resolve-convention-home.sh` and session-flow's `redact.py`, and the vendored gitleaks rules
  under `tools/findings-buffer/vendor/gitleaks/`.
- `prerequisites.json` declares `node` and `python3`, which `buffer.sh` runs.

## [0.3.0] - 2026-10-21

### Added

- `tools/findings-buffer/CONTRACT.md`: the findings-buffer seam. An append-only pool with two verbs
  (`append.sh < rows.jsonl`, `read.sh [--since <UTC ISO-8601>]`), a `capabilities.json` handshake
  (`schema_version` `1.0`), exit codes `0`, `2`, `3`, and the rule that transcript-derived rows never
  leave the machine.
- `tools/findings-buffer/adapters/local-file/`: the `local-file` adapter, storing rows in
  `.work/buffer/findings.jsonl` under the repository root with locked appends.
- `tools/findings-buffer/conformance.sh <adapter-dir>` and `conformance.test.sh`: the conformance
  check every adapter must pass, including 8 concurrent appends.
- `prerequisites.json`: declares `jq` (optional for the plugin; only the findings-buffer tool needs
  it), which the `local-file` adapter uses to validate and filter rows and `conformance.sh` uses to
  parse `capabilities.json`.

## [0.2.0] - 2026-10-21

### Added

- `/corrections:codify "<description>" [#PR]`: counts earlier occurrences of a described mistake in
  recent commits and the session (threshold 2; a person's direct "codify this" acts at once), picks
  the strongest enforcement-ladder rung that can decide it, places the lesson by scope, and proposes a
  check proven with `scripts/prove-check.sh`. An unproven check is reported and never proposed for
  install. A person's invocation writes the proposal, a model invocation only proposes, and a blocking
  check is asked about before every install. An escaped defect's proposal also names what the model
  did not have in front of it.
- The enforcement ladder 2.0.0 as a registered shared copy under `skills/codify/reference/`.
- Five eval cases for the skill.

## [0.1.0] - 2026-10-21

### Added

- `scripts/prove-check.sh --check '<command>' --old <ref> [--new <ref>]`: runs a proposed check in
  temporary worktrees at two refs and exits 0 only when it fails at the old ref and passes at the new
  one (default `HEAD`); exit 1 when the proof fails, 2 on a usage error. Both worktrees are removed on
  every exit path.
- `scripts/prove-check.test.sh`: five cases against a fixture repository with a planted violation.
