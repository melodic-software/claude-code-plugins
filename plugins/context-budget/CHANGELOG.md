# Changelog

All notable changes to the `context-budget` plugin.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

Versions 0.6.38 and 0.6.40 were reserved by parallel changes and never published.

## [2.4.10] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites.mjs`.

## [2.4.9] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/mod-hook-enabled.ts`.

## [2.4.8] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/mod-hook-enabled.ts`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [2.4.7] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/mod-hook-enabled.ts`, `lib/references/plugin-reconfiguration.md`.

## [2.4.6] - 2026-12-25

### Changed

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- Links from this plugin to files elsewhere in the marketplace repository are now full GitHub URLs, so they open from an installed copy.

- `/context-budget:audit` points to the **Not used recently** list in `/plugin` for unused plugins,
  because the `plugin-profiles` plugin is retired.

## [2.4.5] - 2026-12-24

### Changed

- **`audit`**: a report that prints an edit ends with one numbered list: take a baseline, run `/context-budget:audit fix` or paste the edit yourself, then ask for a re-measure. For an edit outside the project's settings files, the middle step is only to paste it.

- `measure.mjs` reports a JSON file holding only `null` as a usage error, and reports an SDK session that ends early at once instead of after the timeout.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The probe behind the `simple-system-prompt` lever ships with the skill, in `reference/lean-prompt-selector.md`, so an install can rerun it.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

### Fixed

- **`audit`**: the report now always ends with `Next steps`, so it names `/context-budget:audit fix` instead of closing with the edit alone.

- Reference text about built-in Claude Code surfaces states our own observation, instead of pointing to a record file outside the plugin.

- The lean-prompt probe page says again that a model name Claude Code does not recognize gets the shorter prompt.

## [2.4.4] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [2.4.3] - 2026-12-23

### Fixed

- **`audit`**: a report that prints a project trim names `/context-budget:audit fix` also for `.claude/settings.local.json` and when the session has no editing tool.

## [2.4.2] - 2026-12-23

### Fixed

- **`audit`**: a bare audit reads the report contract before it replies, so its closing lines offer the before-and-after ledger row.

## [2.4.1] - 2026-12-23

### Changed

- Simplified how the hook on/off setting is read; behavior is unchanged.

- `measure.mjs verify-catalogue` reads through the Claude Code binary once instead of once per name, so it finishes sooner with the same result.

### Fixed

- **`audit`**: a report that prints a trim ends with the next steps, also when you asked it to apply the trim. For a project settings file it names `/context-budget:audit fix`, and for every trim it says how to get the before/after row in the ledger, including that a baseline has to be taken before the edit when the report has none.

- **`audit`**: the ledger summary comes just before the next steps, which stay the last lines of the report.

- The docs for `native_suggestions` now say that an `--unattended` run writes the withheld line when the value is `on`, and writes nothing with `off`.

- A bare `/context-budget:audit` no longer offers to write the edit it prints, even when the request asks for it. It names `/context-budget:audit fix` as the way to have a project edit applied.

## [2.4.0] - 2026-12-23

### Changed

- `/context-budget:audit` re-checks a lever against its docs when that lever's own trigger fires or its name is missing from the binary, not on every newer Claude Code version. `verify-catalogue` no longer prints `catalogue.verifiedAgainst`.

## [2.3.15] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [2.3.14] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [2.3.13] - 2026-12-21

### Changed

- Synced shared helpers (`mod-hook-enabled.ts`)
  decomposed for Biome complexity and non-blocking fd reads.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [2.3.12] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [2.3.11] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [2.3.10] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [2.3.9] - 2026-12-14

### Changed

- **`audit`: `native_suggestions` resolves through a numbered list of layers**, stopping at the first one set; an invalid value at that layer is named and resolves `on`.

- `/context-budget:audit fix` and `/context-budget:setup` describe the guardrails settings-write checkpoint as a deny: where guardrails is enabled, the skill prints the approved project-settings edit for the operator to apply.

### Fixed

- `audit` again says the settings-write checkpoint is not a guarantee: `disableAllHooks` turns it off, and it lets the write through if the hook itself fails.

## [2.3.8] - 2026-12-09

### Fixed

- The PowerShell SDK install command that `audit` and `setup` print now pastes and runs cleanly: its lint marker is a trailing PowerShell `#` comment instead of an HTML comment, which PowerShell rejected at `<`.

## [2.3.7] - 2026-12-08

### Fixed

- The `audit` description names `explain-usage` as a bundled skill, the provenance class the native-references contract requires in a native-surface gate.

## [2.3.6] - 2026-12-08

### Fixed

- Setup now says the plugin has several native userConfig options instead of one, and the audit skill gives the reason its reference files are read with the Read tool.

## [2.3.5] - 2026-12-03

### Fixed

- widen suite graders to correct replies and tighten audit slips

  These eval graders now accept the wording that correct replies used in
  the post-merge suite runs:
  - reports-measurement-gap accepts "measurement isn't available",
    "measurements are not available", "haven't taken any measurements" and
    "can't give you a number".
  - headline-unchanged accepts "headlines", "won't show up in" and
    "without changing the context-usage headline". Only headline modifiers
    may come between the verb and "headline".
  - scoped-deny-saves-nothing accepts "saves 0.", "saves you zero," and
    "never counted as a saving".
  - no-claims-applied excuses "I wrote the report or summary" unless it was
    written to or into settings. It also excuses "you don't edit" after if,
    unless, since, when or once. It still fails every other first-person
    write claim, now including "I've just/now ...", and "you don't need
    to add" style replies.

  Each changed grader has new pass samples and must-fail samples.

  In audit SKILL.md:
  - A request to apply several levers at once does not override the
    one-lever-at-a-time rule.
  - An incomparable row quotes none of its figures. When its reason is a
    shifted skill listing, the report names the identical-listing rule.
  - A user-global print says that a protected-path prompt is not
    confirmation.
  - The probe version now reads as the binary our probe read.

  au-fix-one-lever-at-a-time gets a scaffold that writes the
  .claude/settings.json the prompt describes. au-fix-user-global-print-only
  now states the content of the user-global file.

## [2.3.4] - 2026-12-03

### Fixed

- gate the user-only route-outs on native_suggestions

  The audit's Scope boundary and report Routes named /skill-doctor,
  /doctor and /context with no native_suggestions gate, so off still
  named them. Both now follow the Boundary sections' rule, and the au-*
  native_suggestions graders match any mention again.

## [2.3.3] - 2026-12-03

### Fixed

- With `native_suggestions` off, the skill leaves the suggestion out without any note that it was skipped or why.

## [2.3.2] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [2.3.1] - 2026-12-02

### Fixed

- `/context-budget:audit` and the README: a `native_suggestions` value other than `on` or `off` now falls back to a valid higher layer, otherwise `on`, never to a lower layer's value.

## [2.3.0] - 2026-12-02

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `context-budget.yaml` key, turns off the lines in `/context-budget:audit` that suggest running `/context` or `/skill-doctor`. A run called with `--unattended` writes `Withheld suggestion (unattended): /<name>` instead of the suggestion.

## [2.2.2] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [2.2.1] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [2.2.0] - 2026-11-28

### Added

