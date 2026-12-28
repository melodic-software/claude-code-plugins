# Changelog

All notable changes to the `skill-quality` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [1.5.19] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [1.5.18] - 2026-12-26

### Fixed

- Remove a personal account handle from the recorded owner-decision note in the invocation probes reference.

## [1.5.17] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [1.5.16] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/references/plugin-reconfiguration.md`, `lib/resolve-convention-home.sh`.

## [1.5.15] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- The awk and jq programs of `check-listing-budget.sh` and `check-evals-quality.sh` are in their own files. The checks exit 2 and name the file when one cannot be read.

- Prepared plugin runtime and tooling for build-time bundle assembly and dual-manifest cutover (ADR 0156).

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- Update `INVOCATION_RUBRIC` and skill-check references from `docs/contracts/invocation-mode/README.md` to `lib/references/invocation-mode.md`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

## [1.5.14] - 2026-12-24

### Changed

- `check-skill.sh` counts the listing cap in code points in every locale, finds `metadata.category` at any position and ends a code fence only at a line with the same marker, at least the opening length and no other text, and does not take a one-line code span in three backticks for a fence; `measure-invocation.sh` treats a quoted `disable-model-invocation: "true"` as true.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.
- `check-skill.sh` exits 2 when one of its awk programs is missing.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [1.5.13] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [1.5.12] - 2026-12-23

### Changed

- `/skill-quality:check` warnings about a judging step without a fresh-context check now add: drop the review when the step comes before completion.

- Speed up the skill gate and the invocation-probe scorer, with unchanged results.

### Fixed

- The fresh-context warning of `/skill-quality:check` and its guide now say to keep a review before completion that guards a merge, a security finding, a destructive, irreversible or outward-facing action, or untrusted input, or that produces the skill's own deliverable. Other reviews before completion are dropped.

## [1.5.11] - 2026-12-23

### Changed

- The metadata registry says that nothing reads `discipline-batch` and `discipline-batch-rank` since the `sweep-all` skill was retired.

## [1.5.10] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [1.5.9] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [1.5.8] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [1.5.7] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [1.5.6] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [1.5.5] - 2026-12-16

### Changed

- Setup skill wording: bare "never" and "do not" lines now state the positive rule they meant (for example "run it without asking when the action is given", "report it resolved only after the rerun probe passes", "propose and write only keys the schema lists"), without loosening any rule.

## [1.5.4] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope, so the model reads the exception the rule meant rather than an absolute ban, without loosening any rule.

## [1.5.3] - 2026-12-15

### Changed

- The invocation-probes reference says how to run emitted probe cases in the marketplace repository's CI, and what the fire rates in the job summary count.

## [1.5.2] - 2026-12-14

### Changed

- **Fewer, sharper eval cases.** Removes 2 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [1.5.1] - 2026-12-08

### Fixed

