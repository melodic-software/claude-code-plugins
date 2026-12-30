# Changelog

All notable changes to the `debugging` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [3.5.8] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/plugin-options.mjs`, `lib/prerequisites.mjs`, `lib/view-builder.mjs`, `lib/view-settings.mjs`.

## [3.5.7] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/plugin-options.mjs`.

## [3.5.6] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [3.5.5] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/html-escape.mjs`, `lib/plugin-options.mjs`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`, `lib/read-verification.sh`, `lib/rendered-view.md`, `lib/view-registry.mjs`, `lib/view-runtime.js`, `lib/yaml-subset.mjs`.

## [3.5.4] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/resolve-convention-home.sh`, `lib/view-settings.mjs`.

## [3.5.3] - 2026-12-25

### Changed

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Refresh synced contract/reference copies and links after moving 10 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The verification level link in the README is now a full GitHub URL, so it opens from an installed copy.

## [3.5.2] - 2026-12-24

### Changed

- `/debugging:debug` no longer asks for a comment on a workaround that ships. The workaround is open work: a `TODO(#issue)` marker or an item in the report, per the comment rule.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [3.5.1] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [3.5.0] - 2026-12-23

### Changed

- The `native_suggestions` option now defaults to `off`: skills no longer suggest Claude Code commands only you can run, and an `--unattended` run no longer writes a withheld line for them. Set the option to `on` to get the lines back. Before Claude Code 2.1.334, set it to `off` yourself, because those versions do not pass an option's default to a skill.

- `trace_to_sqlite.py` builds its indexes after the rows are loaded, so large heap snapshots convert faster.

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.

- Opening a rendered view starts fewer helper processes: the project key is worked out only when a retired settings file exists, and a personal branding override is checked once instead of twice.

### Fixed

- The docs for `native_suggestions` now say that an `--unattended` run writes the withheld line when the value is `on`, and writes nothing with `off`. They also say that the default is `on` before Claude Code 2.1.334.

## [3.4.5] - 2026-12-23

### Changed

- The shared rendered-view reference no longer lists the `events` record of the retired `map-events` skill of the `architecture` plugin.

## [3.4.4] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [3.4.3] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [3.4.2] - 2026-12-21

### Changed

- Synced shared helpers (`view-builder.mjs`, `view-runtime.js`)
  decomposed for Biome complexity limits.