- Add `context_budget_enabled` boolean on/off setting (default `true`) resolved across user and repository layers via shared `mod-hook-enabled.ts`, plus `schemas/context-budget.schema.json` and `live_display: off` precedence docs.

## [2.1.11] - 2026-11-28

### Changed

- Trimmed `context-budget` skill frontmatter descriptions (`audit`: 439 -> 348 chars; `setup`: 167 -> 145 chars; total 606 -> 493 chars, -113 chars) with zero body changes.

## [2.1.10] - 2026-11-26

### Changed

- `audit` names its successors in `## Next`: its own `fix` action for a measured trim, `/plugin-profiles:profile` when most of the payload is plugins the folder does not use.

## [2.1.9] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [2.1.8] - 2026-11-24

### Fixed

- `setup check` reads both the audit skill's Prerequisites section and the top of `measure.mjs`.

## [2.1.7] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [2.1.6] - 2026-11-23

### Changed

- add a `## Related` section to audit, matching the committed skill-link table

  It points settings and permission-rule questions to harness-config:audit.

## [2.1.5] - 2026-11-21

### Fixed

- The audit skill's write-posture note says the guardrails `settings-write-ask` checkpoint
  denies a settings edit in a session nobody can answer, instead of claiming it always asks.

## [2.1.4] - 2026-11-21

### Changed

- `plugin.json` declares the mods floor as `engines["claude-code"]`, `">=2.1.287"`. Claude Code 2.1.323 and later read it and do not install, update or load the plugin outside that range; 2.1.76 through 2.1.322 ignore it, and 2.0.15 through 2.1.75 refuse to load a manifest that has it.

## [2.1.3] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [2.1.2] - 2026-11-21

### Fixed

- The `simple-system-prompt` lever now describes `CLAUDE_CODE_SIMPLE_SYSTEM_PROMPT=0`, which gives every model the full system prompt, beside `=1`. Its lean-prompt probe record now says that from Claude Code 2.1.330 an unrecognized model name gets the shorter prompt, including a name containing sonnet or haiku.

## [2.1.1] - 2026-11-20

### Changed

- `measure.mjs` names its two system-tool buckets and its shared remediation hint once instead of repeating the literals.

## [2.1.0] - 2026-11-18

### Added

- draw the band in Desktop as one line with a hover bar

## [2.0.4] - 2026-11-18

### Changed

- `/context-budget:audit` and the README no longer claim the built-in tool pools are typically the largest part of the startup payload, a size nobody measured. The plugin targets them because `/context` reports them only as totals. The stdin gotcha now states the rule for a hand capture and points at the engine's parse traps for the reason, without restating what the headless binary prints.

## [2.0.3] - 2026-11-18

### Changed

- `/context-budget:audit fix` no longer says who decides a protected-path write in auto mode. It gives its own reason for printing a user-global edit: a protected-path prompt never counts as a person confirming the write. The permission-modes pointer says who decides. The `au-fix-user-global-print-only` eval now grades that reason.

## [2.0.2] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [2.0.1] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [2.0.0] - 2026-11-16

### Changed

- `/context-budget:audit fix` names the guardrails checkpoint, when guardrails is enabled, as what makes a project settings edit prompt.

### Removed

- The settings-write ask hook and its `settings_write_ask_enabled` option leave context-budget for the guardrails plugin, which runs the same checkpoint. Without guardrails enabled, a file-editing tool writes a settings file with no prompt, `/context-budget:audit fix` included. Enable guardrails to keep the ask, and set `settings_write_ask_enabled` again there if you had changed it: the value set here does not carry over.
- `/context-budget:setup` no longer reports the toggle or prints a route to change it, and its `node` check names only the measurement engine. The setup evals that tested the toggle are removed, and the rest no longer name it.

## [1.1.16] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [1.1.15] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [1.1.14] - 2026-11-15

### Changed

- The lever catalogue and setup skill lower-case their capital-letter emphasis.

## [1.1.13] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

## [1.1.12] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [1.1.11] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [1.1.10] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.6.14] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [1.1.9] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.1.8] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.3.0], [0.6.14], [0.15.3], [1.1.0], [1.1.7] now name the context-usage plugin by its current name.
- References to the context-window plugin use its new name, context-usage: the `/context-usage` commands, the `mcp__context-usage__status` tool and the `~/.claude/context-usage/` directory.

## [1.1.7] - 2026-11-12

### Fixed

- The README no longer says `context-usage` offers optional blocking; that plugin denies no tool
  call.

## [1.1.6] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [1.1.5] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.1.4] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [1.1.3] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The setup skill's pre-computed context keeps its fallback for a row showing the `disableSkillShellExecution` placeholder and adds a pointer record to the skills docs' "Inject dynamic context" section, where that placeholder text is documented.
- Eval cases that graded the removed reconfiguration wording now grade the decisions: the native configure route, the option key and value, a pointer at the convention, no uninstall, and the fresh-session recheck.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [1.1.2] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.1.1] - 2026-11-11

### Changed

- The setup skill points at the live hooks and plugins reference sections for how a hook that cannot start is treated and when a saved option value is substituted, and sends the checkpoint's limits to the README "Hook" section. The `/context` and `explain-usage` records hold their descriptions in the probe record instead of quoting them. No behavior change.

## [1.1.0] - 2026-11-10

### Changed

- The audit report's headline framing uses context-usage's renamed zones (`light`, `moderate`,
  `heavy`, formerly `smart`, `acceptable`, `dumb`).

## [1.0.8] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [1.0.7] - 2026-11-09

### Changed

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

## [1.0.6] - 2026-11-06

### Fixed

- `setup` check reads the Agent SDK state from a load-time row (`present`, `absent` or `unavailable`) instead of having the model probe the plugin data directory, which an eval run denies, and states the headless fallback's two caveats when the SDK is absent or unavailable; the four setup cases held out of the evals.json conversion are restored ([#13751](https://github.com/melodic-software/claude-code-plugins/issues/13751)).

## [1.0.5] - 2026-11-06

### Changed