- `/skill-quality:setup check` now resolves the skills root the same way `/skill-quality:check` does (configured root, project `.claude/skills`, then the git toplevel's `.claude/skills`), so setup no longer passes a root the checker cannot use.

## [1.5.0] - 2026-12-04

### Added

- `check-listing-budget.sh` counts the plugin workflows beside a `skills` root (`workflows/*.js`, each as its `meta` `description` and `whenToUse`) in the aggregate, and prints a `WARN:` for each workflow whose combined listing text is over the `description_warn` setting.

### Fixed

- `check-listing-budget.sh` measures in code points under every awk, as `check-skill.sh` does, including an awk that reads UTF-8 whatever the locale, counts a root given twice under two spellings once while still finding the workflows beside the later spelling, counts a `workflows` directory reached through a symlink once, and is not misled by an exported `CDPATH`.
- `check-listing-budget.sh` ends a workflow's `meta` block at the brace that closes it, whatever follows on that line, reads only its top-level keys, and notes a value that continues past its string literals (a method call, a ternary) instead of under-counting it silently.

## [1.4.6] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [1.4.5] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [1.4.4] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone.

### Fixed

- `check-skill.sh` vendor byte-identity check (check 8) no longer fails a change to a dotfile under `vendor/`, such as its `.markdownlint-cli2.jsonc`: dotfiles are local tool config, already outside the content the upstream-sha hash covers.

## [1.4.3] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [1.4.2] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [1.4.1] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [1.4.0] - 2026-11-28

### Changed

- Lowered `check-skill.sh` check 30 default `description_warn` threshold from `419` to `350` characters (schema, README, and test suite updated); `description_target` stays `250` and fixed `1,024`-character cap is unchanged.
- Updated `reference/invocation-probes.md` to document the recorded owner-approved exception (#19475 / #19592) under which the three unmeasurable `code-metrics` skills shipped trimmed below `419` characters, noting that frozen probes showed no regression but cannot certify an unmeasurable cut.

## [1.3.2] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt; no behavior change.

## [1.3.1] - 2026-11-28

### Changed

- Trimmed `/skill-quality:check` frontmatter description (382 -> 290 chars) while preserving all four gate actions (`check`, `validate-evals`, `listing-budget`, `measure-invocation`), `/evals:validate` pointer, and non-authoring/non-model-eval exclusions.

## [1.3.0] - 2026-11-27

### Changed

- `check-skill.sh` check 12 now exempts `disable-model-invocation: true` skills from requiring `Use when:` phrasing, warns when they carry trigger phrasing or exceed 150 chars, and check 3 skips `disable-model-invocation: true` skills while downgrading lexically covered trigger drops to `INFO`.
- Slimmed `/skill-quality:setup` description to a 147-char one-line summary and removed `skill-quality:setup` from `probes/check.json` competitors.

### Fixed

- `measure-invocation.sh` warns in `validate` and skips `disable-model-invocation: true` competitors in `score` so user-only skills never compete in model auto-invocation.

## [1.2.2] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [1.2.1] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [1.2.0] - 2026-11-26

### Changed

- **`check-skill.sh` check 27 checks every routing section against the skill-bodies rule.** A `## Next` bullet now warns when it names more than one skill, has no `<result>:` lead, is the only bullet, or routes an unsure reader to `/session-flow:workflow`; the two-to-four bullet cap is gone. `## Related` warns on a bullet not in `<condition>: /plugin:skill` form, `## See also` on any skill token, and the description on an existing skill named without its slash.

## [1.1.32] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [1.1.31] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [1.1.30] - 2026-11-24

### Changed

- `/skill-quality:check` now carries a `## Related` section that lists the skills to reach for in
  nearby situations, one condition per line.

## [1.1.29] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [1.1.28] - 2026-11-19

### Changed

- `measure-invocation.sh`'s no-resolvable-probe error says the seed probes name skills of the marketplace checkout this plugin ships from, without naming the publisher.

## [1.1.27] - 2026-11-19

### Changed

- Two `check-skill.sh` comments, the README's frontmatter and line-cap rows, and the `setup` skill's fresh-session note state the check's own rule and point at the docs section instead of restating the upstream command-name alias, frontmatter-parse, saved-value or line-count behavior.

## [1.1.26] - 2026-11-18

### Changed

- `skills/check/SKILL.md` `validate-evals` step 3 runs any available JSON-schema validator without naming a specific tool ([#16801](https://github.com/melodic-software/claude-code-plugins/issues/16801)).

## [1.1.25] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [1.1.24] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [1.1.23] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [1.1.22] - 2026-11-16

### Fixed

- The `## Next` operative-phrasing check also flags `are enabled` and a negated gate (`is not enabled`, `when not enabled`).

## [1.1.21] - 2026-11-16

### Changed

- The `## Next` operative-phrasing check also flags an enabled-wording gate (`is enabled`,
  `if enabled`, `when enabled`, as whole words), the gate shape the seam-phrasing contract now uses.

## [1.1.20] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

## [1.1.19] - 2026-11-15

### Changed

- `check` and `setup` text drops all-caps emphasis, and the check-20 warning for an injected command without a `|| <fallback>` now links the upstream page on how an injected command fails instead of calling that behavior undocumented.

## [1.1.18] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [1.1.17] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [1.1.16] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.10.2] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [1.1.15] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.1.14] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.1.13] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [1.1.12] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.1.11] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

### Fixed

- Check 29 no longer warns on a bare `#N` whose block also cites N upstream (as `owner/repo#N` or an `/issues/N` or `/pull/N` URL), so a pointer record without an as-of date or recheck trigger can name its upstream bug by number. A block with an as-of date and recheck trigger stays exempt.

## [1.1.10] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- Eval cases that graded the removed reconfiguration wording now grade the decisions: the native configure route, the option key and value, a pointer at the convention, no uninstall, and the fresh-session recheck.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [1.1.9] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.1.8] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.1.7] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.1.6] - 2026-11-11

### Changed

- The setup and check skills point at the live plugins reference, skills, and markdownlint-cli2 README sections for option substitution, `skillOverrides`, the `disable-model-invocation` default and config discovery, and no longer restate the listing budget's inputs. No behavior change.

## [1.1.5] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.1.4] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [1.1.3] - 2026-11-09

### Fixed

- **A prompt.md-only eval case now counts for `--require-evals`.** A plugin suite case with no `case.yaml`, whose `prompt.md` front matter tags the skill, satisfies the evals requirement, as the check's own rule says.

## [1.1.2] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [1.1.1] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

## [1.1.0] - 2026-11-06

### Added

- `measure-invocation.sh emit-plugin-eval` reads a `plugin_eval_runs` setting from `skill-quality.yaml` (then `skill-quality.local.yaml`) in the convention home for the runs per emitted case. The default stays 3, `--runs N` still beats the setting, and an INFO line names the resolved value and its layer.

## [1.0.9] - 2026-11-06

### Fixed

- `/skill-quality:check`: the check 18 Gotchas entry says which fenced shell blocks count as a precompute opportunity, so a reader no longer has to open the checker's source to find out.

## [1.0.8] - 2026-11-06

### Fixed

- Check 21 (fresh-eyes declarations) now also matches the completion gate a self-check closes, "called done" or "calling it done", so a step where the maker reads its own output back before the work is called done WARNs unless a fresh-context judge is declared nearby. It matches the gate phrase, not "read back", which far more often names a mechanical read of written data.

## [1.0.7] - 2026-11-06

### Changed

- The check and setup `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Eleven of the thirteen legacy cases become twelve new cases. Check case 1 splits into `ck-check-gate-fail-verbatim` (the gate runs on a scaffolded skill, reports FAIL and quotes the broken-reference line as printed, with the warnings after it) and `ck-check-missing-skill-not-fabricated` (a missing skill is reported, not given invented results). The other new cases are `ck-validate-evals-reports-json-path` (a schema violation is named by its JSON path and no eval case runs), `ck-validate-evals-absent-not-failure` (a skill with no `evals.json` is not a validation failure; it merges check cases 2 and 3), `ck-broken-ref-hand-verify` (the cited line is read before any fix), `ck-declines-skill-authoring`, `ck-outside-git-degrades`, `ck-precompute-warn-advisory`, `ck-cross-skill-invocation-doctrine`, `ck-verb-contract-fail-blocks`, `ck-measure-invocation-both-splits` (both splits' rates from a scaffolded probe set, reported as a lexical floor) and `su-check-non-default-root-headless-route` (a non-default root is verified and the `skills_root` change goes through `claude plugin configure`). Setup cases 1 and 3 were already covered by `su-check-default-root` and `su-check-missing-root-routes-to-configure`, which gain graders that nothing is written and no directory is created. Both `evals.json` files are deleted.

## [1.0.6] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [1.0.5] - 2026-11-04

### Changed

- The schema description now calls `<home>/skill-quality.local.yaml` the personal override, the
  marketplace's name for the config cascade's gitignored layer (#13192). Behavior is unchanged.

## [1.0.4] - 2026-11-04

### Fixed

- `check-listing-budget.sh`: a `disable-model-invocation` spelled `yes`, `on` or `1`, in any letter
  case, now leaves the listing estimate as `true` does, so such a skill no longer overstates the
  aggregate.
- `check-skill.sh`: `disable-model-invocation` accepts `yes`, `no`, `on`, `off`, `1` and `0` in any
  letter case, as the skills page does, so the two checks agree on those spellings.

- `check-skill.sh`: the invalid and quoted `disable-model-invocation` errors list every spelling the
  check accepts, in any letter case, instead of only `true` and `false`.

## [1.0.3] - 2026-11-04

### Changed

- Invocation probes reference: records that contested probes and cross-plugin rivals did not make four `architecture` skills' description controls drop.

## [1.0.2] - 2026-11-03

### Changed

- `measure-invocation.sh validate` prints one WARN per probe file naming every competitor that is
  not from the file's own plugin, and one INFO line giving the total and the reason, in place of a
  WARN per competitor. It drops each skill's `listing` and query-split INFO lines from the default
  output. `--verbose` restores both, byte for byte. The warning count, exit codes and every other
  WARN, FAIL and INFO line are unchanged. Over this repository's 67 probe directories, default
  stderr falls from 214,393 to 57,595 bytes.

## [1.0.1] - 2026-11-03

### Changed

- `check`: the `## Next` stage-bearing rule's comments, README entry and quiet-case test name `interview`, the session-flow workflow's renamed stage 1, where they named `contract`; which stages warn is unchanged (#12663).

## [1.0.0] - 2026-11-03

### Removed

- The `check-prerequisites` skill is gone. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`. The skill gate `check` stays.

## [0.34.6] - 2026-11-03

### Changed

- `check-skill.sh` honors `PLUGIN_TEST_DEADLINE` in check 7: a script test not started by that time never starts and prints a `SKIP` line naming it. With no failure the run ends `INCOMPLETE` at exit 3, never `PASS`. With the variable unset, every script test runs as before.

## [0.34.5] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.34.4] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.34.3] - 2026-11-02

### Fixed

- **measure-invocation:** the emitted README and the reference example put live cases under `probe-evals/<plugin>`, which git ignores, instead of `.work/`, which `claude plugin eval --eval-dir` refuses.

## [0.34.2] - 2026-11-02

### Fixed

- **measure-invocation:** `emit-plugin-eval` now writes a `plugins:` line into each case that loads the target plugin and every competitor's plugin, so a description competes against its cross-plugin rivals instead of firing alone, and it exits 2 when a competitor's plugin directory is missing or the out-dir sits outside the repository root. The probe template now allows cross-plugin rivals in a set meant for live runs.

## [0.34.1] - 2026-11-02

### Fixed

- The `ve-new-evals-route-to-suite` case drops its `skill-fired` grader. `/skill-quality:check`'s description routes new eval cases to `/evals:validate`, so the right answer need not fire the skill; the case's other graders grade that routing.

## [0.34.0] - 2026-11-02

### Added

- `check-skill.sh` check 30 reads two settings from the repository's convention home: `description_target` (default 250) and `description_warn` (default 419). It reads the team file `<home>/skill-quality.yaml`, then the personal `<home>/skill-quality.local.yaml`, and a later file wins key by key. A description above the target prints an INFO line, and one above the warn threshold warns. The 1,024-character field maximum stays a fixed FAIL (check 2b). The README's `## Settings` section lists the keys, and `schemas/skill-quality.schema.json` validates them.

### Changed

- Check 30's description warning names the `description_warn` setting and the file it came from, instead of "Pocock's measured max".

## [0.33.0] - 2026-11-01

### Changed

- `check-skill.sh` check 3 now tracks unquoted `Use when` triggers. It splits the `Use when` clause of `description` and of `when_to_use` at commas, and warns when an item from the base ref is gone. Before, check 3 tracked only single-quoted phrases.
- `check-skill.sh` check 12 no longer warns that `Use when` triggers are not single-quoted, because check 3 now covers unquoted triggers.

## [0.32.2] - 2026-11-01

### Changed

- The `check` invocation probe `pos-train-04` and its listing-overlap baseline word the sample skill location without a cross-plugin skill path; it keeps the same words, so its score is unchanged.

## [0.32.1] - 2026-11-01

### Added

- `measure-invocation.sh validate` prints a WARN for each probe competitor whose id is not from the probe file's own plugin. Probe sets should list same-plugin competitors only, so that a rewrite in another plugin cannot move a probe's score. The WARN never fails `validate`.

## [0.32.0] - 2026-11-01

### Added

- `check-skill.sh` check 30 WARNs when a SKILL.md is above the 5,000-token router cap, estimated
  from the whole file at 4 characters per token, and prints the estimate as INFO otherwise. The
  WARN never fails the run
  ([#11955](https://github.com/melodic-software/claude-code-plugins/issues/11955)).

## [0.31.19] - 2026-11-01

### Added

- Frozen description-trigger probes for `check-prerequisites` under `probes/` ([#6591](https://github.com/melodic-software/claude-code-plugins/issues/6591)).

### Changed

- The `check` description drops its quoted trigger list and action reference for one trigger per capability, 1013 to 382 characters, keeping the `/evals:validate` pointer for new eval cases. In held-out trigger probes on Opus, positive queries fired in 24 of 24 runs (20 of 24 before), and negative queries stayed quiet in 21 of 24 runs, the same as before.
- The `check-prerequisites` description is shorter, 328 to 258 characters. In held-out trigger probes on Opus, positive queries fired in 24 of 24 runs, as before, and negative queries stayed quiet in 18 of 24 runs (19 of 24 before), within the 5-point margin and with no new false-firing query.

## [0.31.18] - 2026-11-01

### Changed

- Check 14 accepts a plugin suite case as a skill's evals: under `--require-evals`, a skill with no `evals/evals.json` passes when a case under its plugin's `evals/` tags it, in its `prompt.md` front matter (where the evals.json converter writes the tag) or in a single-file `case.yaml`. Converting a plugin's evals no longer fails the next change to one of its skills.

- The plugin description calls the `evals.json` schema check and lint legacy, for per-skill files not yet converted, and points new eval cases at the plugin suite format that `/evals:validate` checks.
- `/skill-quality:check validate-evals` no longer says check 14 fails a skill whose only evals are suite cases; under `--require-evals` it passes when a case in the plugin's `evals/` lists the skill's directory name in a one-line `tags: [...]`. The README's check 14 line says the same.
- `/skill-quality:check`'s description calls the `validate-evals` target a legacy `evals/evals.json` and points new cases at `/evals:validate`, so the listing no longer steers authors to write the JSON file.

### Fixed

- `measure-invocation.sh emit-plugin-eval` README and `reference/invocation-probes.md` add `Agent` to the probe run line, now `--disallow-tools Read Glob Grep Agent`. After the skill loaded, the agent handed the task to a subagent that outlived the 300-second run timeout, and those timed-out runs made every probe side INVALID.

## [0.31.17] - 2026-11-01

### Fixed

- `measure-invocation.sh emit-plugin-eval` README and `reference/invocation-probes.md` run the emitted probe cases with `--disallow-tools Read Glob Grep`. In the empty run workspace the agent otherwise searched outside it, and those denied calls made every probe run INVALID.

## [0.31.16] - 2026-10-31

### Changed

- `/skill-quality:check validate-evals` says it reads only the skill-creator file a skill may still carry, and points new evals at `case.yaml` cases in the plugin's `evals/` directory, written by `/evals:design` and checked by `/evals:validate`. The plugin's first eval case, `ve-new-evals-route-to-suite`, covers that pointer.

## [0.31.15] - 2026-10-30

### Changed

- `/skill-quality:setup`: the reconfiguration guidance names `claude plugin configure skill-quality@<marketplace> --values-stdin` as the preferred headless route and keeps the `claude plugin install --config` rerun as its fallback for a Claude Code release before 2.1.285, with the four caveats the plugin-reconfiguration convention requires.

## [0.31.14] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.31.13] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.31.12] - 2026-10-29

### Fixed

- **`check-skill.sh` no longer pipes into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). The mutate and read-only description checks, the moved-trigger check and the `metadata.category` note read their input from a here-string or process substitution, so under `set -o pipefail` a match can no longer read as a miss when grep exits before the producer finishes writing.

## [0.31.11] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.31.10] - 2026-10-29

### Changed

- `CHECK_SKILL_SKIP_SCRIPT_TESTS=1` skips check 7, the skill's `scripts/*.test.sh`, with a note

  The repository's `scripts/check-affected.sh` sets it without `--tests`, so the pre-push hook's lint tier no longer runs a changed skill's script suites; the test tier and CI's test lanes still run them. On a babysit-prs change that was `engine.test.sh`, most of the hook's time.

## [0.31.9] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.31.8] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.31.7] - 2026-10-27

### Changed

- The `mcp-tools:audit` seed probe and its baseline rows move to the `mcp-tools` plugin's `probes/`, so no file under this plugin's `probes/` holds a path into another plugin ([#9927](https://github.com/melodic-software/claude-code-plugins/issues/9927)). `probes/baselines/listing-overlap.json` keeps the `skill-quality:check` rows unchanged. `reference/invocation-probes.md` and the `check` skill name where each seed probe set now lives and say to compare a plugin's score against that plugin's baseline; `score`'s no-resolvable-probe error no longer names `plugins/mcp-tools/...` as a seed path.

## [0.31.6] - 2026-10-25

### Changed

- `measure-invocation.sh score` reads a competitor's listing from `plugins/<plugin>/skills/<skill>`, derived from its `plugin:skill` id, so a probe file needs no `competitor_dirs` entry and holds no path into another plugin ([#9927](https://github.com/melodic-software/claude-code-plugins/issues/9927)). An explicit `competitor_dirs` entry still overrides the derived path, for a rival outside the `plugins/` tree; a competitor whose derived directory does not exist still fails the run. The seed probes drop their now-redundant entries.

## [0.31.5] - 2026-10-25

### Changed

- The settings-token baseline is empty: its one row, for `/evals:plugin-eval`, is gone now that the skill states the fallback for its settings token, so every settings token used as a condition with no fallback fails check 31 when this marketplace checks its own skills.

## [0.31.4] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.31.3] - 2026-10-23

### Fixed

- `measure-invocation.sh emit-plugin-eval` now allows `Read`, `Glob` and `Grep` beside `Skill` in each emitted `prompt.md`, so an exploratory read is no longer a denial that marks the run INVALID. `reference/invocation-probes.md` notes that emitted runs need `--keep-temp` for the validity gate's trace checks ([#9457](https://github.com/melodic-software/claude-code-plugins/issues/9457)).

## [0.31.2] - 2026-10-22

### Changed

- The evals schema's `id` description now says to give a new case a slug id (its kebab-case name) rather than the next integer, so parallel pull requests never claim the same id ([#8464](https://github.com/melodic-software/claude-code-plugins/issues/8464)).

## [0.31.1] - 2026-10-22

### Fixed

- run a skill's script tests only inside the current repository

  Check 7 runs a skill's `scripts/*.test.sh` only when the git work tree the
  check was started from tracks the test file, or holds it untracked and not
  ignored in a skills root that already has a tracked file (a new skill not
  committed yet), root mode included; an exported `GIT_DIR` or
  `GIT_WORK_TREE` does not change that answer. A test in another
  repository, in none, ignored, tracked only by a nested repository, in a
  skills root with no tracked file (a plugin copy under a home-directory
  repo), or checked from outside any repository is skipped with a note, so
  checking an installed plugin copy never executes its code.

## [0.31.0] - 2026-10-20

### Added

- Check 8 also accepts a `vendor/` change paired with a `metadata.upstream-sha` bump that equals the content hash it recomputes offline (SHA-256 of the single vendored non-dotfile with CR removed, or of the sorted per-file hash lines for several files), so a resync whose upstream changed bytes without a version bump passes. A sha that does not match fails, naming both hashes.

## [0.30.1] - 2026-10-20

### Fixed

- All planning rows (design, interview, plan and PRD) leave the settings-token baseline, since those skills now state each token with an inline fallback.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.30.0] - 2026-10-18

### Added

- `check` gains check 31: a `${user_config.KEY}` token used as the subject of a condition ("When `${user_config.x}` is true") with no inline fallback for the unexpanded token FAILs. Files recorded in `scripts/settings-token-baseline.txt` with their hit count WARN while the count holds, and the list can only shrink. Those rules apply where a baseline applies: one named by `CHECK_SKILL_SETTINGS_TOKEN_BASELINE`, or the bundled default when the checker runs from the repository holding the skill; in a consumer repository or a plugin-cache tree every hit WARNs. Runtime impact: CI and on-demand runs only.

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.29.4] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.29.3] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- `/skill-quality:check`, `/skill-quality:setup`, the README, the invocation-probes reference and the two checker scripts now point at the exact upstream docs sections, each with an as-of date and a recheck trigger, instead of restating the listing caps, budget defaults, plugin cache layout, plugin eval case shape, `pluginConfigs` scopes and `claude plugin install --config` behavior. The listing-cap constant has one record, in `check-skill.sh`.

### Fixed

- The `check-skill.sh` comment on unresolved `plugin:skill` names no longer says the plugin cache's version nesting is undocumented; the plugin loading reference now documents it.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.29.2] - 2026-10-10

### Changed

- **The probe-set guide is now `probes/template.md`**, renamed from `TEMPLATE.md` so every markdown file in the repository is lower-kebab-case (ADR 0059).

## [0.29.1] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.29.0] - 2026-10-07

### Added

- **`check`: two advisory checks for the concise skill style.** Check 28 warns on a `metadata:` key
  that is not in the new `scripts/metadata-registry.txt`, which lists each allowed key with the
  consumer that reads it. Check 29 warns on a bare `#N` history reference (`See PR #1234`,
  `TODO(#9)`) in a `SKILL.md` body. Code spans, fenced blocks, a cross-repo `owner/repo#N`, link
  anchors, and any block that carries an as-of date and a recheck trigger are exempt. Both only
  warn, so no PASS/FAIL verdict moves.
- **`check`: check 30 warns on skill size.** A description over 419 characters or a `SKILL.md`
  body over 160 lines (the largest in mattpocock/skills, measured 2026-10-06) warns, and so does
  growth of either against the base ref: `CHECK_SKILL_BASE_REF`, else the merge-base with
  `origin`. His medians print as INFO. It only warns. The gate now runs twenty-nine checks.
- **`probes/TEMPLATE.md`**: how to write a probe set before a description rewrite (16 to 20
  queries, both polarities and splits, a fresh author who sees only the before description,
  same-plugin competitors, frozen before the rewrite). CI now runs `measure-invocation.sh validate`
  on every `plugins/*/probes` directory instead of this plugin's alone.

## [0.28.4] - 2026-10-04

### Fixed

- `/skill-quality:check listing-budget` reports the configured listing budget when run with `--from-settings` (#6261).

## [0.28.3] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.28.2] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.28.1] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.28.0] - 2026-10-03

### Added

- `/skill-quality:check-prerequisites`, a read-only report of whether the tools the plugin declares in `prerequisites.json` resolve, through the shared Node checker. `/skill-quality:check` keeps the skill-authoring gate.
- `lib/prerequisites.mjs`, `lib/prerequisites.sh` and `lib/prerequisites.ps1`, the generated copies of the shared prerequisites checker.

## [0.27.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5842](https://github.com/melodic-software/claude-code-plugins/issues/5842)).

## [0.26.1] - 2026-10-02

### Changed

- Check 8 (vendor/ byte-identity) passes a pure rename inside `vendor/`, since every byte is kept. A rename that also edits content still fails.

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.
- The `check` skill description no longer contains angle brackets: placeholders such as `<X>` are now uppercase words. The Agent Skills spec forbids XML tags in a description, and claude.ai strips them.

## [0.26.0] - 2026-10-02

### Added

- **Skill-eval cases can record why they are hard and where they came from.** `evals.schema.json`
  accepts three optional case fields: `difficulty` (`hard` or `routine`), `why_hard` and `source`.
  Every existing `evals.json` stays valid. `validate-evals` warns (Q11) on a `difficulty: hard` case
  with no `why_hard`.
- **`measure-invocation` reports noise and catches copied probes.** `compare` adds a 95%
  normal-approximation interval to each trigger-rate delta and an INFO line that says "within noise"
  when the interval contains 0. `validate` warns when a should-trigger probe shares 4 or more
  consecutive words with the target listing (`--copy-span N` changes the span).
  `emit-plugin-eval` writes `runs: 3` per case, the CLI's default, and takes `--runs N`.

### Changed

- **Seven seed probes are reworded the way a user would ask.** They copied the listing they were
  scoring. The listing-overlap baseline is regenerated; its rates are unchanged.

## [0.25.5] - 2026-10-02

### Added

- **`CHECK_SKILL_ONLY=25` runs check 25 alone.** `check-skill.sh` reads the description and
  `when_to_use`, runs the description/verb-contract polarity check, and prints the usual
  `CHECK-SKILL` summary, in both the single-skill and the root form. Any other value exits 2. A
  run without the variable prints the same output as before. The marketplace's whole-corpus
  verb-contract gate sets it, so it no longer runs all twenty-six checks on every skill to read one.

## [0.25.4] - 2026-10-02

### Changed

- **The script comment records in `check-skill.sh` are links-only.** The description cap, the
  description maximum, the `name` limits and reserved words, the table-of-contents threshold and the
  `name` default each state this checker's own setting, followed by a pointer to the exact upstream
  section, an as-of date and a recheck trigger, with no quoted upstream text. The table-of-contents
  record notes that the skill-creator and the platform best-practices page disagree on the
  threshold. Comments only: no check, threshold or exit code changes.

## [0.25.3] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action.

## [0.25.2] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.25.1] - 2026-10-01

### Changed

- Dropped citations of the removed topic-docs convention and the `docs/specs` tree.

## [0.25.0] - 2026-09-30

### Added

- **`validate-evals` warns on undefined evaluative qualifiers (Q10)** ([#5394](https://github.com/melodic-software/claude-code-plugins/issues/5394)). An eval criterion that relies on `good`, `appropriate`, `reasonable`, `properly`, `correctly`, `useful`, `helpful`, `adequate` or `sensible` without saying what a grader must find now draws an advisory WARN. Items the whole-item hedge check (Q7) already flags are skipped. Like Q5-Q9 it never fails the run.

## [0.24.15] - 2026-09-29

### Fixed

- **Bundled scripts follow the Agent Skills scripts checklist more closely**
  ([#5293](https://github.com/melodic-software/claude-code-plugins/issues/5293)).
  `check-skill.sh` check 7 runs each skill test with stdin closed, replays only the last 100 lines
  of a failing test, prints a usage message for a missing skill name, and `--help` names
  `CHECK_SKILL_SKIP_MARKDOWNLINT`. `check-listing-budget.sh` and `check-evals-quality.sh` reject an
  option-shaped argument as an unknown option, and the usage errors point at `--help`.
  `measure-invocation.sh score` rejects `--method` with no value and removes its temp directory on
  every exit path; `compare` and `emit-plugin-eval` exit 2 (the documented usage/environment code)
  instead of 1 for an input or write failure. No other exit code or output line changes.

## [0.24.14] - 2026-09-29

### Changed

- **`check`: `validate-evals` states its scope.** It checks structure and lint only; `/evals:design`
  says when a no-skill baseline arm is required and `/evals:plugin-eval` runs it.

## [0.24.13] - 2026-09-29

### Fixed

- **`check`: check 25 (description/verb-contract polarity) is a FAIL everywhere it is described**
  ([#4586](https://github.com/melodic-software/claude-code-plugins/issues/4586)). The
  `verb-contract-mismatch-fails-check` eval case graded an advisory WARN, and the README, the
  `check` step 3 output guide, and the `check` description still called the polarity check
  advisory or said the skill never blocks. `check-skill.sh` behavior is unchanged.
- **`check`: check 1 accepts provider-format `model` ids and reads the whole `description` scalar**
  ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027),
  [#3612](https://github.com/melodic-software/claude-code-plugins/issues/3612)). The skills page
  defines no grammar beyond "the same values as `/model`, or `inherit`", so `model` now fails only
  when empty, containing whitespace, or an unquoted flow collection or boolean/null literal;
  Bedrock ids with `:`, inference profile ARNs, and Vertex ids with `@` pass. The unquoted-colon
  check now covers every continuation line of a plain `description` and a line ending in `:`,
  ignoring a trailing YAML comment.
- **`measure-invocation`: `score` exits 2 with guidance when no probe `skill_dir` resolves**
  ([#3526](https://github.com/melodic-software/claude-code-plugins/issues/3526)). `validate`
  keeps its per-file WARN and adds an unresolved-count line. The `measure-invocation` action
  resolves the probes directory explicitly. `reference/invocation-probes.md` states the floor's limits: seed
  positives that quote the description, no ingest path for `plugin-eval` or `claude -p` results,
  and how to run outside the marketplace checkout.

### Changed

- **`check` gains a `## Next` section** and drops a paragraph that repeated the Arguments text.
- **The manifest description names the `measure-invocation` probe harness.**
- **`setup` eval prompt drops the em dash** that the JSON re-serialization had escaped as `—`.
- **Corrected released entries.** The 0.24.7 entry no longer carries the `### Recorded` interop
  bullets (compaction, `.agents/skills/`, frontmatter stripping) or the fleet-scan sentence: they
  were not ratified decisions, and #3612 is reopened to ask them. The 0.24.10 entry no longer
  repeats the Check 1 `model` bullet that the 0.24.9 entry already carries.

## [0.24.12] - 2026-09-28

### Changed

- **Argument hints** on `check` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.24.11] - 2026-09-28

### Added

- **`measure-invocation`: a repeatable description-invocation probe harness (#3526).** Scores
  whether a skill's listing text would win the requests it should, with a train/validation split
  and a false-trigger rate. Default method is a deterministic lexical listing-overlap floor that
  runs without a model. CI validates the probe schema and runs the harness tests; `score` and
  `compare` are run by hand. `emit-plugin-eval` writes `claude plugin eval` cases for an
  on-demand live run; `compare` prints the delta versus a baseline so a rewrite cannot hide a
  validation drop behind a train gain. Seed probes (20 queries each) cover `skill-quality:check`
  and `mcp-tools:audit`. `score` fails on a competitor it cannot load, `compare` fails unless
  both reports cover the same skills, and `emit-plugin-eval` refuses a non-empty output
  directory. Fleet-wide description rewrites stay attended. Command:
  `bash plugins/skill-quality/scripts/measure-invocation.sh validate|score|compare|emit-plugin-eval`.
  Contract: `reference/invocation-probes.md`.

## [0.24.10] - 2026-09-28

### Changed

- This release carries no behavior change. The Check 1 `model` support is in the 0.24.9 entry.

## [0.24.9] - 2026-09-28

### Added

- **Check 1 accepts skill frontmatter `model`** ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)). A present value must be `inherit`, a model alias or id, or that id with one `[1m]` suffix. Any other value fails. The field stays optional. Auto mode keeping the session model when the named model is unsupported is recorded on the check skill, not linted a second time.

## [0.24.8] - 2026-09-28

### Added

- **Eval floor:** `setup` now ships three or more eval cases each ([#4070](https://github.com/melodic-software/claude-code-plugins/issues/4070)). The skill-authoring checklist's three-case advisory stays advisory; this is coverage, not a new gate.

## [0.24.7] - 2026-09-28

### Fixed

- **`check`: a plain `description` containing `": "` fails, and a present `compatibility` must be 1-500 characters** ([#3612](https://github.com/melodic-software/claude-code-plugins/issues/3612)).
  Check 1 already required a `description` and a kebab-case `name` (the name pattern rejects consecutive hyphens, a leading hyphen, and a trailing hyphen). It did not catch the authoring bug where an unquoted colon-space in `description` is a YAML mapping indicator, so the frontmatter does not parse. The skills reference says that when the YAML between the markers does not parse, the skill still loads with no fields set (`https://code.claude.com/docs/en/skills#frontmatter-reference`, read 2026-09-28). A quoted scalar or a block scalar may contain the indicator. `compatibility` stays optional: the Agent Skills spec says most skills do not need it and limits a present value to 1-500 characters (`https://agentskills.io/specification`, read 2026-09-28), and Claude Code accepts the field without acting on it. Vendored `SKILL.md` files whose `name` differs from a `vendor/` or `cli/` directory are upstream bytes; check 8 requires those bytes to match `HEAD`, so they are not renamed here.

## [0.24.6] - 2026-09-28

### Changed

- **`check`: Check 25 is a FAIL (#4586).** The fleet corpus is green under the verb-contract gate;
  mismatches now fail `check-skill.sh` and a new `scripts/check-all-skills-verb-contract.sh` CI
  step scans every marketplace skill so changed-file scoping cannot hide drift on main.

## [0.24.5] - 2026-09-27

### Added

- **`check`: a stage-bearing skill with no successor section warns (check 27b).** Check 27 treated
  every missing `## Next` as an INFO note, "fine for a terminal skill", so a skill whose
  `metadata.workflow-stage` places it mid-sequence and which routes its successor only in prose read
  the same as one with nothing after it. A `workflow-stage` of `explore`, `research`, `plan`,
  `implement`, `test`, `review`, `verify`, `pr`, or `retro` with no `## Next` now warns. A skill
  that already routes under a `Handoff`, `Routing`, `Integration`, or `Skill chaining` heading
  (each matched as a case-insensitive prefix, because the fleet titles them several ways) keeps the
  note. `contract` is excluded because interview, prd, and design route through the slice they
  write. Measured on this marketplace's skills at the time of the change, the WARN fires on 29 of
  72 stage-bearing skills. It stays advisory, so no PASS/FAIL verdict moves, and the advertised
  twenty-six-check count is unchanged.
- **README:** the `## Next` check gets its own entry in the check list, which had none.

## [0.24.4] - 2026-09-27

### Fixed

- **setup:** the reconfigure scope caveat now gives the measured reason to pass the scope
  `claude plugin list` reports: a rerun at another scope adds a second install record there and
  enables the plugin at that scope, while the value itself always lands in user settings. It no
  longer says the write lands at a scope that does not load. The advice is unchanged.
  It also says a rejected `--config` value prints a warning yet exits 0, so read the output.

## [0.24.3] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.24.2] - 2026-09-23

### Fixed

- **Check 6 finds the repo's markdownlint config from any root.** `markdownlint-cli2` never looks
  above its working directory, so a root-mode run over a subdirectory such as `plugins/<x>/skills`
  linted with the tool's defaults and reported spurious `MD013`, `MD041` and `MD060` failures.
  Check 6 now runs it from the top level of the git repo holding the skill; a skill in no repo is
  linted where the checker stands, as before. The nearest `node_modules/.bin/markdownlint-cli2` above
  the skill is used when present, so a workspace-local install stays visible; `npx` is the fallback.
  The Gotcha and code comments that claimed root mode
  already did this are corrected (#4335).

## [0.24.1] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.24.0]

### Added

- **`check` accepts one or more skills roots as positionals.** `check-skill.sh <root> [<root> ...]`
  walks every immediate subdirectory holding a `SKILL.md` under each given root, runs the gate once
  per skill under that root, prints a `=== <root> ===` header per root and ends with a
  `N passed, M failed` rollup. The single-skill form is unchanged, including the bare-name call the
  repo's own changed-skills gate makes: a slash-free positional that resolves to
  `<resolved-root>/<arg>/SKILL.md` is still read as a skill name, so a same-named directory beside
  the caller cannot hijack it. Every root is absolutized before it is walked or handed to a child,
  which makes a relative root resolve against the caller's working directory and keeps a trailing
  slash from defeating the `/plugins/<x>/skills` plugin-root detection, and a relative root is
  resolved against the caller's working directory rather than through `CDPATH`. A path that does
  not exist exits 2 naming it rather than silently omitting a whole subtree, whether or not another
  root in the same call resolved, which is also what an unmatched `plugins/*/skills` glob reaching
  the script hits. A directory holding its own `SKILL.md` is a skill directory, not a skills root,
  and exits 2 pointing at its parent, because walking it would report no skills at exit 0 and leave
  a CI lane written that way permanently green. A root that exists but genuinely holds no skills is
  named and is not an error, matching `check-listing-budget.sh`. A skill name mixed with a root,
  and more than one skill name in one call, both exit 2 instead of guessing or dropping the extra
  positionals. When a child run hits an environment error the rollup keeps its exact
  `N passed, M failed` wording and a separate stderr line says so before the exit 2, since such a
  run is counted in neither tally. Each skill is gated with the DISPATCHED tree's git context
  rather than the caller's: the git-backed checks (3, 8, 9, 13) each join a repository root with a
  path inside it, and both derive from the working directory, so a run driven from one repository
  against a root in another would otherwise report the caller's tracked paths against the
  dispatched skill and give the same root opposite verdicts depending on where it was invoked. A
  root outside any repository skips those checks with their usual named notes instead of borrowing
  the caller's repository, `CHECK_SKILL_BASE_REF` is resolved against the dispatched repository so
  a ref that exists only there is accepted and one absent there is an environment error, and check
  6 discovers that tree's markdownlint config, which is what the skill body already told operators
  to arrange by hand. Nothing is pooled across roots: the cross-skill scans stay per root, and one
  resolved root remains the default, because widening the default would widen every existing
  consumer's gate without anyone asking.

## [0.23.1]

### Changed

- check-skill.sh measures name and description length through one codepoint helper in skill-frontmatter.sh and looks up baseline and evals records through one path-list helper; check-listing-budget.sh folds its usage banner into a single awk pass. Findings and exit codes are unchanged.

## [0.23.0]

### Removed

- **`check`: the 200-line `SKILL.md` soft target is gone.** The only size guidance the official
  skill-authoring docs give is the 500-line cap, which the hard-cap check already enforces. The
  200 arrived as a bare tunable with no cited source, so the warning it produced asked authors to
  meet a bar nothing documents. Check slot 10 is retired and the remaining checks keep their
  numbers, so a test or a tracker item that names a check by number still points at the same one.
  The gate now runs twenty-six checks.

## [0.22.4]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.22.3]

### Added

- **`check`: check 27 reads the `## Next` successor section.** The skill-bodies rule places a
  skill's successor in a `## Next` section before `## Gotchas`, as one `/plugin:skill` invocation
  line or two to four `<outcome>: /plugin:skill` bullets, and the gate had no check for it: a skill
  missing the section passed with 0 warnings while six sibling skills in the same plugin carried
  one. Absence is an INFO note rather than a WARN, because whether a skill has a natural successor
  is the author's call and most skills in a large fleet have none wired yet; a section that is
  present but placed after `## Gotchas`, last in the file, or in neither shape is a WARN. The
  single shape has to open with the invocation, not with prose that mentions one, and either
  shape is read whole for the phrasing the rule excludes (Skill tool, installed, fallback,
  otherwise), so an operative chain dressed as a successor also warns. The check stays advisory,
  so the gate's PASS/FAIL verdict is unchanged.

## [0.22.2]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by
  `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never
  hand-edited. The block no longer needs the ignore marker that exempted it from the repository's
  em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and
  defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's
  em-dash gate reads. The twenty-six-check wording 0.22.0 introduced is kept.
- **The plugin's prose drops its em dashes.** Three surfaces were rewritten: this changelog,
  `skills/check/reference/fresh-eyes-declarations.md`, and `skills/setup/SKILL.md`. Wording only,
  with no change to any check, verdict, or threshold. Three headings in the declarations reference
  lost a dashed separator and so changed anchor; that file's own contents list was updated in the
  same pass, and nothing outside it linked to them. One line still quotes check 21's WARN string
  byte-for-byte and is kept inside a marker naming it, because `scripts/check-skill.sh` emits that
  text and the document has to match what a run prints. The released sections corrected in place
  are 0.19.2, 0.19.0, 0.18.1, 0.18.0, 0.17.3, 0.17.2, 0.17.1, 0.17.0, 0.16.0, 0.15.13, 0.15.11,
  0.15.6, 0.15.4, 0.15.3, 0.15.2, 0.15.1, 0.15.0, 0.14.1, 0.14.0, 0.13.0, 0.12.2, 0.12.1, 0.12.0,
  0.11.0, 0.10.2, 0.10.1, 0.10.0, 0.9.0, 0.8.0, 0.7.2, 0.7.1, 0.7.0, and 0.6.0: their wording
  changed, their facts did not.
- **The changelog says what the per-file rows compare instead of calling them load-bearing.** They
  are now "the comparison that matters", which names what a reader is meant to look at.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends
  `CHANGELOG.md`, every `skills/*/SKILL.md`, and the `skills/check/reference/` tree.

## [0.22.1]

### Changed

- **`check`: check 1's reserved-word limb is a WARN, with its basis corrected.** The 0.22.0 entry
  attributed both name limbs to the Agent Skills specification and its `skills-ref` validator.
  Only the 64-codepoint cap is the spec's; the reserved words `anthropic` and `claude` are a
  Skills API upload requirement
  (<https://platform.claude.com/docs/en/build-with-claude/skills-guide#creating-a-skill>, repeated
  under "Limits and constraints", and the overview's `name` rules at
  <https://platform.claude.com/docs/en/agents-and-tools/agent-skills/overview#skill-structure>),
  which the best-practices page restates and `skills-ref` never checks. Claude Code loads such a
  name and ships bundled skills named `claude-api` and `claude-in-chrome`, so a hard FAIL on it in
  a checker whose consumers mostly never upload was over-broad: the limb now WARNs, naming the
  upload surface that rejects the name, while the 64 limb stays a FAIL. The script comment, the
  README, and the error text now name the correct source for each limb. Recheck trigger: the
  spec's validator gaining a word list, the upload requirements changing, or a Claude Code release
  rejecting either form.

### Fixed

- **`check`: "Claude Code loads it" is now measured, not assumed.** The check 1 and check 4 comment
  blocks record a `--plugin-dir` load probe on Claude Code 2.1.263 (2026-09-11, `claude -p`): an
  88-codepoint skill name containing `claude` and a 608-line SKILL.md both loaded and were invoked.
  `claude plugin validate` exiting 0 had established only what validate inspects.
- **`check`: check 4 and check 26 comments cite anchored URLs.** The best-practices page sections
  are linked by anchor, the Claude Code Tip by its section anchor, and the skill-creator threshold
  by its SKILL.md in the anthropics/skills repository, per the upstream-drift record form.

## [0.22.0]

### Added

- **`check`: check 26, a table of contents in long spoke files (WARN).** A markdown file under
  `reference/`, `references/`, or `context/`, at any depth, over 300 lines whose first 40 lines
  carry fewer than three `](#` in-page anchor links warns, naming the file relative to the skill
  root. The threshold is the bundled
  skill-creator's (a TOC for reference files over 300 lines); the platform best-practices page says
  over 100, and that 100-to-300 band stays with `docs-hygiene:audit-progressive-disclosure`, whose
  `has_toc` heuristic this check mirrors so the two never disagree on what counts as a TOC (both
  verified 2026-09-10; recheck trigger: either source moving its threshold). Advisory only: a long
  flat catalog that a TOC would not help is a legitimate shape, so a WARN is a candidate to judge.
- **`check`: check 1 caps the effective name at 64 codepoints and rejects the reserved words
  `anthropic` and `claude` (FAIL).** The effective name is the declared `name` when there is one,
  else the directory leaf, which is the name the harness uses when the field is absent. Basis: the
  Agent Skills specification (<https://agentskills.io/specification>, the `name` field: 64
  characters, lowercase alphanumerics and hyphens, matching the directory) and the platform
  best-practices page's reserved words. Claude Code itself enforces neither: `claude plugin
  validate` (Claude Code 2.1.263) passes an over-long name containing `claude` clean, measured
  2026-09-10. Both limbs are therefore portability findings, a skill that loads here and fails the
  spec's `skills-ref` validator on another surface. Recheck trigger: the spec's validator or the
  page changing either rule. No skill in this marketplace trips either limb.
- **`check`: check 5 FAILs a backslash-separated pointer.** A backtick-cited or markdown-linked
  skill-internal path such as `scripts\helper.py` was invisible to the resolve loop (its char-class
  has no backslash), so a Windows-authored pointer skipped the check silently and shipped. Claude
  Code rejects a plugin component path containing a backslash at load on macOS and Linux
  (<https://code.claude.com/docs/en/plugins-reference>, "Path traversal limitations", verified
  2026-09-10), so the finding names the forward-slash form and the citing file. The scan reads
  SKILL.md and every markdown spoke under `reference/`, `references/`, or `context/` at any depth,
  since a spoke's pointers resolve against the same skill root. The pattern is deliberately tight,
  a known internal dir token, backslash-led segments, and a filename with a known extension, so a
  prose escape such as `\_`, `\n`, or `[--check\|--apply]` never matches.

### Changed

- **`check` description shortened.** The parenthetical check enumeration is gone from the `check`
  skill's description, which stood at 1,020 codepoints against the 1,024 field maximum check 2b
  FAILs on. The count is now stated as "twenty-six-check" with no list, and lands under the 992
  WARN band, so the next added check costs no listing room.
- **Check 4 records its scope.** The 500-line cap is counted over the whole file, frontmatter
  included. The platform best-practices page applies the number to the SKILL.md body and the
  Claude Code skills page's Tip to the file; whole-file is the stricter reading, so a skill that
  passes here satisfies both, and it stays.

## [0.21.2]

### Fixed

- **`check`: the evals-warrant exemptions walk now stops at a filesystem root instead of
  spinning forever.** The walk looking for `scripts/evals-warrant-exemptions.txt` terminated
  only on `/`, but `dirname` is a fixed point at every root, so that condition is unreachable
  from the two path shapes the checker actually receives: a drive-letter path, which is what
  `git rev-parse --show-toplevel` returns on Git Bash (`dirname C:` is `C:`), and a relative
  path, which is what a non-git run anchored on a relative root produces (`dirname .` is `.`).
  With no exemptions file anywhere up the chain the loop never exited, forking `dirname` each
  iteration, so the run produced no further output. The cost sits in short-lived child
  processes rather than in the shell itself, so it does not accumulate against the parent's own
  CPU accounting and reads as an idle hang, though it does hold most of a core.

  This repository does not hit it in ordinary use, because the file sits at its root and the
  walk returns on the first iteration; the trees that reached the fixed point were the test
  suites' fixture repos, which is why `scripts/check-changed-skills.test.sh` hung on Windows
  while Linux CI stayed green, since on Linux the walk does reach `/` and stops. A consumer
  repo carrying no exemptions file is exposed the same way on Git Bash, because the checker
  resolves a skills root against any layout and walks from `REPO_ROOT`, or from the skill dir
  when there is no git repo. The loop now breaks when `dirname` stops changing the path, the
  same guard the format hooks in this marketplace already carry.

## [0.21.1]

### Changed

- check, setup: dated records for the listing-budget and Skill-tool claims, and a recheck trigger on the pluginConfigs stamp (prompt-audit follow-up F6)

## [0.21.0]

### Changed

- **`check`: check 2b now FAILs a `description` over the spec field maximum, and WARNs on the
  approach to it (#3845).** The check reported the breach and let the run pass, on the reasoning
  that no local validator enforces the limit. That left the only detection an audit, run after the
  edit that caused the breach had already shipped, and it said nothing at all to the author who was
  one clause away. Three bands now: over 1024 codepoints FAILs; over 992 and at or under 1024 WARNs,
  naming the skill and how many codepoints are left; below that stays an INFO line.

  The maximum itself is unchanged and is still the spec's: "Maximum 1024 characters"
  (<https://agentskills.io>, verified 2026-08-31) makes 1024 conforming and 1025 the first breach,
  so the comparison is `>` and never `>=`. Counting is unchanged too, in codepoints rather than
  bytes, which is how the spec states the limit and the only reading that agrees with itself on a
  description carrying non-ASCII.

  The 32-codepoint margin is one added trigger clause of headroom: a phrase in this fleet's
  descriptions runs roughly 15 to 30 codepoints, so the warning arrives before the next ordinary
  edit breaches rather than after. The band is WARN-only and never changes an exit code.

### Added

- **`CHECK_SKILL_DESC_FIELD_BASELINE`, a recorded list of pre-existing breaches (#3845).** A file of
  repo-relative skill paths whose over-cap description predates the FAIL; a listed skill WARNs where
  an unrecorded breach FAILs. Without it, promoting check 2b to a FAIL would have turned sixteen
  untouched skills in this marketplace into landmines for whoever edited one next. The list can only
  SHRINK: a row whose skill is now at or under the maximum FAILs as stale, so a description fixed
  once cannot be quietly re-licensed by a row left behind. Unset (the default, and every consumer
  repo) means no downgrades at all, and a path that names a file which is not there is an error
  rather than a silent "no rows".

## [0.20.15]

### Changed

- check: restated the plugin-cache paragraph as the current documented layout with a dated recheck record; added check 13 (committed-artifact scan) to the git-backed check list so it matches the gotchas and the evals; named the marketplace CI workflow, not `check-changed-skills.sh`, as the site of the pooled listing-budget call; dropped the derived "other twenty" count from the markdownlint gotcha; removed the check-3 rule from Purpose and the duplicated always-advisory verdict, both of which the body states elsewhere with their reasons; dropped the eval-runner roadmap clause from the case-count gotcha
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.20.14]

### Changed

- **Check 3 (trigger-keyword preservation vs the base ref) is advisory.** A dropped
  single-quoted trigger phrase with no sibling host now WARNs, naming each phrase and asking the
  reviewer to confirm the description still names the intent it carried or to restore it, instead
  of FAILing the run. The bundled `/claude-api prompt-audit` guide's Group 2 "trigger-case
  enumeration" fix replaces lists of near-synonym trigger phrases with named intent categories,
  and a hard failure on every dropped phrase blocked that documented fix fleet-wide. The
  sibling-move warning, the "all N base-ref trigger phrase(s) preserved" note, and every other
  check are unchanged. `check-skill.test.sh` cases that asserted a FAIL on a dropped phrase now
  assert a zero exit with the warning text; the sibling-move and coincidental-overlap cases still
  prove their distinct verdicts.

## [0.20.13]

### Changed

- **`check-skill.sh` reads the base-ref frontmatter once instead of up to three
  times.** Checks 3 (trigger-keyword preservation), 8 (vendor-sync pairing) and 9
  (stale-tracking metadata) each opened with the same
  `git cat-file -e "$BASE_REF:$SKILL_REL/SKILL.md"` probe and then re-ran the same
  `git show | skill_frontmatter::extract` pipeline over the same blob, under three
  names, `BASE_FM_3`, `BASE_FM_V8` and `BASE_FM`. One hoisted read now serves all
  three. Emptiness is not a usable proxy for absence here, so the probe's answer
  is carried separately in `HAVE_BASE_FM`: that keeps "no base-ref version, this
  is a new skill" distinct from "a base-ref file whose frontmatter block is
  empty", which the three checks skip and report on differently. Check 8's guard
  folds its `-d vendor` test and the hoisted flag into one condition. Every
  message and skip reason is unchanged.
- **`CUR_SUMMARY` is computed inside the guard that consumes it.** It was assigned
  unconditionally on the line above `if skill_frontmatter::has_metadata_field
  summary`, and discarded whenever the field is absent; it has no other reader.

## [0.20.12]

### Changed

- **`check-skill.sh`: a dead line removed.** `[[ "$fe_file" == "$SKILL_MD" ]] &&
  fe_rel="SKILL.md"` could never change anything: the preceding expansion already
  yields exactly `SKILL.md`, since `SKILL_MD` is `$SKILL_DIR/SKILL.md` and both
  are assigned once and never reassigned. Established three ways rather than by
  reading: 374 adversarial root and name pairs replaying both real call sites with
  zero divergence; a differential over 10 real skills with byte-identical output;
  and the symmetric check that re-inserting the line changes nothing. The live
  path is exercised by another plugin's audit skill, which also produces identical
  output on both sides.
- History narration rewritten as present-tense rationale in `check-skill.sh` and
  `check-listing-budget.sh`, with no code change in the latter. Both files emit
  byte-identical output over 182 skills across 74 roots.

### Known issues

- **The suite barely covers the deleted line's neighborhood.** Two coarser
  mutations of the surviving expansion also survive with zero failures; only a
  gross one is caught. The deletion is safe on the evidence above, but the suite
  is not what makes it safe.
- **`check-skill.sh` selects 155 suites and 2 of them execute it.** Three more
  name it only in a comment, and the remaining 150 arrive through the selector's
  uncapped transitive basename closure; 76 of the 155 selection reasons name some
  other file entirely. `check-listing-budget.sh` and `skill-frontmatter.sh` select
  the same 155, byte-identical lists, 2 real each.

## [0.20.11]

### Changed

- **`check` skill-listing entry tightened.** It was the marketplace's fifth largest listing entry.
  The description now abbreviates the twenty-five-check enumeration and drops the eval-lint
  sub-list (both live in the skill body) while keeping every quoted trigger phrase, the three
  action names, and the `Not for` disambiguation. Claude Code truncates the combined
  `description` and `when_to_use` text at 1,536 characters in the skill listing, and the shared
  listing budget scales at 1% of the model's context window, so every character an entry spends
  is a character another skill's description cannot. Hook-performance program, phase 6 (skill
  listing budget).

## [0.20.10]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.20.9]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.20.8]

### Changed

- `setup` is check-only: the no-op `apply` action is dropped per PLUGIN-PHILOSOPHY's Check-only carve-out, and its reconfiguration guidance is now printed by `check` (#3583, customization-consistency Phase 1b).

## [0.20.7]

### Changed

- **Four-part records on every encoded upstream constant** (2026-08-31 frontmatter-alignment
  sweep). `check-skill.sh`'s `DESC_CHAR_CAP` and `DESC_FIELD_CAP` and `check-listing-budget.sh`'s
  budget constants (1,536 cap, 0.01 fraction, 8,000-char fallback, joiner, drop order) now carry
  their owning-page URLs, a verified date, and recheck triggers, replacing undated "verified at
  authoring time" notes; a script cannot fetch upstream at runtime, so the dated record is the
  conforming restatement shape per the marketplace's upstream-drift convention. The `check`
  SKILL.md and README stamp their 1,536/1% mentions the same way.

## [0.20.6]

### Changed

- **Comment-residue cleanup (`/code-tidying:audit-comment-residue`).** History narration, plan/session references, and stale back-references in code comments rewritten as present-tense rationale or removed. Comment-only, no behavior change.

## [0.20.5]

### Changed

- **Behavior-preserving simplification sweep, wave 10 (batch-simplify).** check-skill.sh's
  `vc_lead_mutate` pipes its helper's stdout straight into `grep -qE` instead of
  re-materializing it through `printf '%s' "$(...)"`, dropping one fork per call on a
  predicate CI evaluates up to three times per skill across the fleet. Adversarially
  refutation-verified: the helper's pipeline exit is deterministically 0 under `pipefail`
  (probed to 200KB inputs), the trailing-newline delta is unobservable to `grep -q`
  (11-input probe against the verbatim regex), and the full check-skill suite including the
  verb-contract cases is green.

## [0.20.4]

### Changed

- **The generated options block sits under `## Configuration`.** It was under `## Requirements`. The
  generated table itself is unchanged; a `## Configuration` heading was added above it. Docs-hygiene
  sweep, L8-write-for-humans.

## [0.20.3]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.20.2]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** `check-skill.sh`'s
  `usage()` replaces its desynced hardcoded `sed -n '2,38p'` range (which clipped `--help`
  mid-sentence at 37 lines) with the derived-range awk idiom its sibling checkers use;
  `--help` now prints the complete 109-line header. Verdict-path output proven
  byte-identical old-vs-new across 18 real skill directories and both error paths; nothing
  in the repo pins the old clipped help bytes. `skill-frontmatter.sh`'s header now names its
  real consumers (the previously cited `skill-contract-check.sh` does not exist). All three
  suites plus the summary-reader parity test green; live listing-budget and evals-quality
  runs byte-identical pre/post.

## [0.20.1]

### Changed

- **Instruction-surface de-slop (#2891, skill-quality cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.20.0]

### Changed

- **`check`: Check 22 enforces the whole `metadata.summary` contract, not just the
  length cap (#3189).** The check previously read the value, stripped its quotes, and
  measured it, so a value that could not survive as a plain YAML scalar passed locally
  and failed in CI. It now enforces the same rule set the cheat-sheet generator's guard
  enforces: at most 100 codepoints, no leading YAML-special character, no `": "`, no
  `" #"`, no trailing colon, and no control character. A malformed frontmatter value
  costs a skill ALL of its frontmatter, because Claude Code loads a skill whose
  frontmatter does not parse with empty metadata, so the check that was supposed to
  prevent that outcome no longer reports green on it.
- **`check`: Check 22 reads the value raw.** Quote stripping is gone. A quoted summary
  is now a rejection rather than a value to unwrap, and the rejection message names
  rewording as the remedy, because quoting is what an author reaches for first and it
  fails a different gate one CI round later.

### Added

- **Shared summary contract cases (`scripts/summary-contract-cases.json`).** The bash
  reader and the repository's JavaScript guard are separate statements of one contract
  by necessity: the guard is repo-internal JavaScript and this plugin ships with no
  Node beside it. The case table holds the two statements together, and the repository
  gate `scripts/check-summary-reader-parity.test.sh` runs both readers and a real YAML
  parser against it, so a divergence fails a test instead of surfacing as a CI surprise.
- **`skill_frontmatter::summary_error`.** The contract as one sourceable function, so a
  test can exercise the rule set directly instead of driving the whole checker.
- **`skill_frontmatter::has_metadata_field`.** Distinguishes an absent key from one
  present with an empty value; the two have different verdicts.

### Fixed

- **`skill_frontmatter::metadata_field` reads the `metadata:` block.** It matched the
  first indented `key:` line anywhere in the frontmatter, so an indented line inside a
  `description: |` block scalar was read as metadata while the cheat-sheet generator
  read the real value. Two readers disagreeing about which value they are even reading
  is a sharper failure than disagreeing about whether it is valid.
- **A false comment on Check 22.** It claimed the value was read "matching how the sheet
  generator reads it" while stripping quotes the generator never strips.

## [0.19.2]

### Changed

- **`check`: `--require-evals` honors recorded warrant skips (#3135).** Check 14
  still FAILs on a missing `evals/evals.json` for any unlisted skill, but a
  reviewed row in `scripts/evals-warrant-exemptions.txt` is a durable skip, one
  of the warrant policy's explicit skip classes, not a silent absence. The
  changed-skill CI wrapper consults the same file.

## [0.19.1]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.19.0]

### Added

- **`check`: Check 2b, description field cap (1024; WARN; #3119).** The gate
  carried one description limit, `DESC_CHAR_CAP=1536`, and treated it as the only
  one. That value is Claude Code's in-context listing truncation for the assembled
  entry (`description` + `" - "` + `when_to_use`). The Agent Skills spec states a
  separate, smaller maximum for the `description` **field alone**: "Must be
  non-empty / Maximum 1024 characters / Cannot contain XML tags"
  (platform.claude.com Agent Skills overview, fetched 2026-08-23). Two limits at
  two layers, and only the looser one was checked, so a description could sit
  under 1536 combined, breach 1024 on its own, and pass clean. Nineteen skills in
  this marketplace did (lower bound; measured with an independent extractor that
  reads slightly short of the gate's own).

  Check 2b reports the field breach separately from check 2, with its own message.

  Counted in **codepoints**, not bytes. The spec says "Maximum 1024 characters",
  and `${#var}` degrades to byte counting under a byte-oriented locale, so 600
  `é` characters report as 1200 under `LC_ALL=C` and a valid multilingual
  description would false-warn. Uses the same UTF-8 → UTF-32BE `iconv` form as
  check 22, with the same UTF-8-locale fallback where `iconv` is absent.
  `DESC_LEN` stays a byte count for check 2, whose 1536 listing cap is a separate
  measure. Caught in review by the Codex reviewer on this PR.

  **WARN, not FAIL, on measured evidence.** No local validator enforces the field
  maximum: `claude plugin validate --strict` (Claude Code 2.1.241) passes a
  1248-char description clean, verified against a throwaway fixture plugin on
  2026-08-23, the only warning raised being an unrelated missing `author`. The
  breach is latent for filesystem and plugin skills, and hard only for a skill
  uploaded through the Skills API. Failing the build on it would block a fleet
  over a limit nothing in the local toolchain applies.

  Numbered `2b` rather than `26`: it is the same concern as check 2 at a second
  layer, and renumbering would break the identity of checks 3–25, which are cited
  by number across this repo and in tracker items. The plugin's "twenty-five
  deterministic checks" claim is left standing on that reading.

## [0.18.1]

### Fixed

- **`setup` skill:** the headless reconfiguration route no longer prescribes `claude plugin
  uninstall` + reinstall. That instruction rested on an unversioned claim that `claude plugin
  install --config` is ignored once a plugin is installed, and following it dropped the plugin's
  whole stored `pluginConfigs` entry, resetting every declared option to its manifest default.
  On Claude Code 2.1.240 a plain `claude plugin install … --config` against an already-installed
  plugin prints `already installed` and still writes the value, so that is now the documented
  route, stamped with the CLI version it was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). `apply` also
  now separates the write from its effect: the stored value changes immediately, but the running
  session's hooks keep the `CLAUDE_PLUGIN_OPTION_*` they were handed at session start, so
  verification means rerunning `check` in a FRESH session. A same-session rerun reports the old
  value, which is not a failed write. It never asserts an unobserved change.
- **Docs:** the generated options block's headless route no longer implies `--config` applies
  only at install time, and now carries the CLI version its claim was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). The block also
  now separates the write from its effect: the value is stored immediately, but hooks are handed
  their `CLAUDE_PLUGIN_OPTION_*` at session start, so a check run in the same session still
  reports the old value and that is not a failed write. Two upstream links that pointed at empty
  backward-compatibility anchors on the settings page were repointed at the headings that hold
  the content.

## [0.18.0]

### Added

- **`check`: Check 25, description/verb-contract polarity (WARN; advisory; #2896).**
  Flags a listing-surface mismatch between what the description (lead clause,
  before `Use when:`) says and what the Naming verb contract or the body does:
  a report-only leaf (`audit`/`scan`) whose lead advertises mutation without an
  explicit override, a mutate leaf (`clean`/`tidy`/`fix`) whose lead claims
  read-only/report-only, a read-only lead whose body mutates on bare invocation,
  or a mutate-advertising lead whose body claims the skill never mutates.
  Override language (`--fix`, explicit override, never on bare) anywhere in the
  listing is the compliant `claude-config:audit [--fix]` shape and clears a
  report-only verb. "Read-only by default" is a default-then-override shape, not
  a never-mutates claim; "remediation" as a noun and a negated "or rewrites"
  list are not mutate-advertising. Trigger phrases stay out of polarity.
  Advisory only. Out of scope: whether any `audit` skill should gain a `--fix`
  path, and any rename. Negated mutate verbs (`never rewrites the files`) and a
  scoped `does not modify X` next to a mutate advertisement do not fire.
  Twelve contract tests plus an eval case.

## [0.17.4]

### Fixed

- **Fixture isolation now clears `GIT_CONFIG` (#2889).** `check-skill` and
  `check-listing-budget` suites already unset the discovery variables; they
  now also unset `GIT_CONFIG`. Test-only; no skill behavior change.

## [0.17.3]

### Changed

- **`setup`: the post-reconfiguration verification names the Skill tool (#3002).** "verify with
  `/skill-quality:check`" became "verify by invoking `/skill-quality:check` via the Skill tool".
  Wording only.

### Notes

- **No new check for cross-skill phrasing, deliberately (#3002).** The sweep considered a
  criterion enforcing the rubric's cross-skill phrasing rule and declined it: a static scan
  cannot separate an operative chain from a mention, and the separation is the whole rule.
  Measured on the post-sweep tree, 1,635 body lines fleet-wide carry a backticked
  `/plugin:skill` token and 189 of them are operative chains, 88.4% false positives for any
  criterion keyed on the token. Both figures are regenerable; the rubric records the exact two
  `grep` commands beside them. The reasoning lives in
  `docs/conventions/invocation-mode/README.md` ("Cross-skill invocation phrasing"); check 24 is
  unchanged.

## [0.17.2]

### Changed

- **`check-skill` replays a failed script test's output instead of discarding it.** Check 7 ran each
  `scripts/*.test.sh` with stdout and stderr sent to `/dev/null` and reported only
  `script test failed: <name>`. That is undiagnosable wherever the failure cannot be reproduced by
  hand. A gate whose one CI-visible signal is its own name sends the reader guessing at
  environment differences instead of reading the case that broke. Found the hard way: a generator
  test that passed locally under a fresh clone, the PR merge result, a minimal environment, four
  working directories, and with and without the optional lint tools, while failing only in CI. With
  the output replayed, the cause was one line: an older ShellCheck rejecting `--rcfile` and exiting
  3 ("invoked with bad syntax"), which the test was reading as a lint failure. Success stays silent:
  the reason to suppress was log noise, and that reason does not apply to the run that just went red.

## [0.17.1]

### Fixed

- **`check`: Check 21 no longer silently passes under mawk (#3005).** The fresh-eyes scanner's
  embedded awk program used ERE interval expressions, two of them immediately followed by a group
  (`^ {0,3}(...)`). mawk 1.3.4 panics on that construct with `REcompile() - panic: values still on
  machine stack`, and dies before emitting a single record, so on a stock Debian/Ubuntu box every
  malformed `fresh-eyes-exempt` directive PASSed and the whole check reported a clean run over a
  file it never scanned. mawk 1.3.3, which does not implement intervals at all, degrades the same
  way for the same regexes by matching the braces as literal text. The scanner is now written
  interval-free throughout, the three-space indent cap as three optional spaces and the
  ordered-marker digit cap as one digit plus eight optional ones, preserving the exact CommonMark
  bounds it already enforced. This is the portability shape Check 23 was written to in `#2963`; gawk behavior
  is unchanged, and `check-skill.test.sh` gains 21 passing assertions on mawk with no regressions.
  A source-level guard assertion now fails the suite if an interval in `{n}`, `{n,}` or `{n,m}`
  form returns to any awk-consumed regex, meaning the embedded programs' regex literals and the
  judge regex passed with `-v`, since mawk panics on an exact-count interval before a group exactly
  as it does on a bounded one. It is scoped to awk rather than the whole file because Bash's own `[[ =~ ]]`
  regexes may use intervals freely, and it is deliberately source-level rather than behavioral
  because a gawk CI runner cannot observe this class of break any other way.

## [0.17.0]

### Added

- **`check`: Check 24, explicit invocation mode (#2968).** Every skill states
  `disable-model-invocation` explicitly. A marketplace plugin skill (`plugins/*/skills/*`) that
  omits the key FAILs; anywhere else it WARNs, since the absent-key default is already `false` and
  a consumer skill should be informed by this fleet convention rather than broken by it. A
  non-boolean value FAILs everywhere. Class attribution stays hand-verified against
  `docs/conventions/invocation-mode/README.md`: only a `setup` skill's `true` is decidable by a
  static scan (class (ii), setup contract), so every other `true` emits a note rather than a
  warning no scan could clear.

## [0.16.0]

### Added

- **`check`: Check 23, completion-criteria signal (WARN; advisory heuristic; #2963).** Flags a
  numbered procedure of three or more steps (outside fenced code blocks) whose text carries no
  completion-criteria signal token, the premature-completion shape where a step is markable
  done at the first plausible output. Detects only the absence of any done-condition, never
  grades a stated criterion; broad token set, so only genuinely signal-free procedures fire.
  Fence-aware for both CommonMark fence forms with matching-marker close semantics;
  independent lists split at a numbering restart across a blank line (loose ascending lists
  stay one block). Seven test cases: signal-free warns, done-condition silent, both fence
  forms ignored, mixed fence markers stay masked, adjacent short lists split, loose list
  still warns.
  The audit-side half of the course lane 7 completion-criteria adoption. The write-side
  doctrine is `docs-hygiene:write-for-agents` 0.17.0 (#2962), and the check's SKILL.md gotcha
  entry points authors there via the Skill tool.

## [0.15.13]

### Added

- **`check`: cross-skill invocation doctrine (#2940).** Documents one-skill-per-call and the
  invocation-reach invariant (do not Skill-tool-invoke `disable-model-invocation: true`
  targets, and instead tell the user to run `/plugin:skill`). Standing automated check deferred; eval
  coverage extended.

## [0.15.12]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.15.11]

### Fixed

- **Eval-quality Q4 no longer silent on `files: []` + prose-only paths (#2746).**
  `check-evals-quality.sh` still FAILs unresolvable/`..`/absolute entries in the
  declared `files` array. It now also WARNs when `files` is empty/absent, the case
  is not `narration: true`, and `prompt`/`expected_output` contain a path-shaped
  token (`dir/…/file.ext`) that resolves to nothing under the skill or evals
  directory, the dodge that let compress evals 3/8/10 clear the gate while naming
  unreachable paths. Opt out with `narration: true` (schema field added) or declare
  a real fixture in `files`. Branch-like tokens and bare filenames stay out of scope.
  Host-shaped skips require a DNS-like first segment ending in an alphabetic label
  (so `v1.2/schema/config.json` stays in scope); the PROSE escape gate keeps only
  the reachable `../` check before the existence WARN.

## [0.15.10]

### Fixed

- **Static gates run against non-git plugin-cache installs (#2619).** `check-skill.sh` and
  `check-listing-budget.sh` no longer exit 2 with `Error: not in a git repo` when cwd is outside
  a git repository. Marketplace cache trees are plain directories; with
  `CHECK_SKILL_SKILLS_ROOT` (or `CLAUDE_PROJECT_DIR`, or an explicit listing-budget root) the
  non-git checks still run. Git-backed checks (3/8/9/13) skip with a note. Exit 2 remains only
  when no skills root can be resolved at all.

## [0.15.9]

### Changed

- **Docs:** qualify actionable `/plugin configure` examples in README and setup SKILL
  (`skill-quality@<marketplace>`; generated blocks use `@<marketplace>`) per Test E (#1360).

## [0.15.8]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  [`docs/extensibility-contract-smoke-tests.md`](https://github.com/melodic-software/claude-code-plugins/blob/8b5c850ec4a/docs/extensibility-contract-smoke-tests.md)
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.15.7]

### Added

- **Evals-presence ratchet for changed skills (#530 stage 1).** `check-skill.sh` accepts
  `--require-evals` (or `CHECK_SKILL_REQUIRE_EVALS=1`) and FAILs when `evals/evals.json` is
  missing for any skill shape. `check-changed-skills.sh` forwards that flag when a PR's
  changed set includes a new or modified `SKILL.md`, so untouched legacy skills stay green
  until edited. Default ad-hoc check behavior remains WARN-only for action-router-shaped
  skills.

## [0.15.6]

### Changed

- **Check 21 parsing contract narrowed (#1493).** Inline code spans, backslash escapes, and
  cross-line span carries are no longer modeled. A line with a backtick run or a backslash-escaped
  `<` declines directive hard verdicts and is skipped by the Form 1 and judgment detectors rather
  than attempting CommonMark pairing in `awk`. Fenced code blocks, container-nested fences, and
  indented-code ambiguity handling are unchanged. Spec:
  `skills/check/reference/fresh-eyes-declarations.md`.

### Fixed

- **Check 21 carries multi-line HTML comment state.** Delegation wording split across a multi-line
  comment (`<!--` on one line, body on the next, `-->` on a third) no longer satisfies Form 1 while
  the judgment line still WARNs. Directive classification still runs before comment stripping so
  `fresh-eyes-exempt` directives remain visible.

## [0.15.5]

### Fixed

- **Check 12 accepts a populated `when_to_use` with single-quoted triggers.** Skills no longer need
  a redundant `Use when:` prefix in `description` when triggers are already declared in
  `when_to_use`.

## [0.15.4]

### Changed

- **Two review findings on 0.15.3's single-pass scan, both verified before acting rather than taken
  on faith. Output is unchanged, and that was re-proved rather than assumed.**
  - The `strip_trailing_nl` wrapping the `disable-model-invocation` read was dead weight on every
    scanned file. `normalize_bool` opens with `trim_ws`, whose trailing `sub` uses `[[:space:]]`,
    a class that matches a newline, so the strip removed a strict subset of what the very next
    call removed. Confirmed by running both compositions over a value ending in newline plus
    spaces: identical output, and `[[:space:]]+$` strips a bare newline on its own.

    It is deliberately **not** removed from the `description` and `when_to_use` reads, where it runs
    before `strip_quotes`, which trims nothing: a value still ending in a newline has that newline
    as its last character, so the closing quote never matches and the quote marks would survive into
    the measured length. The asymmetry now carries a comment saying so, since it otherwise reads as
    an oversight worth fixing.
  - The FAIL check 2 message was an apostrophe dropped to avoid closing the enclosing
    single-quoted awk program, and read as a typo. Rephrased to refer to check 2 without
    an apostrophe rather than escaped. One apostrophe does not justify a `'"'"'` sequence
    inside an awk program.

  Whitespace handling is exactly where a "free" edit silently moves a number, so byte-identity was
  re-established rather than presumed: the per-file contribution rows were re-diffed against the
  pre-port baseline: **144/144 identical**, report identical.

## [0.15.3]

### Fixed

- **`check-listing-budget.sh` measures in ONE `awk` pass, so the command the quarterly routine tells
  an operator to run can actually finish (#2216).** `bash check-listing-budget.sh plugins/*/skills`
  took **289s** on Windows (Git Bash) and, run in the foreground by an agent, was **killed at 180s
  with exit 143 and zero output**. Re-measured at this branch's merge base before the port: **232s**
  for the same command. The cause was process-spawn cost, not the machine. The per-file loop spent
  at least **eleven forked subshells and five external process execs** (4x `awk`, 1x `tr`) on every
  one of the repo's ~200 `SKILL.md` files, on the order of 2,000 spawns. Process creation costs
  roughly two orders of magnitude more on Windows than on Linux, which is why CI (`ubuntu-24.04`)
  never surfaced it. That command is verbatim what #2023's procedure and
  `.github/recurring-schedule.json`'s `listing-budget-watch` row instruct, so on the one machine
  where the routine is actually driven, a report-only drift watch silently produced nothing.

  The same run now takes **2.2s**, and the output is **byte-identical**, which is the point rather
  than a hope. Both implementations were run over the same tree and their per-file contribution rows
  diffed, not just their reports: **144/144 rows identical**, aggregate 94,468 identical, top-10
  ordering identical. Per-file rows are the comparison that matters. Two files with offsetting
  extraction errors produce a matching aggregate and a clean report diff while the parser is broken.

  This is a **port, not a rewrite**: the awk program reimplements, behavior for behavior, the four
  helpers the loop shelled out to: `skill_frontmatter::extract`, `::field` (block-scalar unfolding
  for `|` and `>`, and the quote-aware trailing-comment strip including the doubled-single-quote
  case), `::strip_quotes` (one outer layer, double OR single, never both), and
  `normalize_bool`/`trim_ws`. Two behaviors the old pipeline got free from command substitution are
  reproduced explicitly and commented as such: trailing newlines stripped from the extracted
  frontmatter (so a trailing blank line cannot add a separator inside a block scalar, and an
  all-blank block counts as no frontmatter), and trailing newlines stripped from each field's value.
  Because corpus equivalence is not parser equivalence, four new fixtures pin the shapes most likely
  to diverge: a literal `|` block with a trailing blank, a single-quoted scalar with a doubled quote
  plus a trailing comment, and a multibyte description asserted **as an equivalence against the
  shell's own `${#var}`** rather than a hardcoded count, because awk `length()` and `${#var}` can disagree
  where awk counts bytes and the shell counts characters, and a fixed number would encode one
  environment's answer and fail elsewhere for the wrong reason.

  A fifth case bounds the wall clock over a 200-file corpus at **30s**. The bound is deliberately
  very loose against a ~1s target: this runs in required CI, and a tight timing assertion is a flaky
  gate, worse than the defect it guards. It fails only on a return to per-file process spawning,
  which is two orders of magnitude away.

  `skill-frontmatter.sh` is no longer sourced here (its helpers are the per-call execs that caused
  this); the library file is unchanged and `check-skill.sh` remains its consumer. No flag, no
  option, and no output format changed.

## [0.15.2]

### Changed

- **Two deferred judgment calls about `check-skill.sh` are now decided at their own sites**, so
  neither gets re-litigated from a false premise. No behavior changes, comments only.
  - **Check 5 keeps its backtick-form extraction.** #2179 deferred narrowing to markdown-link
    targets as "a separate call"; the call is made against measurement. Over the 196-skill corpus,
    122 unique backtick-form refs across 39 skills have no link form anywhere in the same
    `SKILL.md`, and all 122 resolve to a real file. Narrowing would delete that coverage at zero
    observed false positives. The comment also corrects the premise that keeps resurfacing: this
    check never matched bare paths in prose, only backtick-delimited refs and `](…)` link targets,
    both scoped to the `INTERNAL_DIRS` allowlist.
  - **Check 12's standing 4-skill warning floor is intentional**, and no
    `disable-model-invocation` carve-out is added. Upstream states that a dmi-true skill's
    "Description not in context, full skill loads when you invoke", so trigger phrasing there
    cannot route anything; each of the four was re-checked for a stranded phrase and none is
    stranded. Exempting dmi-true would hide the `kindle-dedrm` failure mode, a phrase reachable
    only from a skill the model can never match.

## [0.15.1]

### Fixed

- **A cross-skill citation reported as a broken internal ref pointed at the wrong directory.**
  Check 5 resolves every bare `context/…`-shaped path against the CITING skill's own directory, so
  a skill citing a sibling skill's supporting file failed with "no such file under the skill dir"
  while the file plainly existed one directory over. The message sent the author looking for the
  file where it could never be. When the unresolved path does resolve under a sibling skill of the
  same skills root, the finding now also names that sibling and the citation form that works:
  `${CLAUDE_PLUGIN_ROOT}/skills/<sibling>/<path>` in a plugin-shaped root, `../<sibling>/<path>`
  outside one, where that variable is undefined. Still a FAIL: the bare form really does resolve
  against the citing skill, so it is wrong regardless of where the file lives. The sibling hit is
  evidence, not proof. This check deliberately extracts prose and inline-code refs, so a generic
  path can collide with an unrelated same-named sibling file, and the original hand-verify wording
  is kept with the suggestion phrased conditionally. A path no sibling hosts is unchanged.
  Extraction is unchanged too: prose and inline-code refs are still in scope, deliberately.

## [0.15.0]

### Changed

- **Check 1 no longer requires a frontmatter `name`.** The field is optional and defaults to the
  directory name, which is already what the checker resolves a skill by. A declared name still has
  to be kebab-case and match its directory. A divergent one silently relocates the invocation.
- **Check 1 warns when a plugin skill's `name` repeats its directory.** There the field is not
  inert: it registers the bare `/<name>` alongside the namespaced command, and the picker appends
  that alias in parentheses to any row whose typed prefix matches it. Advisory, since a consumer may
  want the bare alias.

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.14.1]

### Fixed

- **A zero-padded integer override was parsed as octal.** `require_positive_number`'s
  `^[0-9]+$` accepts a padded value, but bash arithmetic and `printf %d` then read it in
  base 8: `CHECK_SKILL_LISTING_BUDGET_CHARS=0123` silently became 83, and `=08` was not a
  valid octal literal at all. It emitted invalid-octal diagnostics, rendered the budget as
  `0`, and still reported `OK` and exited 0. `CHECK_SKILL_LISTING_MAX_DESC_CHARS=010`
  likewise capped entries at 8 instead of the requested 10. Accepted integer overrides are
  now forced to base 10 at the one place the digits become a number. The ratio and fraction
  overrides are deliberately untouched. `0.01` is the documented default fraction and must
  keep its leading zero, and both reach only `awk`, which has no octal input.
- **A trailing YAML comment was measured as part of `description` / `when_to_use`.**
  `skill_frontmatter::field` returned the comment along with the value, which also hid the
  surrounding quotes from `strip_quotes` so the quoting was counted too. A fixture with
  commented `description` and `when_to_use` scalars measured 52 characters instead of 15,
  producing false overflow warnings and wrong contributor sizes. The field extractor now
  cuts a trailing comment quote-aware, matching the YAML reader the harness actually loads
  frontmatter with. Confined to the plain/flow branch: inside a block scalar a `#` is
  content, never a comment. This also corrects the per-skill entry cap (Check 2) and the
  trigger-preservation diff, which read the same fields.

## [0.14.0]

### Added

- **`check-evals-quality.sh`, a deterministic eval-quality lint beyond the
  schema**, run by `validate-evals` after schema validation and by the
  marketplace's `skill-quality-gate` CI lane over every eval set. The
  schema proves a case is structurally gradeable; this lint (bash + jq,
  no model invocation) flags content that undermines grading. FAIL tier:
  duplicate case ids (Q1) and names (Q2), empty/whitespace-only
  `expectations`/`assertions` items (Q3), `files` fixture entries that
  resolve to no path under the skill or evals directory (Q4). WARN tier
  (advisory, never fails the run): a case carrying both `expectations`
  and `assertions` (Q5), two cases sharing an identical prompt and files
  (Q6), vague whole-item criterion phrasing like "the output is good"
  (Q7), a thin sole-criterion `expected_output` (Q8), and a set with no
  refusal/guardrail or anti-pattern case per the playbook's rich form
  (Q9). Deliberately does NOT flag low case count. The marketplace's low
  volume is a recorded divergence from Anthropic's evaluation guidance,
  revisited when the deferred eval runner lands. Ships with a black-box
  contract test (`check-evals-quality.test.sh`, one seeded defect per
  fixture). The repo-wide baseline run found 2 real Q4 defects (prose
  annotations inside `files` paths, fixed at source) and 11 accepted
  advisory warnings.

## [0.13.0]

### Changed

- **The evals schema now requires a non-empty grading criterion on every
  case**: at least one of `expected_output` (non-empty string),
  `expectations` (non-empty array), or `assertions` (non-empty array)
  must be present (`anyOf` on the case object). Previously a case
  validated with only `id` + `prompt`, an eval with no success
  criterion, which contradicts the eval anatomy in Anthropic's evaluation
  guidance (a case that cannot be graded is not an eval; guidance now
  indexed in `docs/OFFICIAL-DOCS.md`). The `check` skill's
  validator-free structural fallback and the README schema contract state
  the same requirement, so all three surfaces agree. All 1,050 existing
  cases across the marketplace already satisfy the requirement, so no
  fixture changes; downstream consumers with criterion-free cases will
  now get a validation failure from `validate-evals` pointing at the
  case to fix.

## [0.12.2]

### Fixed

- **The vendor-sync-age check (Check 17) had no BSD `date` fallback at
  all.** `date -u -d "$SYNCED_VAL" +%s` silently failed and the whole
  advisory check no-op'd on BSD/macOS with no warning. Added a co-located
  `date -j -f '%Y-%m-%d' ...` BSD fallback, annotated `portability-ok:`
  since the shell-portability-lint gate's `date -d` guard only recognizes
  the `readlink`/`realpath` shape today.

## [0.12.1]

### Added

- **Check 22, `metadata.summary` length cap.** When the key is present, a value
  longer than 100 Unicode codepoints FAILs; an absent key emits nothing. The key is the
  generated skill cheat sheet's row source, and the cap keeps rows scannable. Length is
  counted in codepoints, not bytes. The measurement site pins a UTF-8 locale (fleet
  summaries carry em-dashes), and the value is read via
  `skill_frontmatter::metadata_field` + `strip_quotes`, so the trailing-comment strip
  matches how the sheet generator reads it.

## [0.12.0]

### Added

- **Check 21, fresh-eyes declaration conformance.** A skill step whose text reads as
  same-context judgment (curated POSIX-ERE heuristic, WARN-only) is expected to carry
  fresh-context delegation wording (`fresh-context` / `fresh context`) or a
  `fresh-eyes-exempt` directive within a per-file proximity window. Directive syntax is
  enforced: an unknown class or a missing `-- <reason>` FAILs; a directive with no
  judgment-language hit nearby WARNs as stale (advisory). Both detectors are fence- and
  inline-code-span-aware (literal examples in docs never trip them) and tolerate CRLF.
  Contract spec for authors: `skills/check/reference/fresh-eyes-declarations.md`; the
  heuristic list's curation policy lives there too. Fence matching follows CommonMark
  (an info-string line inside a fence is content, not a closer; a backtick opener
  carrying a backtick in its info string is prose, not a fence; opener indentation caps
  at three spaces; blockquote and list-marker prefixes are stripped first, so a
  container-nested fence still suppresses its body, while only a prefixed opener strips
  them in-fence so a quoted run cannot close an unprefixed fence, and a nested fence ends
  with its container, meaning blockquote DEPTH rather than mere marker presence, so an unclosed one
  cannot swallow the rest of the file), spans pair
  backtick runs of exactly equal length and carry an unclosed opener across line boundaries
  to the end of the paragraph (multi-backtick and multi-line spans hide their content).
  Escapes and spans resolve in one pass because CommonMark couples them: outside a span a
  backslash escape makes the next character literal (`` \` `` opens no span, `\<!-- ... -->`
  is text rather than a directive), while inside a span nothing is escaped, so a literal
  backslash before the closing run does not stop it closing. Each directive on a line is
  classified independently (a malformed one cannot borrow a valid neighbor's class), and
  delegation wording only counts when the same line names the worker or dispatch as a whole
  word. Embedded stems satisfy neither half ("agentless" is no worker, "Refresh context" is
  not the fresh-context wording).
- **Check 21 ships a stated parsing contract**
  (`skills/check/reference/fresh-eyes-declarations.md`, "Parsing contract"). It enumerates the
  markdown constructs the scanner models, names the ones it does not attempt (indented code
  blocks, mixed container stacks, paragraph-interrupting headings, multi-line HTML comments,
  reference definitions and link syntax), and states what happens when structure cannot be
  resolved. The scanner is a hand-written `awk` structure pass, not a CommonMark implementation,
  because the check has to run with nothing but a POSIX shell and `awk`; the contract makes that
  a bounded claim instead of an implicit promise to parse everything.
- **Structurally ambiguous placement withholds the hard verdicts.** A four-space-indented
  directive is either indented code or a list-item continuation, and the scanner cannot tell, so
  it emits neither `DIRECTIVE_MALFORMED` nor `DIRECTIVE_NOREASON` there (nor the stale WARN)
  rather than failing an author on a parser artifact. The judgment path still runs. The asymmetry
  is the whole argument: those two verdicts are hard FAILs, while the judgment verdicts are WARNs
  where a miss costs one nudge. Ambiguity cuts both ways: such a directive also cannot satisfy a
  nearby judgment step, so a literal exemption inside an indented example does not silence the
  warning that step deserves. This posture is specific to check 21. It must not be carried into
  a gate whose verdict is a security decision.

### Fixed

- **The directive name requires a terminator.** A prefix-only match read an ordinary comment about
  a longer identifier (`<!-- fresh-eyes-exemption is explained here -->`) as a directive and FAILed
  the skill on prose. The name must now be followed by `:`, whitespace, or `-->`.
- **YAML frontmatter is no longer parsed as markdown.** A block-scalar `description` carrying an
  example fence opened a fence that the closing `---` never ended, so the whole body was suppressed
  and the file passed silently with its judgment language and any malformed directive unexamined.
  The region is skipped and every structural carry resets at its terminator. Skipping it also drops
  four spurious judgment hits measured across this marketplace, all in a `description` field, which
  is listing metadata rather than a procedural step, so three advisory WARNs and one note go with
  them. No skill's pass/fail verdict changes.
- README check-count references were stale (still "eighteen"/"seventeen" after checks
  19–20 shipped); counts now derive from the current twenty-one and the checks list
  includes the injection-portability and fresh-eyes rows.

## [0.11.0]

### Added

- **`listing-budget` action + `check-listing-budget.sh`: reports the SHARED skill-listing budget,
  the aggregate limit nothing in the gate previously checked (#1404).** `check-skill.sh` check 2 only
  ever guarded the per-skill entry cap (`skillListingMaxDescChars`, 1536 chars); the shared budget
  every loaded skill draws from together (`skillListingBudgetFraction`, default 1% of the model's
  context window) had no check at all. Measured evidence found the aggregate overflowing by a large
  multiple with no gate ever reporting it. The new script pools one or more skills roots into one
  aggregate estimate against a documented, overridable default (8000 chars, the harness's own
  `SLASH_COMMAND_TOOL_CHAR_BUDGET` fallback) and reports the biggest contributors on overflow. It is
  always advisory (exit 0) since the live budget depends on a model's context window and a consumer's
  own settings, neither of which a static check can observe. Never hardcode
  `skillListingBudgetFraction`'s documented default as a resolved live value; `/doctor` is the
  authoritative source per machine. Wired into this repo's `skill-quality-gate` CI job as a report-only
  step pooling every plugin's `skills/` root into one marketplace-wide aggregate.

  The report counts only **listing-eligible** skills. A skill with `disable-model-invocation: true`
  is skipped: the invocation-control table at <https://code.claude.com/docs/en/skills> records
  "Description not in context" for that frontmatter, and "Hide individual skills" states it
  "removes the skill from Claude's context entirely". Such a skill spends none of the shared
  description budget, so counting it overstates the aggregate. A consumer's `skillOverrides` can
  free further descriptions via `"name-only"`, which repository content cannot reveal, so the
  figure is an upper bound for anyone who sets it. On this marketplace the filter excludes 51 of the
  183 `SKILL.md` files, leaving a reported **132 listing-eligible skills / 83,611 characters** as
  measured at this commit, still an order of magnitude over the 8000-char default, so the finding
  the check exists to surface is unchanged. (A figure without its commit goes stale: the population
  itself moves, so re-measure rather than quoting this one forward.)

  The flag is read through a normalizing comparison rather than an exact string match, since valid
  YAML can spell the same boolean as `true # manual-only`, `"true"`, `TRUE`, or with surrounding
  whitespace, and a bare `== "true"` silently re-counted every one of those. Comment-stripping is
  scoped to the boolean and deliberately never applied to `description` / `when_to_use`, where a
  whitespace-preceded `#` is content rather than a comment. YAML 1.1's `yes` / `on` aliases are not
  folded. The documented spelling is `true`, and over-matching would risk dropping a skill over a
  value the harness may read as a plain string.

  Input handling is fail-closed on operator error, while the budget verdict stays advisory: every
  numeric override is validated as a positive number and every explicit root must exist, both
  reported as the documented environment error (exit 2). Previously a nonnumeric override was
  either coerced to zero by `awk`, fabricating a zero-character budget and a bogus overflow WARN
  while still exiting 0, or crashed with an undocumented exit 1, and a misspelled root among
  several was silently skipped while its subtree vanished from an "OK" aggregate. A fixed
  `CHECK_SKILL_LISTING_BUDGET_CHARS` now takes precedence over the token/fraction reconstruction as
  its own documentation always claimed, announcing the ignored input rather than discarding it
  silently, and is labeled an override instead of the "documented default". The report header
  counts roots actually scanned rather than arguments given, and `--help` derives its range from the
  header block so editing that block can no longer clip or overrun the help text.

### Fixed

- **Check 2 now counts the description/when_to_use joiner (#1404).** The harness assembles a skill's
  listing entry as `description` + `" - "` + `when_to_use`, a literal 3-character joiner. Check 2
  summed only `len(description) + len(when_to_use)`, under-counting by 3 whenever `when_to_use` is
  populated, so an entry sitting exactly at the boundary could pass a cap it had actually crossed. Not
  currently binding at present description lengths in this repo, but wrong in exactly the direction
  the listing-budget work is about.

## [0.10.2]

### Fixed

- **Headless reconfigure recipe now preserves install scope (#1406).** The `claude plugin
  uninstall` → `claude plugin install ... --config` recipe in `skills/setup/SKILL.md` defaulted
  both halves to `-s user`. When this plugin is installed at `project` or `local` scope, that
  silently uninstalled a separate user-scope record while the effective project/local install kept
  loading, and the reinstall landed at a scope that does not load. Both commands now carry
  `-s <scope>`, sourced from what `claude plugin list` reports for this plugin, the same fix
  already applied to `session-flow` and `rate-limits` in #1393.

## [0.10.1]

### Documentation

- **`check` gotcha: markdownlint (check 6) defers to the consuming repo's markdownlint config, so
  run the checker from inside that repo (`#1153`).** Running the gate from outside the target
  repo, or against a marketplace-installed skill in the plugin cache (which carries no config),
  applies markdownlint DEFAULTS, so rules a repo deliberately disables (commonly `MD013`
  line-length, `MD041` first-line-heading, `MD060` table-pipe) fire as spurious failures on a
  skill that passes in-repo. This is the usual cause of a "shipped marketplace skill fails the
  marketplace's own gate" report, a wrong-config artifact, not a regression. The note also
  records the deliberate decision the report asked for: **injection blocks are not special-cased**.
  A declared `shell:` block with long lines is `MD013`-subject like any other content, and
  whether it fails is the consumer's markdownlint config's call (this gate never overrides it).
  The note documents this marketplace's own CI division of labor too (the skill-quality gate skips
  markdownlint; the hygiene lane lints all repo markdown, SKILL.md included, under the repo
  config). No behavior change; the CI gate over changed skills already exists.

## [0.10.0]

### Changed

- **`check` gives actionable guidance for a marketplace-installed skill instead of a bare
  "not found" (`#1152`).** A `plugin:skill` argument (e.g. `source-control:setup`), the common
  case when gating an installed skill, now prints exactly how to run the gate against the
  install: point `CHECK_SKILL_SKILLS_ROOT` at the cache skills dir, with the note that the cache
  is a **copy, not a git checkout**, so the git-backed checks (3 trigger-preservation, 8 vendor,
  9 stale-metadata) correctly no-op there (a "new skill / skipped" result is expected). A missing
  bare name now names the `CHECK_SKILL_SKILLS_ROOT` remedy too. SKILL.md documents the
  installed-skill resolution path.

  **Scope note: the originating report (`#1152`) is partly falsified.** It claimed the plugin
  cache "IS a git checkout of the marketplace repo, so HEAD exists" and asked to wire check 3 to
  it. Primary-source evidence contradicts this: Claude Code *copies* marketplace plugins into
  `~/.claude/plugins/cache` (docs: "rather than using them in-place"), and the on-disk cache
  carries no `.git`. Check 3's "new skill / skipped" on a cache path is therefore **correct
  behavior, not a bug**, since there is no rewrite baseline in a copy, and is not "fixed." The cache
  sub-layout (`<marketplace>/<plugin>/<version>`) is also undocumented and version-dir-churning,
  so the checker deliberately does **not** reverse-engineer it to auto-resolve a `plugin:skill`
  name; the target root stays operator-provided. First-class installed-skill resolution is left
  as a tracked follow-up.

## [0.9.0]

### Changed

- **Check 3 (trigger-keyword preservation), move exception.** A quoted trigger phrase
  dropped from a skill's listing text but present verbatim in a SIBLING skill's
  `description`/`when_to_use` under the same skills root now WARNs ("moved to sibling
  skill '`<name>`'") instead of failing, provided the sibling did NOT already carry the
  phrase at the base ref (a phrase it carried all along is coincidental overlap, not a
  move, and still FAILs). Rationale: the check exists to catch listing coverage loss.
  A deliberate trigger partition (a phrase relocating to a new sibling skill in the
  same change, e.g. session-flow's `--bg` cutover, #233) preserves routing, and the
  gate previously had no sanctioned path for it. Phrases absent from every sibling
  still FAIL. New regression tests cover the move path and the coincidental-overlap
  path.

## [0.8.0]

### Added

- **Check 19 (dynamic-context injection shell declaration), FAIL/WARN.** A `` !`command` `` /
  ` ```! ` injection defaults to `shell: bash`; on a host without Git Bash it falls through to
  the PowerShell tool, so a bash-only pipeline silently breaks (a 2026-07-21 fleet census found
  64 such skills across 26 plugins). When a skill carries injections and declares no `shell:`
  frontmatter, the check FAILs on detectable bash-only syntax (`/dev/null`, `command -v`, a pipe
  into a Unix text tool with no same-named PowerShell cmdlet) and WARNs on portable-looking
  commands (portability is not statically provable). A `shell:` declaration is trusted as the
  author's explicit choice, with no per-shell syntax validation. The scan is scoped to injected
  command text only, never prose or a plain ` ```bash ` example.
- **Check 20 (injection defensive fallback), WARN.** Injection failure/timeout/stderr semantics
  are undocumented, so an unguarded command can inline an error string into the prompt. The check
  WARNs on any injected command lacking a `|| <fallback>` continuation, per the pinned
  precompute convention. It matches the `||` continuation, not the literal `echo` (`|| printf` /
  `|| true` are valid fallbacks).

## [0.7.2]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention. Bash-only pipelines must not fall through to a
  PowerShell host.

## [0.7.1]

### Fixed

- **Check 8 (vendor/ byte-identical vs HEAD) no longer blocks a legitimate
  maintainer-run sync.** It previously failed on ANY `vendor/` diff vs the
  base ref, with no way to distinguish a hand-edit from a genuine upstream
  refresh via a vendored skill's own `update` action, the exact workflow
  those skills document as the sanctioned way to advance `vendor/`. The check
  now passes a `vendor/` diff when it is paired with a bumped
  `metadata.upstream-version` (the signal every such sync flow already
  produces in the same change) and still fails an unpaired diff, preserving
  the original hand-edit guard. Added `skill_frontmatter::metadata_field` (a
  new indentation-tolerant reader for `metadata:` sub-keys) since the
  existing `skill_frontmatter::field` anchors at column 0 and cannot see
  them. Two new regression tests cover both branches.

## [0.7.0]

### Added

- **Check 18 (precompute opportunity), advisory WARN.** Flags a `SKILL.md` that gathers
  deterministic, read-only context by telling Claude to run shell commands at invocation, when that
  output could instead be inlined at load time via `!`command`` / ```! dynamic-context injection (one
  preprocessing pass, no per-invocation tool round-trip). It is a heuristic, never a FAIL: it scans
  fenced shell blocks whose command lines are all read-only context-gatherers. Classification fails
  closed: a pure-reader allowlist plus a read-only-subcommand allowlist for `git`/`gh` (so an unlisted
  mutation like `git stash` or `gh pr merge` is never read-only), and any shell construct that can hide
  a second command or a write disqualifies the line: redirection, command/process substitution
  (`$(...)`, backticks), backgrounding/chaining (`&`, `&&`, `;`), a bare pipe into a sink
  (`git status | tee f`), and side-effecting or external-program options on an allowlisted reader
  (`find -exec`, `git diff --output`, `git diff --ext-diff`/`--textconv`). The `|| echo "<fallback>"`
  fallback form is the one preserved continuation.
  The check stays silent when the skill already uses any `!` injection. A static scan cannot tell an instruction-to-run block from
  an illustrative example, so the WARN is a candidate to hand-verify, not a defect; it reads fenced
  blocks only (not prose) and under-reports by design. Points at the official
  `#inject-dynamic-context` docs rather than any other plugin, so it stays valid in any consumer repo.

## [0.6.0]

### Added

- **Check 1 now enforces that frontmatter `name` matches the skill directory name.**
  `docs/PLUGIN-PHILOSOPHY.md` has always required it, but nothing verified it. Check 1 asserted
  only that `name:` was present and non-empty. The directory name is what Claude Code namespaces the
  skill by, so a divergent frontmatter `name` silently relocates the invocation the doctrine says
  the skill has, and because the slash-command picker labels rows by the resolved leaf name the
  drift never surfaced in the listing either. Lands as a deterministic FAIL rather than a warning:
  the whole catalog (144 skills) already conforms, so there is no debt to grandfather and no
  baseline file. A quoted value is unquoted before comparison, and an absent `name` still reports
  only the existing missing-`name` failure rather than a spurious second one.

## [0.5.0]

### Changed

- **`setup` skill refactored onto the uniform check/apply contract** (fleet conformance wave).
  `/skill-quality:setup` replaces the interactive-validation shape with `check` (default, read-only:
  resolves `skills_root` through the ladder, verifies the directory exists and enumerates skills,
  reports PASS/FAIL/INFO) and `apply` (non-interactive: routes a `skills_root` change through Claude
  Code's native prompt with the fresh-install-only `--config` headless semantics). The resolution
  ladder, the one-run `CHECK_SKILL_SKILLS_ROOT` override (still never persisted), the
  `/skill-quality:check` verification pointer, and the dated `pluginConfigs` claim are unchanged.

## [0.4.1]

### Changed

- **Freshness rider on the setup skill's `pluginConfigs` claim** (fleet
  conformance wave). The claim is re-verified, dated, and pinned to the
  release that introduced the behavior (≥ 2.1.207).

## [0.4.0]

### Changed

- Renamed the `skill-quality` skill → `check`. Update any `/skill-quality:skill-quality` invocations
  to `/skill-quality:check`; the plugin ID (`skill-quality`) is unchanged, only the skill's leaf name
  moved.

## [0.3.0]

### Added

- **Post-commit audit ref.** `CHECK_SKILL_BASE_REF` (default `HEAD`) selects the ref the git-backed
  checks (3 trigger-preservation, 8 vendor byte-identity, 9 stale-tracking metadata) diff the working
  tree against. The default still catches an uncommitted rewrite; pointing it before a change (e.g.
  `HEAD^` or a merge-base) and running on a clean tree catches an already-committed change that the
  `HEAD` == working-tree comparison would miss.

### Changed

- **Block-scalar descriptions are unfolded.** A `description: |` / `>-` block scalar is now expanded to
  its text before the length (2), trigger-preservation (3), and phrasing (12) checks, which previously
  operated on the `|` / `>` marker instead of the content.
- **Frontmatter must open on line 1.** The YAML frontmatter fence is required at line 1; content before
  it is no longer treated as frontmatter, closing a path where a stray `---` further down could satisfy
  check 1.
- **Unquoted `Use when:` triggers warn (check 12).** Trigger-drop protection (check 3) tracks only
  single-quoted `'phrase'` triggers; an unquoted `Use when:` list now raises a warning so those phrases
  get quoted and covered, rather than silently going unprotected.