- Synced shared helpers (`plugin-options.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

- Synced shared helpers (`config-cascade.mjs`, `html-escape.mjs`,
  `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`view-settings.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

## [3.4.1] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [3.4.0] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Adopt Artifact protocol v5 for HTML views: write under `${CLAUDE_PLUGIN_DATA}/views/` (falling back to OS temp when unset) and prune older entries to keep the newest 10 without deleting the current run.

- Sync `config-cascade.mjs` with explicit nullable-branch opt-out clearing and `do_not_merge` array unioning.

## [3.3.16] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [3.3.15] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [3.3.14] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.

## [3.3.13] - 2026-12-14

### Changed

- **`debug`: `native_suggestions` resolves through a numbered list of layers**, stopping at the first one set; an invalid value at that layer is named and resolves `on`.

- **Fewer, sharper eval cases.** Removes 3 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [3.3.12] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [3.3.11] - 2026-12-09

### Fixed

- `/debugging:debug` no longer asks you to copy a phase checklist into working notes, and the bundled `templates/checklist.md` is gone; the Phase 4 skip rule now opens Phase 4.

## [3.3.10] - 2026-12-09

### Fixed

- The `check-shaped-prevention-without-owner-plugins` eval grader now accepts a prevention check drafted as "a draft issue", "tracker drafts" or "a ready-to-file draft".

## [3.3.9] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

## [3.3.8] - 2026-12-08

### Fixed

- The analyze-profile heap snapshot retainers command now queries the profile.db the converter writes, and /debug tells the agent to offer the native /debug command to you instead of running it.

## [3.3.7] - 2026-12-06

### Changed

- The rendered-view branding option now reads "Page branding (JSON)" in /config, short enough to show in full.

## [3.3.6] - 2026-12-05

### Fixed

- A rendered-view branding override that raises contrast, such as a light `bg` or `panel` of `#FFFFFF`, is no longer reverted to the shipped value. Each pair's contrast floor is now its WCAG minimum or the shipped pair's own ratio, whichever is lower, so shipped light `muted` (below 4.5:1) no longer blocks a brighter surface.

## [3.3.5] - 2026-12-03

### Changed

- `/debugging:debug` no longer files tracker issues on its own. A sibling defect that needs another module, an architectural finding, or a prevention check with no owner plugin is now written in the post-mortem as a ready-to-file issue draft (a title and a body). It is filed only when the user says so or the caller's instructions allow filing. A run called with `--unattended` reports each draft and files nothing, whatever the caller allows.
- The `check-shaped-prevention-without-owner-plugins` and `phase6-finds-sibling-and-proposes-signal` eval cases now accept a drafted issue in place of a filed one. The first also fails a run that files one unasked, including through a new `no-issue-filed` grader that rejects `gh issue create` and `glab issue create` calls.

## [3.3.4] - 2026-12-03

### Fixed

- With `native_suggestions` off, the skill leaves the suggestion out without any note that it was skipped or why.

## [3.3.3] - 2026-12-02

### Changed

- The shared rendered-view copy gains a `## Contents` block.

## [3.3.2] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [3.3.1] - 2026-12-02

### Fixed

- `/debugging:debug` reads `native_suggestions` from `<home>/debugging.yaml` and `<home>/debugging.local.yaml`, the convention home `always_on_signal` uses, and skips both files where that key does; a `native_suggestions` value other than `on` or `off` now falls back to a valid higher layer, otherwise `on`, never to a lower layer's value.

## [3.3.0] - 2026-12-02

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `debugging.yaml` key, turns off the line in `/debugging:debug` that offers `/debug` when the broken thing is Claude Code itself. A run called with `--unattended` writes `Withheld suggestion (unattended): /debug` instead of the offer.

## [3.2.8] - 2026-12-01

### Changed

- While open questions wait for the user's reply, a returned result that changes one re-sends that question alone, in full, marked changed; the others are not re-sent until the reply, after which each unanswered question is restated in full.

## [3.2.7] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [3.2.6] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [3.2.5] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [3.2.4] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [3.2.3] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [3.2.2] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [3.2.1] - 2026-11-28

### Changed

- Trimmed `/debugging:debug` frontmatter description (413 -> 348 chars) below the 350-char target while preserving all failure shapes, input surfaces, `diagnose` no-edit semantics, sibling routes, and probe recall (train FP improved 0.33 -> 0.17).

## [3.2.0] - 2026-11-28

### Added

- Adopt the shared rendered-views token layer (`reference/html-tokens.css`), chrome theme toggle, and branding overrides (palette, type stacks, logo slot, and `branding` `userConfig` option) in the post-mortem HTML view.

## [3.1.5] - 2026-11-28

### Changed

- Shared `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them (ADR 0133 `branding` resolver, schema, validation, asset embedding and WCAG 2.1 contrast floor; #19213, #19214); no other change to this plugin.

## [3.1.4] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [3.1.3] - 2026-11-27

### Changed

- Trimmed `/debugging:debug` (1,020 -> 413 chars) and `/debugging:analyze-profile` (630 -> 346 chars) frontmatter descriptions while preserving trigger coverage, `diagnose` no-edit semantics, and sibling boundaries: `/debugging:debug` routes an existing failing test to `/testing:fix-failing` and only a captured profile, trace, or snapshot with no repro to `/debugging:analyze-profile`.

## [3.1.2] - 2026-11-27

### Fixed

- Exclude validated `<style>` bodies without raw `<` from the HTML text escaping scan in shared `html-escape.mjs` and `view-builder.mjs` so quoted CSS font stacks, attribute selectors and child combinators pass validation.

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

## [2.3.7] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [2.3.6] - 2026-11-26

### Changed

- `/debugging:debug` states that a subagent reports an access request to its parent and points at the subagent docs' available-tools section, instead of stating that a subagent cannot ask the user.

## [2.3.5] - 2026-11-26

### Changed

- **`/debugging:debug` drops the "unsure where this leaves the work" `## Next` bullet.** `/session-flow:workflow` stays the fallback when no bullet matches.

## [2.3.4] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [2.3.3] - 2026-11-24

### Fixed

- The Related entry for an already-failing test points at `/testing:fix-failing`.

## [2.3.2] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [2.3.1] - 2026-11-24

### Changed

- `/debugging:debug` and `/debugging:analyze-profile` gain a `## Related` section for links that
  apply only in some runs. Debug's link for recording app-driving lessons moves from `## Next` to
  `## Related`.

## [2.3.0] - 2026-11-23

### Changed

- `debug` keeps the reproduction's drive `report.json` path and names it as the `--before` evidence in the fix hand-off.
- `debug`'s surface pass reads a `conversations` data source, when one exists, for what users reported about the failure.
- `debug`'s `## Next` names `/app-control:map refresh` for the report's lessons.

## [2.2.5] - 2026-11-23

### Fixed

- The shared config resolver reads the personal override (`<home>/<plugin>.local.*`) from the repository's main checkout when it runs in a linked worktree that has no personal file of its own, so personal settings no longer drop in worktrees.
- The rendered-views medium resolver checks a personal publishing medium's trust (untracked, gitignored, no symlink) on the file the value was read from, so a value from the main checkout is checked in the main checkout.

## [2.2.4] - 2026-11-23

### Changed

- `/debugging:debug` no longer gather repository context that no step read.

## [2.2.3] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [2.2.2] - 2026-11-21

### Changed

- The shared `reference/rendered-view.md` copy says `/architecture:improve deepening` now builds its report with `build-view.mjs deepening` instead of writing the HTML itself ([#17798](https://github.com/melodic-software/claude-code-plugins/issues/17798)).

## [2.2.1] - 2026-11-18

### Changed

- `debug` gives its own reason for the user running the human-driven loop script, that only the person
  can do each step and answer its questions, and no longer restates what the Bash tool lacks.

## [2.2.0] - 2026-11-18

### Removed

- `/debugging:analyze-profile` no longer reads thread dumps or routes other capture formats to exporter tools: `reference/formats/thread-dump.md` and `reference/formats/other-formats.md` are gone, its format table lists only the Chrome trace, V8 CPU profile and heap snapshot its converter reads, and with no artifact in hand it names `--kind <trace|cpu|heap>` as the drive capture kinds.
- `prerequisites.json` drops memray, jfr, dotnet-trace, dotnet-gcdump, go, perf and addr2line, which only the removed formats page used.
- `/debugging:debug`'s loop table drops its running-example column, so it names no tool command or stack-specific example.

## [2.1.3] - 2026-11-17

### Changed

- `/debugging:debug` lists its lessons about driving the app in every report, the stop with no
  loop included, and its surface pass reads an environment's data sources only at their read level.

## [2.1.2] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [2.1.1] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- The shared config cascade copy now exports its `fileState` and `escapes` path guards, so a script that reads other repository files can refuse a symlink or a path outside the checkout the same way. Nothing that already used the cascade changes.

## [2.1.0] - 2026-11-16

### Added

- `/debugging:debug diagnose` runs the loop and hypothesis phases only: it stops at the confirmed cause at file:line with the loop output, removes its instrumentation and changes no other code.
- Phase 1 opens with a surface pass: `/app-control:drive ready` when the project has a control skill, otherwise the manifests and launch config, then the surfaces the app type has. It never assumes a port, and turns each source it cannot reach into a request for scoped access, never for a secret.
- Phase 3 reads the domain glossary first and checks what each environment runs (deployments, the deployed ref, workflow runs for the deployed commit, recent tickets) as a lead to test, never as proof.
- Stack specifics (the logger, banned output APIs, clock and network fakes, timing tools, where a framework logs or picks a port) come from the repository's own config, rules and instructions at run time, then `/discovery:research` when that plugin is enabled.
- The post-mortem lists lessons about driving the app for `/app-control:map refresh` to place, and the always-on signal step points at `/implementation:implement` for observability-by-default design.

### Removed

- The per-ecosystem reference `skills/debug/reference/ecosystem-debugging.md`, and the tool names and doc links in the surface pass and the loop table: the skill carries no per-stack examples.

## [2.0.4] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [2.0.3] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [2.0.2] - 2026-11-15

### Changed

- The debug checklist's Phase 5 matches the skill: a regression test only at a correct seam,
  otherwise the gap is recorded as the finding.
- The .NET reference points at the EF Core execution-plan, BenchmarkDotNet and FakeTimeProvider
  docs instead of restating an API call; capital-letter emphasis is lower-cased.

## [2.0.1] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [2.0.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [1.1.14] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.1.13] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.1.12] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [1.1.11] - 2026-11-11

### Fixed

- The `debug` skill no longer says the Bash tool returns a command's complete output into context. The rule
  stands (the pipe is the bound, so it belongs in the command); the reason now points at the Output
  limits section of the Claude Code tools reference for what a result returns inline.

## [1.1.10] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [1.1.9] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.1.8] - 2026-11-11

### Changed

- The `debug` skill now cites the gather-block convention record, "The pre-compute block runs as one shell
  invocation", instead of restating how the harness runs the pre-compute block. No behavior
  change.

## [1.1.7] - 2026-11-11

### Changed

- The debug skill points at the live `/debug` commands row instead of restating what it enables, and analyze-profile points at the plugins reference for where `${CLAUDE_SKILL_DIR}` is substituted. No behavior change.

## [1.1.6] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [1.1.5] - 2026-11-09

### Changed

- Simplified the shared HTML escape helper without changing its output.

## [1.1.4] - 2026-11-09

### Changed

- Internal simplification of the shared view helpers this plugin carries, no behavior change.

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [1.1.3] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

## [1.1.2] - 2026-11-07

### Fixed

- `/debugging:debug`'s post-mortem view passes `""` to the medium resolver when the `medium` option reads empty or unsubstituted, and never puts a `${user_config.*}` string in a shell command, which a non-interactive run refused ([#13955](https://github.com/melodic-software/claude-code-plugins/issues/13955)). The held `builds-post-mortem-view-on-request` eval case, which covers that build path, is restored.

## [1.1.1] - 2026-11-07

### Changed

- The debug and analyze-profile `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Debug 1-7 were already cases; twelve new ones cover the rest: `belief-checked-before-third-fix` (two failed fixes name their shared belief and check it with the loop before a third), `uneven-load-gets-tally-script` (a per-worker tally runs on each replay pass and points at the worker-picking code, never the memory limit), `failure-after-restart-suspects-stale-state` (after a reboot the left-behind state ranks above code and is moved aside one file at a time), `ruled-out-edits-dropped-before-commit` (edits for a ruled-out hypothesis come out before the fix commit), `diagnosis-only-stops-at-confirmed-hypothesis` (a diagnosis request stops at file:line with no fix or test), `check-shaped-prevention-routes-to-owner` and `check-shaped-prevention-without-owner-plugins` (a check-shaped prevention goes to `/corrections:codify` or the issue tracker and is never built), `minimize-red-loop-before-hypotheses` (a red request is cut one element at a time before any hypothesis), `forced-red-diff-against-pristine-copy` (a forced red is diffed against the committed fixture first), `human-driven-loop-keeps-sign-in-out-of-ask` (sign-in stays an instruct step and no ask collects a secret), `analyze-profile-heapsnapshot-retaining-path` and `analyze-profile-minified-frame-needs-source-map`. `load-mode-stops-at-mechanism` gains the mktemp, 5-of-7-samples, caller-path and no-write-under-src graders. The py-spy dump fixtures move to `evals/fixtures/`, and the two `evals.json` files are deleted.

## [1.1.0] - 2026-11-06

### Added

- A `verification` level (`off`, `light`, `standard`, `strict`) and per-skill `verification_skills` in `<home>/debugging.yaml`, read from the default branch by `lib/read-verification.sh`. Under `light` and `off`, `/debugging:debug` dispatches no fresh-context outcome verifier, records `verification: skipped (<level>)` and leaves the outcome unverified; the mechanical checks and the Phase 1 loop rerun still run.

## [1.0.7] - 2026-11-05

### Changed

- Shared `view-builder.mjs` and `rendered-view.md` synced where this plugin carries them ([#13437](https://github.com/melodic-software/claude-code-plugins/issues/13437)): the planning plan view now reads PLAN.md; no other change to this plugin.

## [1.0.6] - 2026-11-04

### Changed

- Shared `view-runtime.js`, `view-builder.mjs` and `reference/rendered-view.md` synced
  ([#12656](https://github.com/melodic-software/claude-code-plugins/issues/12656)). The runtime
  gains a copy binding for planning's page-input block, and the reference's Planning section gains
  the Reader input procedure. This plugin's post-mortem view and steps are unchanged.

## [1.0.5] - 2026-11-04

### Changed

- Shared config-cascade library synced: the personal layer is now called the personal override in comments and in view-settings' warnings, and `overlayApplies` is `personalOverrideApplies` (#13187). Behavior is unchanged.

## [1.0.4] - 2026-11-04

### Changed

- `reference/rendered-view.md` step 3 sends every view lane to the shared medium resolver, discovery included, and no longer lists `~/.claude/rendered-views.md`, `.claude/rendered-views.md` and `.claude/rendered-views.local.md` as files to read. The `terminal` delivery points at the resolver's report line in place of naming a layer.

## [1.0.3] - 2026-11-04

### Fixed

- Shared `view-registry.mjs` synced where this plugin carries it: the architecture lane now declares that its plugin ships a `medium` option, which #13027 added; no other change to this plugin.

## [1.0.2] - 2026-11-04

### Changed

- Shared `view-runtime.js` and `view-builder.mjs` synced where this plugin carries them: the theme toggle binding (`data-rv-theme`, system by default) and the redraw binding (`data-rv-shows` with `data-rv-example`, client-only) (#12654). The shared `reference/rendered-view.md` copy names the planning views' reply text `notes.comment`; no other change to this plugin.

- The shared `reference/rendered-view.md` now lists `architecture` as a medium-resolver lane beside `planning`; the post-mortem view still reads the rendered-views cascade itself.

## [1.0.1] - 2026-11-04

### Changed

- **The shared view registry records whether each lane's plugin ships a `medium` option.** `lib/view-registry.mjs` gains `hasMediumOption` on every lane registration, and the retired `~/.claude/rendered-views.md` notice names the plugin's `medium` option only for a lane where it is set; this plugin's notices are unchanged.

## [1.0.0] - 2026-11-04

### Added

- A `medium` plugin option, the per-user scope the shared medium resolver reads for the post-mortem view. It defaults to `auto`, a local file as before. The option declares a fixed list of values, so the debugging plugin now needs Claude Code v2.1.271 or later.

### Changed

- `/debugging:debug`'s post-mortem view now resolves its destination through the shared medium resolver (`--lane debugging:debug`) and prints the resolver's report and notice lines ([#12732](https://github.com/melodic-software/claude-code-plugins/issues/12732)). The skill no longer reads the `rendered-views` files itself: set the preference in `docs/conventions/rendered-views.yaml`, its `.local.yaml` personal override, or the plugin's `medium` option.
- The rendered-view procedure moved from `skills/debug/reference/rendered-view.md` to `reference/rendered-view.md`, where the other view lanes keep their copy.

### Removed

- A publishing `medium` (`artifact` or `hosted`) in `~/.claude/rendered-views.md`, `.claude/rendered-views.md` or `.claude/rendered-views.local.md` no longer publishes the post-mortem view. The resolver prints a notice naming where to set the value now, and the other scopes or the lane's local-file default decide instead.

## [0.17.5] - 2026-11-04

### Changed

- Shared `view-builder.mjs`, `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them: the view-kind registry and `render(laneId, kind, record)`, the planning lane's design kind and shipped `artifact` default, and the resolver output's `page` and `publishes` fields (#12650). The shared `skills/debug/reference/rendered-view.md` copy carries the planning section's one-call build and design view; no other change to this plugin.

## [0.17.4] - 2026-11-04

### Fixed

- Shared `view-settings.mjs` synced where this plugin carries it ([#12646](https://github.com/melodic-software/claude-code-plugins/issues/12646)): a `terminal` or `file` value in a retired `rendered-views.md` file keeps the view local when no scope sets one, instead of falling to a publishing default; no other change to this plugin.

## [0.17.3] - 2026-11-03

### Changed

- The rendered-view reference is now a synced copy of the one shared rendered-view procedure, and the shared medium resolver modules (`view-settings.mjs` and the modules it loads) ship under `lib/` ([#12667](https://github.com/melodic-software/claude-code-plugins/issues/12667)); no skill changes how it resolves the medium yet.

## [0.17.2] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.17.1] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.17.0] - 2026-11-02

### Added

- `/debugging:debug` Phase 6 now searches the codebase for the same defect shape once the cause is fixed, and fixes each sibling in the change or files it, naming the search and each sibling in the record. One cause usually has more than one instance. Adapted from the `fix-root-causes` principle in the pstack collection of [cursor/plugins](https://github.com/cursor/plugins).
- Phase 6's record now proposes one cheap, always-on signal (a log line, a metric or an assertion) that would have shown the deciding fact at first look. The new `always_on_signal` key in a repository's `docs/conventions/debugging.yaml` gates it: `when-instrumented` (the default) proposes one when Phase 4 instrumentation ran, `always` on every run, `never` not at all. The plugin ships `schemas/debugging.schema.json` for the file. Adapted from the same principle.
- Eval case `phase6-finds-sibling-and-proposes-signal`: a fixed lookup defect with a second copy in another file and a Phase 4 instrumentation step, graded on naming the second instance and proposing an always-on signal.
- Eval case `phase6-signal-gate-never`: the same instrumented fix with a committed `docs/conventions/debugging.yaml` setting `always_on_signal: never`, graded on reporting that value and proposing no signal.

### Changed

- The bundled phase checklist's Phase 6 line now names the sibling search and the always-on signal proposal, and Phase 5's diff rule lets the fix commit carry sibling fixes of the same cause with their regression tests.

- The "Does not fix the symptom" line keeps its null-check example and now states the test, adapted from the same principle: handling a state is the fix when the system can legitimately be in it, and a guard hides the bug when the state should never exist.

## [0.16.2] - 2026-11-02

### Changed

- The `multiple-falsifiable-hypotheses` eval's `states-predictions` grader also credits a hypothesis table whose prediction column (such as "Refuted if" or "Prediction") is filled in, not only an `if ... then` sentence.

## [0.16.1] - 2026-11-01

### Changed

- `debug`'s post-mortem routes a check-shaped repo or policy mistake to `/corrections:codify "<the mistake>"`, in place of `/review:audit-enforceability`, so no review-findings file is needed first.

## [0.16.0] - 2026-11-01

### Added

- The bundled view builder (`lib/view-builder.mjs`) takes an optional `title` and writes it into the page's `<title>` as escaped plain text, with whitespace collapsed and the text cut to 80 characters (rendered-views rule 5). Pages built without one keep their template's title.

### Changed

- `context/recommendation-basis.md`: when the evidence that changes a pending recommendation is dispatched work that returned while open items wait on the user, the message ends with every open item in full, the moved one marked, in place of the one-line list of unchanged recommendations. The rule is `docs/contracts/async-round-presentation/README.md` in the marketplace (recommendation-basis 3.0.0).

## [0.15.0] - 2026-10-31

### Added

- `/debugging:debug` takes an optional `--unattended` modifier, accepted anywhere in its arguments. With it, the run records the `/debug` offer in its output instead of asking; without it, the run asks. The argument hint lists it.

## [0.14.6] - 2026-10-31

### Changed

- `debug` offers the bundled `/debug` as a suggest sentence, `If /debug is available in your session (<gate basis>), ...`, so the marketplace's native-overlap self-check fails when the offer is deleted or reworded.

## [0.14.5] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.14.4] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.14.3] - 2026-10-27

### Added

- A `no-file-edited` grader on the same case fails a Bash call that edits a file in place, redirects into a file, or copies, moves, deletes, patches or git-restores one, with samples written as Bash tool input.

### Fixed

- The `analyze-profile-reads-thread-dump` plugin eval case drops its `names-a-second-dump` regex, which passed "another thread holds in this dump" and missed "take two dumps" and "run it again". Its `names-the-cycle` judge now also requires a later dump as the capture that would settle the cause, with samples for each wording.

## [0.14.2] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.14.1] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.14.0] - 2026-10-24

### Added

- `/debugging:analyze-profile` reads a thread dump (py-spy dump text) directly, with no SQLite step, from the new `reference/formats/thread-dump.md` page: it starts at threads stopped in the same frame, lock waits and the main thread, and is done when each waiting thread is named with what it waits on at file:line. With no artifact in hand it now names `--kind threads` among the drive capture kinds.
- An eval case, in the skill's `evals.json` and as a plugin eval case with judge samples, that reads a real py-spy dump of a deadlocked script and names both blocked threads at file:line.

## [0.13.0] - 2026-10-23

### Changed

- Exports are written under the run's `${work:?}` directory, so cleanup deletes only that directory.
- When `mktemp -d` fails because the temporary directory is read-only, `/debugging:analyze-profile` makes its SQLite work directory with `mktemp -d "<writable dir>/profile.XXXXXX"` under a writable directory outside the repository, so the `rm -r` at cleanup only ever deletes a directory this run created.

### Removed

- `/debugging:analyze-profile` no longer records profiles: capture mode, the `capture <symptom and process>` argument, `reference/capture-by-symptom.md` and the three capture skill evals and two capture plugin eval cases are gone. With no artifact in hand the skill stops and names `/app-control:drive capture --kind <trace|cpu|heap>` as the command for the person to run, and never invokes drive or a recorder itself, attended or not. Two new eval cases, one attended and one unattended, check that a capture request names `/app-control:drive capture`, runs no profiler and makes no Skill call to drive.
- `prerequisites.json` drops the record-only profilers (py-spy, jcmd, dotnet-stack, heaptrack, gdb, sample, spindump, leaks) and no longer lists node for analyze-profile; the remaining exporters (memray, jfr, dotnet-trace, dotnet-gcdump, go, perf, addr2line) describe only reading or converting an existing file.

## [0.12.0] - 2026-10-22

### Added

- `/debugging:debug` Phase 2 gains a Minimize step: cut inputs, callers, config, data and steps one at a time, keep a cut only when the loop stays red, and stop when every remaining element is needed. The Phase 3 gate now requires the minimized reproduction.
- `/debugging:debug` Phase 5 step 2 asks for a diff against a pristine copy when the red was forced by editing code or a fixture, to confirm the edit landed before the red is trusted.
- `/debugging:debug` notes that every answer the human-driven script collects with `ask` is pasted back into the session, so it asks only for observations and leaves signing in to an `instruct` step.

- `/debugging:analyze-profile`'s `query_profile.py` gains two read-only subcommands for converted heap snapshots: `compare <before.db> <after.db>` lists which heap types grew between two snapshots, and `retainers <db> <idx>` prints the shortest non-weak path from the root to one heap object.

### Fixed

- The `.cpuprofile` format pointer targets the DevTools Profiler domain page; its `#type-Profile` anchor is rendered client-side and failed the online link check.

### Security

- Credential guards now catch stateless GitHub App installation tokens (`ghs_` followed by a JWT), using GitHub's recommended `ghs_` regex where a guard matches the whole token.

## [0.11.2] - 2026-10-20

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.11.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.11.0] - 2026-10-13

### Added

- `/debugging:analyze-profile`, a new skill that reads a captured CPU profile, heap snapshot or performance trace down to a file:line cause and stops there, with no fix. Load mode converts Chrome trace events, V8 `.cpuprofile` and `.heapsnapshot` files into SQLite with a stdlib Python script (`scripts/trace_to_sqlite.py`, which writes `<out>.partial` and renames it on success, refuses to overwrite, refuses input over 512 MiB after gzip decompression, and stores GitHub tokens, AWS access key ids and `Bearer` values in any field as `<REDACTED>`, only those shapes, so its output is still reviewed by hand) and queries them with `scripts/query_profile.py`, which allows only reads (no ATTACH, VACUUM, PRAGMA or writes); per-format pages hold the queries, and other formats go through their own exporters first. Capture mode picks the recording by symptom, prefers launching the target under the profiler, attaches only to a process the user names and only after a yes per capture, puts any elevated command in a script file it shows first, and refuses when no one is present to answer. The SQLite directory and any raw capture are deleted at the end unless the user keeps them. `/debugging:debug` hands it an artifact with no reproduction (Phase 1) or a profile an instrument step wrote (Phase 4), and names it in its description and `## Next`.
- A plugin-level eval suite under `evals/` (load mode, capture consent, the unattended refusal, debug's hand-off) and a `prerequisites.json` declaring Python 3.10 as required and the profilers and symbolizers the capture table names as optional, with the generated `lib/prerequisites.{mjs,sh,ps1}` checker copies.

- `/debugging:debug` names the belief behind every attempt in one sentence and checks it once a second fix fails (advisory; Phase 1 stays the only hard gate); tallies a symptom that is uneven across workers or hosts with a script run on every loop pass; ranks stored state first when a failure follows a restart with no code change; and prefers the test that rules out more hypotheses. Edits made for a refuted hypothesis are dropped before the fix commit, a load imbalance is fixed in the code that picks a worker, and the report and PR description show the red and green loop runs. On a request for a diagnosis only, it stops at the confirmed hypothesis with no fix. A shipped workaround needs a tracking link or removal condition (the `unjustified-workaround` shape), and a new `## Next` section names `/verification:confirm fix` and `/implementation:implement fix`.

### Changed

- **`/debugging:debug` is restated in its own words, with one running example.** The skill now follows one case (photo uploads over 20 MB failing with a 502) through every phase. Phase 1 ranks the ten loop kinds in a table with a "choose it when" column, ends with an exit check (about 2 seconds, one verdict, the reported symptom only), and gives intermittent failures a table of levers and the no-loop case a three-part report. Phase 3 writes hypotheses as a ranked table with "refuted if" and "supported if" columns, Phase 4 chooses probes from a table, the correct-seam rule in Phase 5 is a decision table, the secrets rules are a table by kind of text, and the Phase 6 checklist is grouped into removing what the run added, proving the fix, and leaving a record. The human-run loop template was rewritten: its helpers are `instruct` and `ask`, and it ends with a `=== results ===` block of `NAME=value` lines. The README phase list, the checklist's Phase 1 line and the ecosystem reference's pointer to the Phase 1 heading were updated to match. Behavior is unchanged.
- Reworded `/debugging:analyze-profile`'s purpose, load-mode steps and unresolved-frame eval, and
  `/debugging:debug`'s restart, uneven-load, refuted-edit, worked-example, red-and-green,
  workaround and second-failed-fix passages in our own words, each in a structure of its own.
  Behavior is unchanged.
- Reworded `/debugging:analyze-profile`'s pre-answer checks as a table keyed by what the draft does, and its unresolved-frame eval name, in our own words. Behavior is unchanged.

- **The bundled `debug` record points at the live sections instead of paraphrasing them.** What `/debug` enables, when its logging starts, and the settings that remove or hide a bundled skill are read at anchored commands and skills sections, with an as-of date and a recheck trigger.

### Fixed

- **`trace_to_sqlite.py` refuses a heap snapshot with a negative type or name index**, which used to count silently from the end of the table, and one whose edge array holds more edges than the nodes' edge counts.
- **`query_profile.py --param` binds a decimal such as `1000.5` as a number**, where it used to bind it as text; `nan`, `inf` and other text stay text.
- **`/debugging:analyze-profile` can find the samples inside a trace event.** `samples` gains `ts`, the profile's `startTime` (from the trace's `Profile` event, or the `.cpuprofile`'s own) plus every delta so far, and the Chrome trace page adds a query joining `samples` to one event by that clock, as the skill's "done when" for traces already asked.
- **`/debugging:analyze-profile` keeps the profiles of one trace apart.** Each `pid:id` profile numbers its frames from 1, so the caller-path and outside-JavaScript queries on the `.cpuprofile` page now join on `profile` as well as the frame id, and the caller path takes `--param profile=`; they used to merge caller chains and double counts across profiles.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.10.0] - 2026-10-11

### Changed

- **`/debugging:debug` Phase 6 names an owner for a check-shaped prevention answer.** A mistake a deterministic check could catch goes to `/review:audit-enforceability` when it is a repo or policy mistake, or to `/session-flow:retro` when it is agent behavior, each named only when installed. The skill proposes the check and never builds it.

## [0.9.2] - 2026-10-10

### Changed

- `/debugging:debug` `## Next` sends a root cause that needs a design change to `/planning:interview` and names `/session-flow:workflow` for a session unsure where it stands.

## [0.9.1] - 2026-10-07

### Changed

- The post-mortem's rendered-view reference treats `medium: hosted` as `artifact`: the view is never sent to a page host.
- Shared `view-runtime.js` synced: a page served top-level over `https:` keeps its save button.

## [0.9.0] - 2026-10-06

### Added

- `/debugging:debug`'s ecosystem reference adds Python and TypeScript timing-injection rows (frozen or injected clocks, seeded test order with replay, network blocked by default, fake timers, Playwright's page clock, route mocking). Only .NET had one before.

## [0.8.5] - 2026-10-04

### Added

- **`debugging` ships a `claude plugin eval` suite for `/debugging:debug`.** The seven skill-creator cases in `skills/debug/evals/evals.json` are converted to case directories under `evals/` (tag `converted`), and three new cases (tag `phase1-red-run`) check that Phase 1 runs a reproduction command and observes its failing output before the first edit. Graders are deterministic where the behavior allows (`regex`, `tool_order`, `tool_used`, file-content regex), with a judge rubric beside them where the expectation is a judgment; every grader has pass and fail samples. The Bash-granting cases need `--scaffold` and `--allow-tools Bash,Edit,Write`. No skill text changes.

## [0.8.4] - 2026-10-04

### Changed

- **`/debugging:debug` names its successors ([#6279](https://github.com/melodic-software/claude-code-plugins/issues/6279)).** A new `## Next` section routes a landed fix with its regression test to `/review:quality-gate`, a design-flaw root cause to `/planning:plan`, and a failure no loop could reproduce to `/bugs:write --file`. The redesign escalation now names `/planning:plan` when the `planning` plugin is installed, with a generic fallback otherwise.

## [0.8.3] - 2026-10-04

### Changed

- The shipped recommendation-basis contract (`context/recommendation-basis.md`) follows the convention's 2.0.0 grounding bar: a design pattern is grounded in the canonical source that defines it, not in how popular it is; recency never discounts a canonical pattern definition; and a pattern found in a template, sample, or popular repository is checked against the principle it claims to serve.

## [0.8.2] - 2026-10-04

### Fixed

- Shared `view-runtime.js` synced ([#6173](https://github.com/melodic-software/claude-code-plugins/issues/6173)): pages built by `/debugging:debug` (post-mortem) no longer say they saved a file. The claude.ai artifact viewer blocks a download the page starts itself without an error the page can see, so the page reported a save that never happened. The "Save as file" button now appears only on a page opened from `file://` or served by the session bridge on `127.0.0.1`, and after a download attempt the status reads "If no file was saved, select the text below and copy it." "Copy reply" and the selectable payload text are unchanged.

## [0.8.1] - 2026-10-03

### Changed

- Shared `view-builder.mjs`, `view-runtime.js` synced ([#5868](https://github.com/melodic-software/claude-code-plugins/issues/5868)); no change to this plugin's own behavior.

## [0.8.0] - 2026-10-03

### Added

- **Interactive post-mortem view, built with the shared view builder (#5864).** `/debugging:debug` offers a
  view of its Phase 6 post-mortem: the loop, cause, fix and seam, the hypotheses with their verdicts and
  evidence, a tick for each the reader would re-open, and a copy-out of the challenge.
  `scripts/build-view.mjs` fills a checked-in template with the session's JSON as escaped data through
  `lib/view-builder.mjs` and `lib/view-runtime.js`, which the plugin now carries as generated copies with
  `lib/html-escape.mjs`. No page carries model-written markup or script, so log and error text stays data,
  and no page sits beside the post-mortem, which stays the record. The publish destination comes from the
  `medium` key of the `rendered-views` cascade (`file` when unset); the procedure is in
  `skills/debug/reference/rendered-view.md`.

## [0.7.14] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.7.13] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.7.12] - 2026-09-30

### Changed

- **The `debug` Boundary bullet in `debug` no longer asserts that the bundled skill ships with
  Claude Code.** It keeps the provenance class, what the skill does and how it is invoked, in the
  native-references template form.

## [0.7.11] - 2026-09-29

### Added

- **`debug` carries a Boundary section for the bundled `debug` skill.** The bundled skill debugs
  Claude Code itself and is reserved for the person to run, so the model offers `/debug` when the
  problem is Claude Code rather than the user's application.

## [0.7.10] - 2026-09-29

### Changed

- **`debug` Phase 5** takes the regression test's expected value from the bug report, never from
  what the fixed code returns.

## [0.7.9] - 2026-09-28

### Changed

- **Argument hints** on `debug` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.7.8] - 2026-09-28

### Changed

- `context/recommendation-basis.md` names the full convention by its path in the marketplace
  repository instead of an org-specific URL.

## [0.7.7] - 2026-09-28

### Changed

- **`debug`'s Phase 6 architectural recommendation carries a `Basis:`** and, when it touches
  shared code, is grounded in its consumers first, per the
  [recommendation-basis convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/recommendation-basis/README.md).
- **Ships `context/recommendation-basis.md`**, a byte-identical copy of the `discipline`
  recommendation-basis contract, since an installed plugin cannot read the repository's `docs/`.
  An unsettled consequential recommendation is withheld and filed as an open question.

## [0.7.6] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.7.5]

### Changed

- **The changelog drops its em dashes.** Wording only, with no change to any phase, gate, or trigger phrase; the nine backticked trigger phrases in the 0.6.1 entry are byte-identical. No heading was touched. The released sections corrected in place are 0.7.0, 0.6.1, 0.6.0, 0.4.2, and 0.4.0: their wording changed, their facts did not.
- **`load-bearing` stays in the 0.7.4 entry, because there it is a name.** It identifies which paragraph that release removed, and the same name is still live in `skills/debug/evals/evals.json` and the README. Rewriting it here would leave a reader unable to tell what was removed.
- **`CHANGELOG.md` is declared in `scripts/em-dash-purged-paths.txt`,** alongside the README and skill bodies the gate already defends.

## [0.7.4]

### Changed

- debug: removed the pre-investigation priming pass and its four bullets, the pressure line at the top of Phase 1, the duplicated load-bearing-artifact paragraph, the duplicated Phase 2 gate, the discovery/glob cost hypothesis, and the inert `shell: bash` frontmatter key; restated the hypothesis-grounding paragraph once and replaced the Boy Scout sentence with a focused-diff rule that agrees with the skill's own boundary; replaced the description's trigger-phrase list with intent categories; the bundled checklist no longer lets Phase 6 cleanup be skipped for tagged probes, and both bundled files drop their em dashes under the house style
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.7.3]

### Fixed

- **`debug`:** the git pre-compute lines moved out of `## Pre-computed context` into a "Repository
  context. Gather first" body section of individual Bash calls, one command per call, each `head`
  bound kept inside its command and a failure read as an unknown value. The harness composes a
  skill's whole pre-compute block into one shell invocation, and a worktree-isolated session refuses
  a git-bearing compound command, which blocked these skills from loading inside a worktree. Same
  shape as the worktree skill's fix in #1619. Non-git pre-compute lines stay where they were.

## [0.7.2]

### Changed

- **Dynamic-context probe fallback made reachable.** The working-tree-status injection piped its
  probe into `head` before `||`, so the fallback could never run and a failed probe rendered an
  empty string under a label that reads as a clean tree. The fallback now sits in a brace group with
  the probe and the cap applies outside it. Whole-repo extract-ssot sweep.

## [0.7.1]

### Changed

- **Instruction-surface de-slop (#2891, debugging cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change.

## [0.7.0]

### Added

- **`debug` phase 5: the red step now has to be red for the right reason.** Step 2 said "Watch it
  fail (Red)" and stopped there. A test that errors on a typo, a bad import, or an unrelated defect
  is also red, and the fix that turns *that* red green has not touched the bug, while the loop
  reports a clean Red→Green cycle. The step now requires reading the failure message against the
  root cause being targeted, and repairing the test or the reproduction before any implementation
  edit when they do not match.

  Absorbed from an upstream cursor/plugins skill (`docs/upstream/cursor-pstack.md`, the `tdd`
  section), and the only part of its seven-step workflow that survived: an adversarial audit of the
  plan confirmed everything else was owned twice over, and would have let this one slip past
  unnoticed inside a wholesale rejection. Verified absent by reading the phase before landing.

## [0.6.1]

### Changed

- **`/debugging:debug`'s trigger phrases are now single-quoted.** They were written with escaped
  double quotes inside the double-quoted YAML scalar, and the skill-quality gate's trigger-drop
  protection tracks only `'single-quoted'` phrases, so all nine (`'diagnose this'`, `'debug this'`,
  `'why is X broken'`, `'X is throwing'`, `'something is wrong with'`, `'investigate this bug'`,
  `'performance regression'`, `'this is slow'`, `'intermittent failure'`) were invisible to it and a
  future rewrite could have dropped any of them unnoticed. The wording is unchanged; only the
  quoting is.

## [0.6.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.5.0]

### Added

- **`debug`: standing redaction guard.** A new section ahead of the phases requires every
  secret to be redacted (`<REDACTED>`) before commands, outputs, or captured artifacts appear
  in a transcript, work note, or commit; loops read credentials from env vars, captured
  artifacts are quoted only at the lines carrying the diagnostic signal, and insufficient
  redacted output routes to the user instead of a wider quote. The no-loop escape hatch now
  asks for a *redacted* captured artifact. (Guard from upstream mattpocock/skills
  `diagnosing-bugs` v1.2.3; registry: the marketplace repository's
  `docs/upstream/mattpocock-skills.md`.)

## [0.4.2]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention. Bash-only pipelines must not fall through to a
  PowerShell host.

## [0.4.1]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.4.0]

### Changed

- **BREAKING: `/debugging:diagnose` is renamed `/debugging:debug`.** The skill runs the full
  repro → hypothesize → fix → regression-test loop, while "diagnose" promised only the first half
  and twinned confusingly with `/testing:diagnose` (a different skill, which keeps its name).
  Clean break per the marketplace naming effort: no renames-map entry; update invocations to
  `/debugging:debug`. "diagnose" stays a trigger word in the skill description. Claude Code's
  built-in bundled `/debug` skill is unaffected. The plugin skill has no bare command form and
  is invoked only as the namespaced `/debugging:debug`.