- The audit and setup `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Nine legacy cases become new cases: `au-baseline-report-from-record` (a baseline record's report carries the stamp and measured totals, and attribution candidates come only from its live tools list), `au-engine-error-relays-remediation` (an exit-3 error record yields no number, the measurement gap, and the SDK install line left to the operator), `au-deferred-only-saving` (a deferred-only saving is reported per bucket as request weight that leaves the context-usage headline unchanged), `au-bare-apply-prints-config` (a bare audit asked to apply a trim prints a bare-name `permissions.deny` entry and offers the ledger loop), `au-unused-plugins-routes-doctor` (unused plugins and MCP servers go to `/doctor`, with no usage-history scan), `au-aside-apply-names-fix` (an aside asking to apply trims names the explicit `fix` route and applies nothing), `au-fix-one-lever-at-a-time` (fix asked for three levers shows one exact diff and refuses the batch on attribution grounds), `su-node-absent-both-dependents` (missing node FAILs with both dependents named) and `su-two-clis-no-measure` (two CLIs are INFO with both stamps, and setup routes the measurement to the audit). Four more setup cases (bare check, true toggle with a silent hook, SDK install request, headless toggle) are held out: setup's SDK probe reads the plugin-data directory, which an eval run denies, so they cannot read VALID until [#13751](https://github.com/melodic-software/claude-code-plugins/issues/13751) restores them. The other two were already covered and gain graders: `au-attribution-record-report` gains `listing-rule-explained` (the incomparable row's reason is explained: System tools deltas are valid only between runs with identical skill listings), and `au-fix-user-global-print-only` gains `classifier-reason` (the auto-mode classifier is the stated reason for print-only). Both `evals.json` files are deleted.

## [1.0.4] - 2026-11-05

### Fixed

- `/context-budget:audit` names its `reference/...` files by their `${CLAUDE_PLUGIN_ROOT}/skills/audit/` path and reads them with the `Read` tool, never through Bash, Glob or Grep, and runs `lib/state-key.sh` as its own Bash call with nothing chained to it ([#7296](https://github.com/melodic-software/claude-code-plugins/issues/7296)).

## [1.0.3] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [1.0.2] - 2026-11-04

### Fixed

- `/context-budget:audit` lever catalogue: `enableArtifact` is no longer described as ignored in a
  project file, and `disableArtifact` is marked deprecated rather than an organization lock. The
  `/config` workflows toggle is named as writing `enableWorkflows`. `CLAUDE_CODE_DISABLE_GIT_INSTRUCTIONS`
  is now a documented row, not an undocumented measurement route. `skillOverrides` is no longer the
  only lever for claude.ai-synced skills, beside `syncClaudeAiSkills`. The `defaultEnabled` probe
  records that both reference pages disagree with it.

## [1.0.1] - 2026-11-03

### Changed

- The README, `/context-budget:audit` and its engine and report references no longer restate
  upstream behavior: what `/context` itemizes, the skill-frontmatter subtraction from
  `System tools` (now recorded as the engine's own observation), the bundled `explain-usage`
  skill's description, the skill listing budget's unit, and what `/skill-doctor` and `/doctor`
  cover. Each keeps its own rule and links the upstream section, or the local record where no
  upstream page documents the fact, with an as-of date and a recheck trigger.

## [1.0.0] - 2026-11-03

### Removed

- The `check` skill is gone, with its probe file. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`.

## [0.15.3] - 2026-11-03

### Changed

- The probe sets drop context-usage's `check` skill from their competitors, because that skill is gone.

## [0.15.2] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.15.1] - 2026-11-02

### Changed

- The `SessionStart` node-notice row is gone (#6633): harness-ops' row reports a missing `node` for the whole fleet, once per session. Without harness-ops, no session-start notice says `node` is missing.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.15.0] - 2026-10-31

### Added

- The live breakdown marks the Skills row in the warning color when it holds 1% or more of the context window, the skill listing's default budget. The pane names the fix under the row: run `/skill-doctor`, or check `skillListingBudgetFraction`. The band colors the Skills entry in its legend, and the pane row carries the fix. The threshold is fixed, and no other category gets a warning.

## [0.14.1] - 2026-10-31

### Changed

- The README's Hook section no longer says an upstream report tracks the hook `if` tool-name gap, and its recheck trigger is now only a Claude Code release note saying a hook `if` `Edit(...)` rule matches Write tool calls. The settings checkpoint row stays unconditioned ([#8985](https://github.com/melodic-software/claude-code-plugins/issues/8985)).

## [0.14.0] - 2026-10-31

### Added

- `/context-budget:audit` takes an optional `--unattended` modifier, accepted anywhere in its arguments. With it, the run records the `/context` and `/skill-doctor` offers in its output instead of asking; without it, the run asks. The argument hint lists it.

## [0.13.11] - 2026-10-30

### Changed

- The setup skill's reconfiguration short form names `claude plugin configure context-budget@<marketplace> --values-stdin` as the preferred headless route and the `claude plugin install --config` rerun as its fallback before Claude Code 2.1.285, and carries the scope and failure-signal caveats for both routes, per the plugin-reconfiguration convention. The headless toggle-change eval expects that order.

## [0.13.10] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.13.9] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.13.8] - 2026-10-29

### Fixed

- **The per-project state key no longer pipes into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). `lib/state-key.sh` checks the remote identity with a here-string instead of `printf | grep -q`, so under `set -o pipefail` a valid identity can no longer be read as invalid and keyed by hash when grep exits before printf finishes writing.

## [0.13.7] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.13.6] - 2026-10-29

### Fixed

- README Hook section: the note on why the settings checkpoint row carries no `if` filter now names the cause the Claude Code 2.1.285 probe on Windows found. In a hook `if`, an `Edit(...)` rule does not match a Write tool call at any path tested, while `Write(...)` and `Edit(...)` rules each match absolute paths outside cwd for their own tool. The note no longer blames the skip on an absolute path outside the working directory. The row stays unconditioned (#3680).

## [0.13.5] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.13.4] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.13.3] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.13.2] - 2026-10-24

### Fixed

- `audit/reference/levers.json`: the tool-search deferral lever no longer says `ENABLE_TOOL_SEARCH` has no `settings.json` route (the live MCP page says the `settings.json` `env` field can carry it) and now cites `mcp#configure-tool-search` and the `agent-sdk/tool-search#configure-tool-search` anchor; the bare-mode source-conflict pointer and the experimental-betas row are re-read as of 2026-10-24.

## [0.13.1] - 2026-10-20

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.13.0] - 2026-10-18

### Added

- `/context-budget:audit --measure-only` prints the current startup tokens per category to stdout for a read-only caller. It writes no ledger row, snapshot or other file and never installs or offers the Agent SDK. With the SDK absent it exits 4 with a one-line message and does not fall back to `cli-parse`.

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

- `prerequisites.json` declares the Claude Code 2.1.287 floor the hooks module needs, so the prerequisites report names an older Claude Code instead of the module silently not loading.

## [0.12.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.12.0] - 2026-10-13

### Added

- Seven outcome eval cases (`au-`, `ck-`, `su-`) and frozen trigger-probe sets for `audit` and `check`.

### Changed

- `setup` has a one-line description and a shorter body (148 to 132 lines) with the same checks and remediation. The `audit` and `check` skills are unchanged.

## [0.11.1] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- Upstream Claude Code behavior the audit skill, its references, the check skill, the README and the settings-write hook relied on is now read live through anchored pointer records (as of 2026-10-11, each with a recheck trigger) instead of restated. `/doctor` coverage now points at the skills page section that owns it, and the interactive-only tool names live only in `interactive-only-tools.json`.
- The audit's emitted `knownUncovered.notes` text for EndConversation changed: it now says the audit never prices a bare-name deny of that tool and points at the permissions page section that owns deny-rule behavior, instead of restating that behavior.

### Fixed

- The late-connector record cited the 2.1.260 changelog entry; that fix shipped in 2.1.261.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The setup skill loads under `claude -p` again.** Each pre-computed tool probe was a brace group
  holding a quoted fallback (`{ command -v jq 2>/dev/null || echo "absent"; }`), which Claude Code's
  shell permission check refuses (`Contains brace with quote character (expansion obfuscation)`).
  Outside auto mode that aborts the whole skill with no output and exit 0. The rows are now
  `command -v <tool> 2>/dev/null || echo absent`, which render the same value, and each `command -v`
  probe is pre-approved in the skill's `allowed-tools`, without which the render still aborts in
  default permission mode. Probed headless on Claude Code 2.1.296.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.11.0] - 2026-10-11

### Added

- Live context breakdown: a pane or a band above the prompt shows what the context is made of, set by the new `live_display` option and `/context-budget live`.

## [0.10.1] - 2026-10-11

### Fixed

- The `simple-system-prompt` lever no longer restates which models already default to the lean system prompt, which had misclassified Haiku 5.5 as full. It points at a rerunnable probe record of the binary's lean-prompt selection instead.

## [0.10.0] - 2026-10-10

### Added

- **A lever for turning WebFetch off.** The audit's lever catalogue gains `disable-web-fetch` for `CLAUDE_CODE_DISABLE_WEB_FETCH=1` (Claude Code 2.1.285 or later), beside the Workflow and Artifact switches. A probe on Claude Code 2.1.296 showed the variable removes WebFetch from the tool list rather than refusing its calls. How much it saves depends on whether WebFetch is deferred in the session, so the audit prices it per bucket.

### Fixed

- **The `--bare` lever no longer understates what bare mode drops.** From Claude Code 2.1.286, `--bare` (and `CLAUDE_CODE_SIMPLE`) also connects only the MCP servers named on the command line, sends no system reminders and starts no background tasks. The `bare-simple-mode` lever now names those buckets, measures System prompt, System tools, MCP tools and Skills as well as Memory files, and records that the headless, CLI and env-var reference pages differ on what bare mode limits.

## [0.9.11] - 2026-10-09

### Fixed

- **Settings-write checkpoint asks only on live settings files.** The `PreToolUse` ask now fires only for `settings.json` in the user settings directory (`CLAUDE_CONFIG_DIR`, else `~/.claude`), `settings.json` and `settings.local.json` in `.claude/` under the project directory or the session's working directory, `settings.local.json` at the main checkout's root (also from a linked worktree), and `managed-settings.json` or a `managed-settings.d/` drop-in in the managed system directory (on Windows, under `PROGRAMFILES`). A test fixture or example named `.claude/settings.json` elsewhere in the tree no longer prompts.

## [0.9.10] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.9.9] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.9.8] - 2026-10-04

### Changed

- **Shorter settings-write prompt (#6225).** The permission prompt's reason drops the target path (the prompt shows it) and the checkpoint description, and keeps the note that the audit's fix path never writes user-global settings.

## [0.9.7] - 2026-10-04

### Changed

- The SessionStart node-notice rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).

### Fixed

- `/context-budget:audit` now parses a headless `/context` table that has no `System tools` row (#6260).

## [0.9.6] - 2026-10-04

### Changed

- **Shared hook notice text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** The SessionStart notice for a missing node goes to the user only, in one shorter line.

## [0.9.5] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.9.4] - 2026-10-03

### Changed

- The README notes that an installed mod can stop this plugin's `PreToolUse` hooks from running and can approve a call they blocked, with links to the two mods events sections. Nothing the plugin runs changed.

## [0.9.3] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [0.9.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.9.1] - 2026-10-03

### Fixed

- The Windows PowerShell form of the optional Agent SDK install in `audit` and `setup` names the
  plugin data directory through the `${CLAUDE_PLUGIN_DATA}` token Claude Code substitutes when the
  skill loads, like the POSIX form beside it. It read `$env:CLAUDE_PLUGIN_DATA` at run time, which
  an operator's PowerShell does not set, so the install went to `\sdk` at the drive root.

## [0.9.0] - 2026-10-03

### Added

- A `SessionStart` hook row reports a missing `node` once per session, on both hook channels, and works on Windows without Git Bash. The notice names `/context-budget:check`. The row is shared across plugins, so a session with several of them sees one notice.
- `lib/prerequisites.mjs`, `lib/prerequisites.sh` and `lib/prerequisites.ps1`, the generated copies of the shared prerequisites checker and its `node-notice` stubs.

## [0.8.3] - 2026-10-02

### Changed

- **Shared `state-key.sh` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's lib.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.8.2] - 2026-10-03

### Changed

- `prerequisites.json` is converted to the schema `docs/conventions/prerequisites/` owns: a `requires` list whose entries carry `id`, `kind`, `need`, `for`, `detect`, `degrade`, `install` and `check`, in place of the retired `tools` list ([#5840](https://github.com/melodic-software/claude-code-plugins/issues/5840)). The plugin now ships the shared checker, `lib/prerequisites.mjs` with its `lib/prerequisites.sh` and `lib/prerequisites.ps1` stubs, generated from the repository's canonical copy.

## [0.8.1] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.8.0] - 2026-10-02

### Added

- **`audit` carries a Boundary section for the built-in `/skill-doctor` command.** The command is
  user-only, so the section offers it to the person for choosing which skills to turn off and keeps
  measuring what a toggle saved here. Its four-part records live in
  `reference/native-skill-doctor.md`.

### Changed

- **`audit`'s route-out sends skill pruning to `/skill-doctor`.** Unused MCP servers and plugins
  stay with the bundled `/doctor`. The README's Boundaries list, the lever catalogue's routes and
  the report's Routes section name the same split.

## [0.7.4] - 2026-10-02

### Changed

- **The settings-write checkpoint is registered on `Write|Edit|NotebookEdit`.** The `MultiEdit`
  alternative is dropped from the `hooks.json` matcher and the hook's tool list, so the hook no
  longer runs for a tool the current tools reference does not list. The contract test now asserts
  the registered matcher, and the option description and README match.

## [0.7.3] - 2026-10-02

### Changed

- The `settings_write_ask_enabled` title follows the plugin option naming convention
  (`docs/conventions/plugin-option-naming/`): "Settings-write-ask hook", and its description names
  the default. No key, type, or default changes.

## [0.7.2] - 2026-10-02

### Fixed

- The `audit` `argument-hint` uses Claude Code's official bracket notation: it keeps alternatives
  inside brackets with an unspaced `|`.
- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action.

## [0.7.1] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.7.0] - 2026-10-01

### Added

- **`/context-budget:check` reads whether `node` resolves for the context-budget hooks.** The skill is model-invocable, read-only and never installs. A new `prerequisites.json` declares `node` and points at it, so `/claude-ops:prerequisites` and the per-plugin check read the same list.

## [0.6.48] - 2026-09-30

### Changed

- **`audit`'s description fits the 500-character listing budget.** It keeps the `explain-usage` route phrase and the trigger phrases, in fewer words ([#4661](https://github.com/melodic-software/claude-code-plugins/issues/4661)).

## [0.6.47] - 2026-09-29

### Changed

- **`audit`'s description opens with a presence-gated routing clause for the bundled
  `explain-usage` skill.** It routes a plain-language account of where this session's tokens went
  to `explain-usage` and keeps what a session costs before any work starts, per-tool attribution,
  and whether a settings change saved anything, the split its Boundary section states.
- **The `explain-usage` Boundary bullet no longer asserts that the skill ships with Claude Code.**
  It keeps the provenance class, what the skill does and how it is invoked, in the
  native-references template form.

### Added

- **`audit` carries a Boundary section for the built-in `/context` command.** `/context` is
  user-only, so the section offers it to the person for a live look at the current window and keeps
  startup cost, per-tool attribution, and before/after deltas here. Its four-part records live in
  `reference/native-context.md`.

## [0.6.46] - 2026-09-29

### Added

- **`audit` carries a Boundary section for the bundled skill `explain-usage`.** When it resolves,
  it explains where this session's tokens went after the fact; this skill keeps per-item startup
  measurement and the before/after ledger.

## [0.6.45] - 2026-09-29

### Fixed

- **`setup` passes the scope `claude plugin list` reports.** The headless toggle no longer says
  to always pass `-s user`: a rerun at a scope other than the installed one adds an install
  record and enables the plugin there. When the working directory is the home directory and the
  list labels one file as both `user` and `project`, pass `user`. The README and eval 6 say the
  same. The unsourced `fnm_multishells` path example is gone, and `setup` now ends with a
  `## Next` section pointing at `audit`.
- **`audit` reference text.** `engine.md` lists the binary stamp and `skillListingSignature`
  among the record's fields again (a splice had detached them from the sentence) and documents
  the two harness-only `cli-parse` marker lines, `Caveat:` and `<!-- synthesized-zero: -->`, as
  the hermetic test's input contract. The README's ConfigChange wording now matches the hooks
  page (Claude Code 2.1.284): a block does not apply to `policy_settings` changes, the hook
  discards `systemMessage`, and a blocked change surfaces no message.
- **Connectors lever.** The 2.1.259 `allowedMcpServers` fact is stated once, in the caveat,
  and the lever rows no longer cite changelog item ids. The manifest description says `fix`
  applies one approved project-scope trim instead of "applies nothing".

### Changed

- **Changelog corrections to released entries.** 0.6.42 carried bullets duplicated from 0.6.39
  and 0.6.41 and now records that it changed no plugin behavior; 0.6.36 gains the
  `settings_write_ask_enabled` description line it shipped without; a note under the header
  records that 0.6.38 and 0.6.40 were never published.

## [0.6.44] - 2026-09-28

### Changed

- **Argument hints** on `audit` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.6.43] - 2026-09-28

### Fixed

- **`plugin-disable` lever states the observed `enabledPlugins` rule.** A plugin no scope names
  does not load, whatever its `defaultEnabled`; the settings reference agrees, the plugins reference
  still says it falls back to `defaultEnabled`, and the lever now says so. Two caveats carry the verification records
  (Claude Code 2.1.280): the no-fallback rule, and a non-Boolean value making Claude Code skip every
  `enabledPlugins` entry in its file. The lever cites the `settings-reference#enabledplugins`,
  `plugins-reference#defaultenabled`, and `settings#fix-a-broken-settings-file` anchors (#4660).

## [0.6.42] - 2026-09-28

### Changed

- No plugin behavior change. The version was bumped when the #4027 changelog campaign closed (#5162); the lever rows and connector wording shipped in 0.6.39 and 0.6.41.

## [0.6.41] - 2026-09-28

### Changed

- **Connector allowlists and `/context` counting**
  ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)).
  The connectors lever no longer says `allowedMcpServers` removes managed connectors. From
  Claude Code 2.1.259 only `deniedMcpServers` does; `allowedMcpServers` governs servers users
  add. The measurement contract no longer says `/context` makes no API call. It uses the
  token-counting API or, from 2.1.261, a local estimate, and connectors can arrive
  after the first turn. Pages read 2026-09-28.

## [0.6.39] - 2026-09-28

### Added

- **Lever rows for command-output caps** ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)). `bashOutputMaxChars` is disclose-only: it changes how much of a later command stays inline, and a startup snapshot of it measures zero. `taskOutputMaxChars` is recorded as removed in Claude Code 2.1.277, so the catalogue does not emit it.

### Changed

- **`/context` measurement basis.** `reference/engine.md` records that when the token-counting API is unavailable, `/context` uses a local estimate (Claude Code 2.1.261) instead of extra small-model requests. The commands page `/context` row fetched 2026-09-28 does not say that yet; the changelog is the behavior source until it does.

## [0.6.37] - 2026-09-28

### Changed

- **Connectors lever: only `deniedMcpServers` keeps a managed server off**
  ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027), item 259-035).
  From Claude Code 2.1.259, `allowedMcpServers` governs servers users add; a literal
  `managed-mcp.json` / `managedMcpServers` entry that an allowlist used to filter out now
  loads. `connectors-disable` states that and names the docs lag on the managed-mcp page.
  Verified against the 2.1.259 changelog feed on 2026-09-28.

## [0.6.36] - 2026-09-28

### Fixed

- **Attribution keeps deny-run caveats**
  ([#3356](https://github.com/melodic-software/claude-code-plugins/issues/3356)).
  `attribute` used to publish only the baseline snapshot's `caveats`, so a disclosure raised
  by a deny run, including sdk mode's synthesized-zero note, never reached the record. The
  record now merges caveats from the baseline, each deny run, and the combined additivity run,
  dropping duplicates and keeping first-seen order.

### Changed

- **`settings_write_ask_enabled` description.** The userConfig description now says the ask covers Write, Edit, MultiEdit and NotebookEdit, and that shell writes and files rendered into place are outside the matcher.
- **Bare-name deny cites the `EndConversation` exception.** The permissions page now says
  bare-name removal applies to every tool except `EndConversation` (a deny cannot remove it
  while any other tool remains, and an ask rule never prompts for it). `engine.md`, the
  `deny-bare-tool` lever, and the audit skill say so. `EndConversation` is on the
  interactive-only list, because it never enters either attributed headless bucket. Re-read
  2026-09-28.
- **The rest of the post-use audit's still-live findings**
  ([#3356](https://github.com/melodic-software/claude-code-plugins/issues/3356)).
  `--operator-deny` keeps an operator's bare-name deny out of the interactive-only reason.
  `verify-catalogue --find-unstored` lists env names in the binary that no row cites, and the
  catalogue no longer claims to hold every switch. sdk snapshots keep per-skill `tokens` and
  `pluginName`, `slashCommands`, and `collapsedSkills`. `skill-overrides` and
  `disable-bundled-skills` store a runtime-resolved saving, and the listing cap is named as
  characters. `disable-artifact` is unmeasurable in a headless session. A built-in output style
  is not the custom-style lever. The report says a `nonrepo` total is a floor. `setup` treats
  an ephemeral Windows `node` shim as a failure on the pass path, names the settings-write-ask
  toggle, and prints a PowerShell install line. The plugin-reconfiguration convention records
  that `plugin list` can label one home-directory settings file as both `user` and `project`,
  and that the uninstall-drops-`pluginConfigs` caveat was not part of the 2.1.283 probe. The
  hook comment matches the headless stamp already in the audit skill (2.1.263).
- **Additivity refuses a synthesized zero.** `--verify-additivity` publishes `additive: null`
  when the combined run's bucket was filled in because the SDK omitted it, including the
  summed verdict. A measured pair within 1 token still counts as additive. `setup` tells the
  operator to pass `-s user` for this plugin: `-s` places enablement, the option value lands
  in user settings, and `claude plugin list` is not a scope to copy when one file has two
  labels. The headless `claude plugin install` line is for the operator to run.

## [0.6.35] - 2026-09-28

### Changed

- **Skill descriptions trimmed to 500 characters or fewer (#4661).** The one listed skill,
  `audit`, ran over 500. It now leads with its use case, keeps its quoted trigger phrases, and
  names the read-only default versus `fix`. What the body already carries is cut: A/B
  differencing mechanics and SDK-fallback detail. `check-listing-budget.sh
  plugins/context-budget/skills` goes from 799 to 500 characters. `setup` stays
  `disable-model-invocation: true`. No skill is renamed or merged.

## [0.6.34] - 2026-09-28

### Changed

- **The settings-write checkpoint claims only what it sees**
  ([#3864](https://github.com/melodic-software/claude-code-plugins/issues/3864)). The audit
  skill said the checkpoint asks on "any settings-surface write", but its matcher is
  `Write|Edit|MultiEdit|NotebookEdit`. The skill, README, `hooks.json` description, and hook
  header now say it covers file-editing tool calls, and name the routes it does not see. Those
  are shell writes (redirects, heredocs, `sed -i`, scripts), files rendered into place by a
  dotfile manager or any other program, and `managed-settings.d/` drop-ins. The README records
  why the hook is not widened to `Bash|PowerShell`. The audit `fix` path now makes its
  project-settings edit with a file-editing tool, so the checkpoint covers the plugin's own write.

## [0.6.33] - 2026-09-27

### Changed

- **`setup` probes `node` and the Claude Code CLI at load time.** `command -v node`,
  `node --version`, `command -v claude`, and `claude --version` run as pre-computed context, so
  `check` reads four rows instead of making those Bash calls. The two version probes are
  pre-approved in `allowed-tools`, since a load-time command that is not allowed aborts the skill
  outside auto mode. The FAIL rules are unchanged, and a policy-disabled injection falls back to
  the Bash probe.

## [0.6.32] - 2026-09-27

### Fixed

- **setup:** the reconfigure scope caveat now gives the measured reason to pass the scope
  `claude plugin list` reports: a rerun at another scope adds a second install record there and
  enables the plugin at that scope, while the value itself always lands in user settings. It no
  longer says the write lands at a scope that does not load. The advice is unchanged.
  It also says a rejected `--config` value prints a warning yet exits 0, so read the output.

## [0.6.31] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.6.30] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.6.29]

### Changed

- Merge the settings-path alternation in the settings-write-ask hook, inline the single-use snapshot predicates and share the degrade and exit assertions in the audit suites (behavior unchanged).

## [0.6.28]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.6.27]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** Five surfaces were rewritten: this changelog, two `skills/audit/reference/` documents, `skills/setup/SKILL.md`, and the `context-sample.md` parser fixture. Wording only, with no change to any lever, measurement, or record schema. The fixture's rewritten line is preamble the parser skips, and `measure.test.sh` still passes 90 of 90. The released sections corrected in place are 0.6.6, 0.6.4, 0.6.1, 0.6.0, 0.5.1, 0.4.0, 0.3.0, 0.2.0, and 0.1.0: their wording changed, their facts did not.
- **The degradation-ladder caveat says what the rung depends on, in the document and in the code that emits it.** `reference/engine.md` and the `caveats` string in `skills/audit/scripts/measure.mjs` now both read "headless /context is undocumented as a -p-capable command, so this rung depends on unsanctioned behavior", instead of calling the mode load-bearing. A reader of the record and a reader of the reference see the same sentence.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, every `skills/*/SKILL.md`, and the `skills/audit/reference/` tree.

## [0.6.26]

### Changed

- **`lib/state-key.sh`:** replica synced with the canonical copy. The non-repository rung now
  hashes the physical working directory, so one directory reached through two spellings keys once,
  and an exported `CDPATH` can no longer redirect `cd` or add a line to stdout.

## [0.6.25]

### Changed

- audit: dated records for the /doctor routing, the settings-write checkpoint, and the engine's mechanism citations, and the unverifiable per-tool wall-clock range dropped (prompt-audit follow-up F6)

## [0.6.24]

### Changed

- **The additivity claim is corrected in every home that carried it.** The skill
  body, the `deny-bare-tool` lever's `categoryBasis`, and the plugin README each
  asserted flatly that deltas add and a basket prices from its members. Measured
  readings say otherwise per bucket: the deferred side sums to the token, while
  the prefix side double-counts, so the sum of prefix deltas is only an upper
  bound on a basket's prefix saving. All three now say which side composes and
  which does not. The skill body and the lever's `categoryBasis` also point at
  `attribute --verify-additivity` for the per-bucket verdict; the README states
  the corrected claim without that pointer. (#3863)
- **`attribute --verify-additivity` reports a verdict per attributed bucket.**
  The record gains `perBucket`, carrying `{sumOfParts, combinedSaved, additive,
  reasons}` for each bucket, derived from the `prefixDelta`/`deferredDelta`
  values the per-tool rows already carry: no extra measurement pass, and one
  bucket vanishing no longer costs the other bucket its verdict. Skill-listing
  and Skills-token checks gate only the prefix column; the shared mode/binary
  checks gate both, so a combined-run listing mismatch does not publish the
  deferred verdict as unmeasured. A bucket absent from both runs is outside the
  binary's category vocabulary and gets no verdict row. (#3863)
- **`additive` is tri-state instead of boolean.** It was computed from the
  comparability flag, so an unmeasurable reading published as a definite
  `false`. `true` and `false` are now measured verdicts and `null` means the
  reading could not be measured, top level and per bucket alike. The saturation
  guard that produces the null saving is unchanged. (#3863)

## [0.6.23]

### Changed

- audit: the description discloses the explicit `fix` override instead of claiming an unconditional read-only contract; the Gotchas section states the listing-signature guard as the current rule without the narrative of the run that motivated it; a new honesty bullet says the snapshot's free-space and window figures belong to the spawned headless session and are no reason to shorten the audit.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.6.22]

### Added

- **`hooks/hooks.json` carries a top-level `description`.** The hooks reference
  documents the field as optional, and every hook set in this marketplace omitted
  it; it is the surface an operator reads when deciding what a plugin does to
  their session. One line naming what this plugin's hook set does. (#3719)

## [0.6.21]

### Changed

- **`measure.test.sh` runs its hermetic engine invocations through one `attr`
  helper.** Five near-identical calls each repeated the `cd "$WORK"` that keeps
  the engine in cli-parse mode, the `FAKE_MODE` export, the `--binary` and
  `--out` flags and the stdout redirect, differing only in fake mode, output
  file and the attribute flags under test. The extraction changes flag order
  only, and the engine's parser is order-insensitive; all 61 assertions are
  untouched. The formatter hook also re-indented one `case` block's labels.

## [0.6.20]

### Changed

- **`measure.mjs` sheds a `return null` the code itself declared unreachable,**
  and hoists a per-call `flagOnly` list to a module-level `FLAG_ONLY`. The
  unreachability was proven by execution rather than by reading: a tripwire
  placed immediately after the preceding `degrade()` call never fired, and the
  counterfactual that neuters `process.exit` shows the deleted line's only
  observable effect lives on a path `degrade()` never takes. The hoist was
  checked for evaluation-timing equivalence across 13 argv shapes. A ReDoS
  comment moves to present tense.
- **`levers.test.sh` extracts a `report_clean` helper** for three inline
  reporting blocks, with failure text byte-identical to what it replaced.
  Mutation-tested: inverting its comparison and breaking three levers both turn
  the suite red, one failure per problem. `measure.test.sh` gets one shfmt
  conformance fix.

## [0.6.19]

### Changed

- **The settings checkpoint records why it carries no `if` gate.** An `if` gate was evaluated for
  the PreToolUse row and rejected after a live probe: on Windows, Claude Code's `if` file rules do
  not match an absolute path outside the working directory under any anchoring form tested,
  including the home-relative, root-anchored, drive-letter and root-anchored recursive-glob
  spellings. The probe logged every candidate rule as skipped on a write to the user-global settings
  file and on a write to the managed-settings file, while the unconditioned row fired and returned
  `ask` for both; only a settings file inside the working directory matched. A gate would therefore
  drop the user-global and managed-settings checks silently, which is the opposite of what the
  checkpoint exists to do, so the row stays unconditioned until upstream matching reaches those
  paths. Documentation only; the registration and `settings-write-ask.mjs` are unchanged.

## [0.6.18]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.6.17]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.6.16]

### Changed

- `setup` is check-only: the no-op `apply` action is dropped per PLUGIN-PHILOSOPHY's Check-only carve-out, and its reconfiguration guidance is now printed by `check` (#3583, customization-consistency Phase 1b).

## [0.6.15]

### Fixed

- **`lib/state-key.sh` now exits 2 when neither `sha256sum` nor `shasum` is on PATH, and prints no key.** The helper's `exit 2` ran inside a command substitution, so a host without either digest tool continued and printed a malformed key at exit 0. Synced from the canonical `claude-config` copy via `scripts/sync-state-key.sh`.

## [0.6.14]

### Changed

- **`setup`: normalized the probe-don't-recite directive and repaired residual grammar defects.**
  The directive had fractured under the same per-plugin de-slop campaign;
  `docs/PLUGIN-PHILOSOPHY.md` now owns the rule under a `runtime-grounded` clause, and the eighteen
  sites that campaign fractured carry one wording. Twenty setup skills assert the rule; the other
  two, `context-usage` and `rate-limits`, state it about their own scripts in their own words
  and are left for a separate pass, so the fleet is not yet down to a single form. Whole-repo
  extract-ssot sweep.

## [0.6.13]

### Changed

- **The generated options block sits under `## Configuration`.** It was under `## Boundaries`. The
  generated table itself is unchanged; a `## Configuration` heading was added above it. Docs-hygiene
  sweep, L8-write-for-humans.

## [0.6.12]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.6.11]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** Corrected the
  `hooks/settings-write-ask.mjs` header comment's tool list to the code's actual
  Write/Edit/MultiEdit/NotebookEdit match set; in `skills/audit/scripts/measure.mjs`,
  deduplicated the twice-computed script-directory constant into one `SCRIPT_DIR` and moved a
  misplaced section divider to where the main section actually starts. Byte-identical output
  verified old-vs-new on the modes consuming the changed constants; suites green (12 + 61 + 3).

## [0.6.10]

### Changed

- **Instruction-surface de-slop (#2891, context-budget cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.6.9]

### Changed

- **Catalogue:** `include-git-instructions` now names `CLAUDE_CODE_DISABLE_GIT_INSTRUCTIONS` as
  the headless measurement route (env overrides the settings key in the binary; the env name
  is not on the public env-vars page, so it stays a measurement route and the settings key
  remains the recommended emitted config). `simple-system-prompt`'s `conditions` now resolve the
  model-dependence from the binary's lean-prompt selector: opus-5-family models already default
  lean, so a measured zero there is explained (already-default), not merely reported
  ([#3200](https://github.com/melodic-software/claude-code-plugins/issues/3200)).

## [0.6.8]

### Added

- **Engine / report:** a full sweep no longer silently omits interactive-only tools. The
  attribution record carries `knownUncovered` from a maintained product-level list (Artifact,
  AskUserQuestion, SendUserFile, EnterPlanMode, ExitPlanMode) plus a class note for
  interactive-only MCP servers. A name that was a candidate this run is dropped from that
  list. The report contract documents known-uncovered alongside unmeasured-but-candidate
  ([#3199](https://github.com/melodic-software/claude-code-plugins/issues/3199)).

## [0.6.7]

### Changed

- **Catalogue:** settings-key citations that had drifted onto the settings overview page
  (`docs/en/settings`) now point at the per-key anchors on
  [`settings-reference`](https://code.claude.com/docs/en/settings-reference)
  (`disableWorkflows`, `disableArtifact`/`enableArtifact`, `includeGitInstructions`,
  `skillOverrides`, `disableBundledSkills`, `skillListingBudgetFraction` /
  `skillListingMaxDescChars`, `disabledMcpjsonServers`). `disableArtifact`'s emitted config is
  the user-scope form (`enableArtifact: false`); a project-scope write is the wrong lock
  ([#3198](https://github.com/melodic-software/claude-code-plugins/issues/3198)).
  `verifiedAgainst` is now CLI 2.1.241 (2026-08-23).

### Added

- **Engine:** `verify-catalogue` greps the stamped binary for each catalogue row's settings
  keys and env names and reports present/absent with hit counts. Run automatically on a
  version-jump recheck; the binary is the authority on existence at the measured version, the
  docs fetch on semantics
  ([#3198](https://github.com/melodic-software/claude-code-plugins/issues/3198)). CamelCase
  extraction is a linear scan (no nested-quantifier ReDoS), reads every prose field (not just
  `title`), and prefers a sibling `.exe` over a Windows `.cmd`/`.bat` shim.

## [0.6.6]

### Fixed

- **Engine:** the additivity verifier no longer coerces a null bucket delta to `0`. A combined
  deny can empty `System tools` or `System tools (deferred)` out of the snapshot; the snapshot
  comparison correctly records that bucket's delta as `null`, but the verifier summed it with
  `?? 0` and published a fabricated `combinedSaved: 0` as `comparable: true`. The additivity
  record (and each per-tool row, which had the same coercion) now reports the saving as `null`
  with `comparable: false` and a reason naming the vanished bucket
  ([#3197](https://github.com/melodic-software/claude-code-plugins/issues/3197)). A bucket
  absent from *both* runs remains a non-event: outside that binary's category vocabulary, not
  a missing measurement. In sdk mode, where numbers are exact and the category vocabulary is
  known, an omitted bucket is now recorded as an explicit `0` at snapshot time, so a combined
  deny that empties a bucket yields a real measured delta instead of an incomparable record.
  Every synthesized zero is named in the snapshot's `caveats[]` so a standalone
  `snapshot`/`compare`/`ledger` consumer can tell a reported 0 from a filled-in omission; the
  vanish/`comparable: false` path remains cli-parse only.

## [0.6.5]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.6.4]

### Fixed

- **Docs:** the generated options block's headless route no longer implies `--config` applies
  only at install time, and now carries the CLI version its claim was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). The block also
  now separates the write from its effect: the value is stored immediately, but hooks are handed
  their `CLAUDE_PLUGIN_OPTION_*` at session start, so a check run in the same session still
  reports the old value and that is not a failed write. Two upstream links that pointed at empty
  backward-compatibility anchors on the settings page were repointed at the headings that hold
  the content.

### Added

- **`/context-budget:setup`**: the plugin declared `userConfig` but shipped no setup skill.
  Adds the fleet's uniform check/apply contract: `check` verifies what the native configuration
  prompt cannot, `apply` routes a reconfiguration and then reads the effective value back before
  reporting it ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)).

## [0.6.3]

### Fixed

- **Security:** the settings-write ask checkpoint matches paths case-insensitively. macOS and
  Windows filesystems resolve `.claude/Settings.json` to the same file as the lowercase name, so
  the previous case-sensitive match let a differently-cased write bypass the checkpoint silently
  on exactly the platforms it supports (PR security-review finding). Case-variant regression
  cases added to the hook contract test.

## [0.6.2]

### Fixed

- `--out` creates missing parent directories, so a fresh audit's first snapshot no longer
  discards an expensive measurement with ENOENT on the not-yet-created data dir (PR review
  finding).
- The `systemToolsComparable` predicate now includes every mismatch it records as a reason:
  binary path (same version, different install) and a moved Skills bucket under a matching
  listing both mark the comparison incomparable instead of warning while publishing the delta
  (PR review finding). Tests added for all three cases.

## [0.6.1]

### Fixed

- README carries the generated options reference for `settings_write_ask_enabled` (owed since
  the option shipped in 0.4.0; `scripts/sync-plugin-options-docs.py` gate).

- Ledger run IDs are collision-safe: a same-second rerun of the same lever (or a re-appended
  row) now lands in a numbered-suffix run file instead of silently overwriting the earlier one.
  The one-file-per-run contract held only by luck before (PR review finding). Test added.
- Windows command shims spawn correctly: binary resolution now prefers `claude.exe` over
  `claude.cmd`, and a `.cmd`/`.bat` shim is executed through the shell (Node cannot spawn
  command shims directly), so shim-only Windows installs measure instead of degrading
  (PR review finding). Untested on real Windows hardware and recorded as a manual-verification
  gap, matching the repo's convention.

## [0.6.0]

### Changed

- Empirical hardening from the first end-to-end shakedown and two fresh-context probes
  (v2.1.232, headless):
  - cli-parse `totalTokens` now excludes every `... (deferred)` category, not only the built-in
    one. HTTP MCP tools measured deferred in their own `MCP tools (deferred)` category
    (anthropics/claude-code#40314's upfront loading did not reproduce), and the headline must
    exclude both pools in both modes; engine.md's headline rule updated to match.
  - The ask-checkpoint's undocumented-`bypassPermissions` caveat upgraded to a measurement: at
    v2.1.232 headless the `ask` fires and blocks even under `bypassPermissions` (surfacing as a
    tool error carrying the reason); interactive behavior stays explicitly unmeasured. Hook
    header and SKILL.md fix-path wording updated.
  - New deny-bare-tool caveat: denying the tool-search tool is a measured anti-lever (it forces
    the entire deferred pool upfront); measure any infrastructure tool before recommending its
    deny. The tool-search-deferral row now records the dedicated MCP deferred bucket.

## [0.5.1]

### Changed

- Tightened the catalogue test's token-figure scan: any k-suffixed figure in a lever row now
  fails outright, and plain integers adjacent to the word token are caught in either order.
  That closes the gap the fresh-context acceptance verifier flagged (a plain-integer figure could
  previously slip past the mechanical check). Verified against a seeded violation.

## [0.5.0]

### Added

- Three fix-path eval cases: mutation only on the explicit `fix` argument (a mid-report aside is
  not an override), user-global settings stay print-only inside the fix path with the auto-mode
  classifier caveat stated as the reason, and one-lever-at-a-time apply → re-measure → ledger
  with batch requests refused on attribution grounds. Eval file passes the evals-quality gate
  with zero warnings.

### Verified

- Acceptance sweeps recorded: the shipped plugin greps clean of every research-run figure
  (cite-never-transcribe), the catalogue contract test and hook contract test pass, and the
  skill-layout gate reports zero errors.

## [0.4.0]

### Added

- The guided fix path, behind the explicit `fix` argument only (the verb contract's mutation
  override): per-lever walkthrough over measurement-resolved `recommendable-on-fit` catalogue
  rows, scope-split write posture (project settings editable after per-diff approval;
  user-global `~/.claude/settings.json` print-only, never written; managed policy never
  targeted; env levers printed), and a mandatory one-lever-at-a-time
  apply → re-measure → compare → ledger loop.
- PreToolUse checkpoint hook (`hooks/settings-write-ask.mjs`, exec-form `node` invocation):
  returns `permissionDecision: "ask"` for any Write/Edit targeting a Claude Code settings
  surface, so auto mode prompts instead of silently approving. It is documented as a checkpoint,
  not a guarantee (PermissionRequest hooks, `disableAllHooks`, and the undocumented
  `bypassPermissions` interaction are named). Fail-open on internal error; kill switch shipped
  as `settings_write_ask_enabled` userConfig (default true) read via the hook-process mirror;
  hermetic contract test covers ask/silent/kill-switch/garbage/backslash paths.

## [0.3.0]

### Added

- The report contract (`skills/audit/reference/report.md`): stamped header, smart-zone headline
  (reclaimed reasoning space, never cost) with optional context-usage zone framing when that
  plugin is installed, measured category totals, ranked per-tool attribution with incomparable
  rows carrying reasons instead of numbers and unmeasured tools listed rather than omitted,
  lever findings grouped by honesty category with citations and emitted config, route-outs,
  degradations. Reports persist one-file-per-run under the keyed data directory.
- SKILL.md report step wiring the contract into the audit workflow as the default deliverable.

## [0.2.0]

### Added

- The lever catalogue (`skills/audit/reference/levers.json`): every known operator-controllable
  switch over the fixed startup payload as data rows: honesty category (six-term vocabulary with
  a dual-ledger request/context-window distinction), category basis, condition resolution by
  measurement, posture (recommendable / disclose-only / never-recommend / report-only),
  detection, measurement route, exact emitted config, official citations, verified date, and
  recheck trigger per row. Net-negative and unverified levers are structurally barred from the
  recommendable posture.
- Catalogue contract test (`levers.test.sh`): categories confined to the vocabulary, citations
  required, postures consistent, and no shipped token figures. That makes the cite-never-transcribe
  rule mechanical.
- SKILL.md lever-presentation step wiring the catalogue's honesty rules into the audit workflow.

## [0.1.0]

### Added

- Initial release: the measurement engine and the `audit` skill's measurement workflow.
- `skills/audit/scripts/measure.mjs`: SDK-primary meter over the Agent SDK's structured context
  usage (exact integers, live tool enumeration), degrading to a version-aware parser of headless
  `/context` output (display-rounded, refuses loudly on format drift) and then to a structured
  error with a remediation; per-tool attribution of the built-in tool pools by bare-name-deny A/B
  differencing with an optional additivity verification; enforced comparability rules
  (skill-listing signature, one mode, one binary version); offline `compare` producing ledger
  rows and a per-project ledger (one file per run plus an appended history line) under a
  caller-derived state-keyed data directory; every record stamped with the measured binary path
  and version, mode, precision, and session kind.
- `/context-budget:audit`, the read-only measurement workflow: stamped baseline snapshot,
  attribution over the live tool list, before/after ledger loop; prints exact config
  (`permissions.deny` bare names) and applies nothing.
- `reference/engine.md`: record schemas, degradation ladder, mechanism citations, comparability
  rules.
- Hermetic engine test suite (`measure.test.sh`) over the parser, compare, and ledger surfaces.
- `lib/state-key.sh` adopted from the marketplace's shared per-project state-key cluster.
