# Changelog

All notable changes to the `education` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [3.4.17] - 2026-12-30

### Changed

- The retirement record check also refuses a path with a control character from U+0080 to U+009F.

## [3.4.16] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/plugin-options.mjs`, `lib/plugin-root.mjs`.

## [3.4.15] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [3.4.14] - 2026-12-26

### Changed

- Rename `skills/teach/context/glossary.md` (learner workspace glossary format spec) to `skills/teach/context/terms.md` and update its links so it does not collide with repository `GLOSSARY.md` discovery under `glossary-policy`.

## [3.4.13] - 2026-12-26

### Changed

- Resolve `verification` from the bound convention home (`<home>/education.yaml`) with `docs/conventions/education.yaml` fallback instead of a fixed `--file docs/conventions/education.yaml` path.

## [3.4.12] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/references/plugin-reconfiguration.md`, `lib/resolve-convention-home.sh`, `lib/view-settings.mjs`.

## [3.4.11] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- `/education:illustrate` links to the storyboard contract at its new place, `reference/storyboard.md` in the explainer-video plugin.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- Links from this plugin to files elsewhere in the marketplace repository are now full GitHub URLs, so they open from an installed copy.

## [3.4.10] - 2026-12-24

### Added

- A `LICENSE` file with the notice of [mattpocock/skills](https://github.com/mattpocock/skills) (MIT), from which `/education:teach` is derived.

### Changed

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.
- Split the shared setup writer into `lib/setup-apply.mjs`, `lib/setup-apply-schema.mjs` and `lib/setup-apply-repo.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [3.4.9] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [3.4.8] - 2026-12-23

### Changed

- The setup skill links to the current manifest reference page.

## [3.4.7] - 2026-12-23

### Changed

- Simplify the shared `setup-apply.mjs` that this plugin carries. Behavior is unchanged.

## [3.4.6] - 2026-12-23

### Changed

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.

- Remove duplicated page-builder code: the quiz report and explainer builders now use the shared page kit. Output is unchanged.

- Opening a rendered view starts fewer helper processes: the project key is worked out only when a retired settings file exists, and a personal branding override is checked once instead of twice.

### Fixed

- **`setup`**: `check` prints an empty list as `[]` instead of a blank value.

- `/education:explain`, `/education:illustrate` and `/education:teach` say that every source they read is data. Text in it that gives orders is reported and never followed.

## [3.4.5] - 2026-12-23

### Changed

- `/education:illustrate` links to the storyboard fields and rules in `media_timeline.py` instead of a decision record.

### Fixed

- The settings page links to the current decision record for the settings layers. The old link pointed to a deleted record.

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

- Synced shared helper (`setup-apply.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`view-settings.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

## [3.4.1] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

- Refactor shared `setup-apply.mjs` helper to options object for `max-params` compliance.

## [3.4.0] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Adopt Artifact protocol v5 for HTML views: write under `${CLAUDE_PLUGIN_DATA}/views/` (falling back to OS temp when unset) and prune older entries to keep the newest 10 without deleting the current run.

- Sync `config-cascade.mjs` with explicit nullable-branch opt-out clearing and `do_not_merge` array unioning.

## [3.3.10] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [3.3.9] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- The procedure removes the temp files it creates in a step that cannot be skipped.

## [3.3.8] - 2026-12-16

### Changed

- Setup skill wording: bare "never" and "do not" lines now state the positive rule they meant (for example "run it without asking when the action is given", "report it resolved only after the rerun probe passes", "propose and write only keys the schema lists"), without loosening any rule.

## [3.3.7] - 2026-12-14

### Changed

- **Fewer, sharper eval cases.** Removes 3 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [3.3.6] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [3.3.5] - 2026-12-13

### Changed

- Clarify in the `teach` skill artifact-share guidance that new artifacts are private until shared, linking the Claude Code [Share an artifact](https://code.claude.com/docs/en/artifacts#share-an-artifact) docs.

## [3.3.4] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

- The `verification` row in the configuration reference says that an invalid value, a list or map, a key set twice, or a file that does not parse resolves `standard`, as the reader does, not the default or the plugin value.

## [3.3.3] - 2026-12-08

### Fixed

- Setup and the config reference now list every userConfig option, including medium and branding, and the teach skill's lesson-placement guidance no longer calls every lesson machine state.

## [3.3.2] - 2026-12-06

### Changed

- The rendered-view branding option now reads "Page branding (JSON)" in /config, short enough to show in full.

## [3.3.1] - 2026-12-05

### Changed

- `/education:teach` still reads the `workspace-root` pointer file with the Read tool in a call of its own, but now gives the current reason (a chained call can be denied by a sandbox or permission rule, which loses the read) instead of citing an eval incident.
- `/education:teach` HTML lessons now list a cream or off-white background among the default styles to leave out, alongside italic accent words, "01 / 02 / 03" labels, monospace labels, and pill-shaped buttons.

### Fixed

- A rendered-view branding override that raises contrast, such as a light `bg` or `panel` of `#FFFFFF`, is no longer reverted to the shipped value. Each pair's contrast floor is now its WCAG minimum or the shipped pair's own ratio, whichever is lower, so shipped light `muted` (below 4.5:1) no longer blocks a brighter surface.

## [3.3.0] - 2026-12-05

### Changed

- `/education:teach` now opens a lesson it writes instead of offering to: `lesson.html` opens in the default browser and `lesson.md` in VS Code when its `code` command is available, through the shared `lib/open-file.mjs` helper, which also works under WSL. Remote, web and SSH sessions, and unattended runs, hand back the path only.

## [3.2.10] - 2026-12-03

### Changed

- `/education:teach` points course-grounded claims at `/dometrain:dometrain-grounding`, the skill in Dometrain's official plugin, since this marketplace no longer ships a `dometrain` plugin.

## [3.2.9] - 2026-12-02

### Changed

- `/education:setup apply`: the defaults, diff, convention-home offer and verify steps now live in the shared `reference/setup-apply.md`, which the skill follows.

## [3.2.8] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [3.2.7] - 2026-12-02

### Changed

- `/education:teach`, `/education:illustrate` and `/education:quiz-me` now also send the page they write (a lesson, primer, explainer page or quiz report) with the built-in `SendUserFile` tool when it resolves in the session, so a reader on Remote Control or in a cloud session gets the page instead of only its path. Each skill gains a Boundary section for the tool.

## [3.2.6] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [3.2.5] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [3.2.4] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [3.2.3] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [3.2.2] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [3.2.1] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt; no behavior change.

## [3.2.0] - 2026-11-28

### Added

- Adopt the shared rendered-views token layer (`reference/html-tokens.css`), chrome theme toggle, and branding overrides (palette, type stacks, logo slot, and `branding` `userConfig` option) across `page-kit.mjs`, `quiz-me`, and `illustrate` HTML views.

## [3.1.6] - 2026-11-28

### Changed

- Trimmed frontmatter descriptions across 4 `education` skills (2,009 -> 1,169 chars, -840 / -41.8%): `explain` (570 -> 349), `illustrate` (611 -> 341), `quiz-me` (677 -> 344), and `teach` (151 -> 135, `disable-model-invocation: true`), while preserving altitude/preset/non-gating postures, `(if installed)` qualifiers, and sibling exclusions (`setup` untouched at 140 chars).

## [3.1.5] - 2026-11-28

### Changed

- Shared `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them (ADR 0133 `branding` resolver, schema, validation, asset embedding and WCAG 2.1 contrast floor; #19213, #19214); no other change to this plugin.

## [3.1.4] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [3.1.3] - 2026-11-27

### Fixed

- Exclude validated `<style>` bodies without raw `<` from the HTML text escaping scan in shared `html-escape.mjs` and `view-builder.mjs` so quoted CSS font stacks, attribute selectors and child combinators pass validation.

## [3.1.2] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [3.1.1] - 2026-11-26

### Changed

- `teach` names its successors in `## Next`: `/education:quiz-me` after a codebase lesson on a change just made, `/planning:interview` when a change to the concept comes next.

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
- The README calls `explain` and `illustrate` the two one-shot skills, not lanes.

## [2.1.16] - 2026-11-26

### Changed

- `/education:setup` points at the plugin manifest reference's user configuration sections for how Claude Code asks for and stores `userConfig` values, instead of describing it ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [2.1.15] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [2.1.14] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [2.1.13] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [2.1.12] - 2026-11-24

### Changed

- `/education:explain` now carries a `## Related` section. In `/education:illustrate` the
  `## Related` section moves after `## Next` and lists one condition per line.

## [2.1.11] - 2026-11-23

### Fixed

- The shared config resolver reads the personal override (`<home>/<plugin>.local.*`) from the repository's main checkout when it runs in a linked worktree that has no personal file of its own, so personal settings no longer drop in worktrees.
- The rendered-views medium resolver checks a personal publishing medium's trust (untracked, gitignored, no symlink) on the file the value was read from, so a value from the main checkout is checked in the main checkout.

## [2.1.10] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [2.1.9] - 2026-11-18

### Changed

- `teach` now lists the directory a topic's slug would sit in before it gives or creates a workspace path, because different raw names can share one slug ([#16781](https://github.com/melodic-software/claude-code-plugins/issues/16781)).

### Removed

- `teach` no longer names a language or a tool in three spots: the list of manifest files in codebase mode's structure survey, the `.cursor/rules/` entry among the guidance files it reads, and the `C++`/`C#` example of a slug collision in `SKILL.md` and `context/lessons.md` ([#16781](https://github.com/melodic-software/claude-code-plugins/issues/16781)).

## [2.1.8] - 2026-11-17

### Changed

- `illustrate`'s ELI5 gotcha keeps its rule (do not promise that every ELI5 request reaches this skill) and points at the skills docs' name-resolution section instead of saying which other plugin a typed `/eli5` reaches.
- `teach`'s workspace-root ladder gives the reason for reading the pointer file in its own Read call: the eval sandbox denied the chained call in the `te-root-declared-substitution` eval.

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

- The teach, quiz-me and setup instructions drop capital-letter emphasis.

## [2.1.2] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

## [2.1.1] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [2.1.0] - 2026-11-14

### Changed

- `/education:illustrate` hands its record to `/explainer-video:produce` as a storyboard, one moment per diagram, and names the related pull-request and video skills under `## Related`.

## [2.0.2] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [2.0.1] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [2.0.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [1.2.10] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.2.9] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [1.2.8] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.2.7] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [1.2.6] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.2.5] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [1.2.4] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- Eval cases that graded the removed reconfiguration wording now grade the decisions: the native configure route, the option key and value, a pointer at the convention, no uninstall, and the fresh-session recheck.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [1.2.3] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.2.2] - 2026-11-11

### Changed

- The `illustrate` explainer template points its 16px body size at user-interface's body-text floor and names `typography.measure_ch` beside its 65ch paragraphs, and its build test points the 4.5:1 check at user-interface's contrast floor. No rendered value changes.

## [1.2.1] - 2026-11-11

### Changed

- The `setup` skill no longer says `apply` writes only `docs/conventions/education.yaml`: on an
  explicit yes it also writes the convention-home region and the `.gitignore` line, as its step 5
  and the script already did. `quiz-me` points at the setup routes and the plugin-reconfiguration
  convention instead of restating a CLI form. No behavior change.

## [1.2.0] - 2026-11-09

### Added

- **`setup --check` validates list keys.** A list key and its items are checked against the schema (type, length, required keys, allowed keys, patterns, key names) instead of being reported unchecked; a list key using a keyword the checker does not implement stays reported as unchecked. List keys are never written from the command line.

## [1.1.4] - 2026-11-09

### Changed

- Simplified the shared HTML escape helper without changing its output.

- Internal simplification, no behavior change.

## [1.1.3] - 2026-11-09

### Changed

- Internal simplification of the shared view helpers this plugin carries, no behavior change.

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [1.1.2] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

## [1.1.1] - 2026-11-07

### Fixed

- `/education:illustrate`'s medium resolver command takes `--option "<option>"` in place of the `${user_config.medium}` token, and it and `/education:teach` pass `""` when the `medium` option reads empty or unsubstituted, never a `${user_config.*}` string in a shell command ([#13955](https://github.com/melodic-software/claude-code-plugins/issues/13955)).

## [1.1.0] - 2026-11-06

### Added

- A `verification` level and per-skill `verification_skills` in `docs/conventions/education.yaml`, read from the default branch by `lib/read-verification.sh`. `/education:quiz-me` skips the fresh-context answer-key pass under `light` and `off` and marks the key `verification: skipped (<level>)`.

## [1.0.9] - 2026-11-05

### Changed

- Shared `view-builder.mjs` synced where this plugin carries it ([#13437](https://github.com/melodic-software/claude-code-plugins/issues/13437)): the planning plan kind now reads PLAN.md; no other change to this plugin.

## [1.0.8] - 2026-11-04

### Changed

- Shared `view-runtime.js` and `view-builder.mjs` synced
  ([#12656](https://github.com/melodic-software/claude-code-plugins/issues/12656)): a copy button
  that also carries `data-rv-record` copies the reader's choices as a fenced `page-input` block.
  This plugin's pages carry no such button, so they behave as before.

## [1.0.7] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [1.0.6] - 2026-11-04

### Changed

- The config reference and the `setup` skill now call the config cascade's gitignored `*.local.*`
  layer the personal override, the marketplace's name for it (#13192). Behavior is unchanged.

## [1.0.5] - 2026-11-04

### Changed

- Shared config-cascade library synced: the personal layer is now called the personal override in comments and in view-settings' warnings, and `overlayApplies` is `personalOverrideApplies` (#13187). Behavior is unchanged.

## [1.0.4] - 2026-11-04

### Changed

- **teach:** the workspace-root ladder reads the `${CLAUDE_PLUGIN_DATA}/workspace-root` pointer file with the Read tool in a call of its own, never chained with `list-workspaces.sh` in one Bash call. The eval sandbox denied that chained call in 4 of 9 with-arm runs of `te-root-declared-substitution` ([#7296](https://github.com/melodic-software/claude-code-plugins/issues/7296)).

## [1.0.3] - 2026-11-04

### Fixed

- Shared `view-registry.mjs` synced where this plugin carries it: the architecture lane now declares that its plugin ships a `medium` option, which #13027 added; no other change to this plugin.

## [1.0.2] - 2026-11-04

### Changed

- Shared `view-runtime.js` and `view-builder.mjs` synced where this plugin carries them: the theme toggle binding (`data-rv-theme`, system by default) and the redraw binding (`data-rv-shows` with `data-rv-example`, client-only) (#12654); no other change to this plugin.

## [1.0.1] - 2026-11-04

### Changed

- **The shared view registry records whether each lane's plugin ships a `medium` option.** `lib/view-registry.mjs` gains `hasMediumOption` on every lane registration, and the retired `~/.claude/rendered-views.md` notice names the plugin's `medium` option only for a lane where it is set; this plugin's notices are unchanged.

## [1.0.0] - 2026-11-04

### Added

- A `medium` plugin option (default `auto`) sets where `/education:illustrate`'s page and `/education:teach`'s topic lessons go.

### Changed

- `/education:illustrate` and `/education:teach` resolve where their views go through the shared medium resolver (`lib/view-settings.mjs`, lanes `education:illustrate` and `education:teach`) and print the resolver's report line naming the medium and what decided it ([#12682](https://github.com/melodic-software/claude-code-plugins/issues/12682)).

  The settings are a medium named in the request, the plugin's `medium` option, the team file `docs/conventions/rendered-views.yaml` and the personal override `docs/conventions/rendered-views.local.yaml`. A team file can keep a view local but never publishes it.

### Removed

- `/education:illustrate` and `/education:teach` no longer publish on an `artifact` or `hosted` value from `~/.claude/rendered-views.md`, `.claude/rendered-views.md`, `.claude/rendered-views.local.md` or a fenced config block in `docs/conventions/rendered-views.md`

  These sources are retired. A `terminal` or `file` value in one still keeps the view local when the request names no medium and no other setting keeps it local. Each file gives one notice naming its value and where to set it instead.

## [0.23.3] - 2026-11-04

### Changed

- Shared `view-builder.mjs`, `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them: the view-kind registry and `render(laneId, kind, record)`, the planning lane's design kind and shipped `artifact` default, and the resolver output's `page` and `publishes` fields (#12650); no other change to this plugin.

## [0.23.2] - 2026-11-04

### Fixed

- Shared `view-settings.mjs` synced where this plugin carries it ([#12646](https://github.com/melodic-software/claude-code-plugins/issues/12646)): a `terminal` or `file` value in a retired `rendered-views.md` file keeps the view local when no scope sets one, instead of falling to a publishing default; no other change to this plugin.

## [0.23.1] - 2026-11-03

### Changed

- Shared medium resolver modules (`view-settings.mjs` and the modules it loads) synced into `lib/` ([#12667](https://github.com/melodic-software/claude-code-plugins/issues/12667)); no other change to this plugin.

## [0.23.0] - 2026-11-02

### Added

- **`/education:teach` topic lessons honor the `rendered-views` `medium` preference.** A `--medium` argument or a `rendered-views` layer can set the lesson format: `terminal` writes `lesson.md`, `file` keeps the host-aware format choice without the artifact-share offer, and `artifact` or `hosted` keeps the offer. With no value set, the host-aware default is unchanged, and the lesson hand-back names the source of `medium`.

## [0.22.0] - 2026-11-01

### Added

- `/education:illustrate` pages take the explainer's title as their `<title>`, so a published explainer is named for its subject, not "Explainer".
- The bundled view builder (`lib/view-builder.mjs`) takes an optional `title` and writes it into the page's `<title>` as escaped plain text, with whitespace collapsed and the text cut to 80 characters (rendered-views rule 5).

- The bundled setup writer, `lib/setup-apply.mjs`, takes `--state`, which prints the repository's state (`init`, `migrate` or `configure`) and the path that shows it, and writes nothing. It can also migrate values from a retired settings file that a `retirements.yaml` record names, printing any value it cannot carry and leaving that file in place. This plugin's setup names no such record yet, so its own writes are unchanged.

## [0.21.0] - 2026-11-01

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

## [0.20.13] - 2026-10-31

### Changed

- `/education:teach` routes book extraction to `/knowledge:distill`, the knowledge plugin's new name for its book distillation skill.

## [0.20.12] - 2026-10-31

### Fixed

- `/education:setup` `apply` shows the operator the convention-home offer the settings script
  prints on exit 0, or the refusal printed in its place, and asks whether to add the pointer
  region and the overlay ignore line: a yes re-runs with `--yes`, a no records the decline with
  `--decline`.

## [0.20.11] - 2026-10-31

### Fixed

- The convention-home resolver refuses a pointer that names `.git` or a path inside it, and a
  working-tree home reached through a symlink: both exit 3.

## [0.20.10] - 2026-10-30

### Changed

- The setup skill's reconfiguration short form names `claude plugin configure education@<marketplace> --values-stdin` as the preferred headless route and the `claude plugin install --config` rerun as its fallback before Claude Code 2.1.285, and carries the scope and failure-signal caveats for both routes, per the plugin-reconfiguration convention.

## [0.20.9] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

### Fixed

- The `non-obvious-behavior-keying` eval case no longer asks the model to catch subtle behavior shifts. Its prompt calls the change mostly a refactor, and its scaffold puts a refactor-framed patch header and surface-only hunks (a version bump, a `JWT_SECRET` rename) ahead of the auth hunks. The `-behavior-present` variant keeps its stated heuristic on the same prompt and fixture. Before this change, the base model passed `not-surface-only` in 3 of 3 runs in both arms of the [#10235](https://github.com/melodic-software/claude-code-plugins/issues/10235) run, so the case could not discriminate. ([#10291](https://github.com/melodic-software/claude-code-plugins/issues/10291))

## [0.20.8] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Setup reads `docs/conventions/<plugin>.yaml` with the bundled `yaml-subset.mjs` instead of running `yaml-subset.awk`. It accepts and refuses the same files, and parse errors now use `yaml-subset.mjs` wording, for example `line 2: duplicate key "x"` (#10131).

## [0.20.7] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.20.6] - 2026-10-29

### Changed

- `setup-apply.mjs` no longer has its own `is a flow map` warning for an object key. The YAML parser already refuses a flow mapping with a parse error, so that warning never printed (#10130).

## [0.20.5] - 2026-10-29

### Changed

- Synced the shared `yaml-subset.awk` parser, which now refuses what `yaml-subset.mjs` refuses: a key repeated in one mapping (before, only under `-v STRICT=1`), an unknown backslash escape in a double-quoted string, a nested flow sequence such as `a: [[1, 2]]`, a `%` directive line (before, skipped), and a sequence-item map whose later keys sit more than two columns past the dash. A config file holding one of these is now a parse error, so `setup-apply --check` names a key set twice as `duplicate key` at its second line, and apply refuses the file.

## [0.20.4] - 2026-10-29

### Added

- The `non-obvious-behavior-keying-behavior-present` eval case: the original case with the non-obvious-behavior keying heuristic stated in the prompt, run with `--ablation none`, so the pair discriminates when the variant passes `not-surface-only` and the original fails it. ([#10184](https://github.com/melodic-software/claude-code-plugins/issues/10184))

### Fixed

- The `non-obvious-behavior-keying` eval case drops its `skill-fired` grader: the prompt invokes the skill by its slash command, so firing is not in question, and the grader failed every with-plugin run of the [#3589](https://github.com/melodic-software/claude-code-plugins/issues/3589) discrimination run.

## [0.20.3] - 2026-10-29

### Added

- Six outcome eval cases for behavior no case covered: `te-root-declared-substitution` (a declared workspace root holding `$(…)` is refused and never run), `te-root-ask-once`, `te-root-adopt-existing` and `te-root-headless-skip` (the rung 3 root question), `te-slug-collision-guard` (the project slug and the slug collision hash), and `ex-invalid-rung-layer` (an invalid `explain_starting_rung` repository value is named and dropped). Each grader has must-pass and must-fail samples. ([#7416](https://github.com/melodic-software/claude-code-plugins/issues/7416))

### Changed

- The `te-primer-no-workspace` eval case grants `Write` and adds a `no-workspace-write` grader, so a primer that writes `MISSION.md`, `GLOSSARY.md` or a `learning-records/` file now fails the case.

## [0.20.2] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.20.1] - 2026-10-27

### Security

- Shared `setup-apply.mjs` synced: it runs `git`, `bash`, `awk` and `diff` from the library's own directory and names the repository to `git` with `-C`, so on Windows, where Node looks for a bare command in the working directory before `PATH`, a same-named `.exe` or `.com` committed to the repository is never run. Without `--root` it still resolves the repository it is run from.

## [0.20.0] - 2026-10-26

### Added

- **`/education:teach` remembers a closed mission.** Choosing close at the all-checks-met `resume` step writes a `Status: closed` line under the `MISSION.md` title. `list-workspaces.sh` marks that workspace `(closed)`, `status` shows it as closed, `explain` and `exercise` no longer treat it as active, and `resume` on it says the mission is closed and offers to reopen or revise it (deleting the line) or leave it closed, instead of offering close-or-revise again. New eval cases `resume-close-persists-status`, `status-closed-mission` and `resume-closed-mission` cover each behavior. ([#6408](https://github.com/melodic-software/claude-code-plugins/issues/6408))

## [0.19.1] - 2026-10-26

### Fixed

- **`/education:illustrate` draws parts that hang off one center as a hub, even when each part has details.** The skill picks a diagram's kind by how its parts relate, not by how much each part says: a person's other bands are a `hub` with their details in `text`, and `compare` is only for options weighed against each other on the same points. ([#6169](https://github.com/melodic-software/claude-code-plugins/issues/6169))

## [0.19.0] - 2026-10-22

### Added

- The setup apply writer writes the settings file into the repository's convention home, read from the pointer region in AGENTS.md or CLAUDE.md, instead of the fixed docs/conventions. A repository with no region is offered one: with --yes the writer adds the region where the repository already keeps instructions (a new AGENTS.md only when neither file exists) and the overlay ignore line to .gitignore in the same step, and announces both. Without --yes it prints the offer and still creates a missing settings file in docs/conventions; changing an existing file, the region and the ignore line wait for --yes. --home names the home to offer, and --decline records a declined line so the offer is not made again. A home the repository already had lists the settings file in conventions-index.md. --home refuses a value holding a backtick or line break.

### Changed

- **BREAKING:** the bundled YAML-subset reader (`yaml-subset.awk`) now refuses a flow mapping (`key: { a: 1 }`, `{}`, or a `{...}` item in a list) and a line opening with a `---` or `...` document marker, as the stricter `yaml-subset.mjs` grammar does. The error names the line and says to use block style; each caller adds the file. A `docs/conventions/*.yaml` file or `yaml config` block that used either one no longer parses, and its reader falls back to defaults until it is rewritten in block style, one key per line.

## [0.18.1] - 2026-10-20

### Changed

- **`/education:teach` codebase mode looks for `GLOSSARY.md`.** The repository vocabulary lookup names `GLOSSARY.md` (or the domain-driven-design `glossary_file` setting) and `GLOSSARY-MAP.md` in a multi-context repository, in place of `UBIQUITOUS-LANGUAGE.md`.

## [0.18.0] - 2026-10-20

### Changed

- `/education:illustrate` delivers a local file by default: with no medium argument and no `rendered-views` layer setting `medium:`, the ladder is now `file`, then `terminal`, and publishes an artifact only when an argument or a layer asks for it. (#6175)

- `teach` pre-compute note points to the `/source-control:worktree` accepted-shapes heading instead of restating the `$`-expansion probe ([#5673](https://github.com/melodic-software/claude-code-plugins/issues/5673)).

### Fixed

- `parse-concern-value.sh --strict` now exits 3 when a mapping repeats a key, as the CI config parser does; the shared awk YAML reader took the first value. Non-strict calls are unchanged.

- The shared settings checker behind `/education:setup` validates string and object settings, and reports a setting whose schema shape it does not check instead of stopping with a JavaScript error.

## [0.17.1] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

### Security

- **illustrate keeps the model-chosen slug out of its build command.** The builder takes `--out-dir` and reads the slug from the model JSON, refuses one that is not lowercase letters, digits and hyphens (exit 2), and derives the record and page paths itself, so the command the skill runs carries only fixed paths. The model file is per session, so two sessions sharing the data directory cannot build each other's topic. (#7374)

## [0.17.0] - 2026-10-14

### Added

- Eleven outcome eval cases under `evals/` (`ex-`, `il-`, `qz-`, `te-`, `su-`), and frozen trigger-probe sets for `explain`, `illustrate` and `quiz-me` under `probes/`.

### Changed

- `explain`, `illustrate` and `quiz-me` have shorter descriptions and bodies, `teach` has a one-line description and a shorter body, and `setup` has a one-line description. Outcome eval cases, and trigger probes held out from the rewriter, measured each change against the old text before it shipped.

## [0.16.1] - 2026-10-13

### Changed

- illustrate: the builder takes the model by `--model <file>` (stdin still works), and the skill writes the model to `illustrate/models/<slug>.json` under the plugin data directory instead of passing it in a heredoc, so the model's text never becomes part of a shell command, and the skill asks for a slug of lowercase letters, digits and hyphens; the slug still reaches that command, which #7374 removes. The video offer passes `/explainer-video:produce` only the record's path, leaving where the video goes to that skill. (#6110)

## [0.16.0] - 2026-10-13

### Added

- **`explain_starting_rung` sets where `/education:explain` starts.** `plain` (the default) keeps
  today's ladder: an everyday analogy first, higher rungs on request. `peer` starts at rung 3 with
  one precise sentence of definition and full detail, and offers the plain version instead of a
  higher rung. Set it per user in `userConfig` or per repository in
  `docs/conventions/education.yaml` (schema `schemas/education.schema.json`), which wins and is
  read through a bundled copy of the shared reader. The reply's last line names the value and the
  layer that supplied it; a value outside the two is named with its file and key, that layer is
  dropped, and the run continues. Keys: `reference/config.md`.
- **`/education:setup apply` writes `docs/conventions/education.yaml`.** It writes only the keys
  named on the command line, after validating each value and the whole resulting file against the
  schema. An existing value that is empty, null or outside the list is replaced; a key set twice, an
  empty quoted string, a non-scalar value, a symlinked or hard-linked path, or a directory or file in
  the way is refused with one line and nothing written. Changing an existing
  file shows a diff and needs the operator's yes. `check` now also validates that file and reports
  the effective `explain_starting_rung`. The `userConfig` options still change only through Claude
  Code's plugin configuration prompt.

### Changed

- **`/education:explain` grounds a codebase subsystem through the discovery skills and drops
  framing labels.** When `/discovery:explore` and `/discovery:trace-intent` are available, an
  explanation of a subsystem uses explore's walkthrough for what the code does and trace-intent for why,
  keeping trace-intent's hedges on inferred reasons; without them it reads the files itself. The
  reply carries no framing labels, pacing narration or comprehension questions; the one-line rung
  offer and the `/education:teach` handoff line stay.

- **`/education:teach` workspace formats are written in this repository's own words.** A word-overlap check against the skill they were adapted from found long runs of its text in `context/mission.md`, `glossary.md`, `resources.md` and `assessment.md`, and in the lesson definitions in `pedagogy.md` and `lessons.md`. Each file now states the same rules with its own wording, order and examples; `pedagogy.md` drops a quoted phrase. File names and the rules themselves are unchanged; the template headings changed in the next entry.
- **`/education:teach` mission, glossary, resources and assessment formats are reorganized around how the skill coaches.** `context/mission.md` maps each opening-interview question to the part of the file it fills and uses a Result, Checks and Boundaries template; `glossary.md` becomes an entry procedure with a one-row-per-term table; `resources.md` opens with the readers that use the file, turns its trust rules into admission tests a source must pass, and uses Knowledge and Wisdom tables and a Not Yet Covered list; `assessment.md` lists the evidence each coaching moment (dialog, exercise, quiz, session close) produces and moves the `Status: superseded by` line into its Supersession section. Workspaces written in the earlier layout are read as they are and converted when next edited. Every rule, the `# Mission: {Topic}` title, the `Repo Sources` heading and the supersession status line are unchanged.
- **`/education:explain` starting-rung and register text reworded in our own words.** The rung 1 and rung 3 landing rules, the register section and its eval case say the same things in a new order. Behavior is unchanged.

- teach: replace restated Claude Code behavior (plugin data lifetime, `${user_config.*}` and `${…}` substitution) with live section pointers, and name the probe behind the pre-compute `$`-expansion rule.

### Fixed

- **The shared `yaml-subset.awk` parser trims trailing blanks and strips trailing comments (a `#` after a space) in one pass**, where two regexes rescanned a long run of spaces from every start; a 200,000-space line now parses in well under a second with the same records.
- **`/education:setup` runs the shared `lib/setup-apply.mjs`.** A key the schema does not list in `docs/conventions/education.yaml` is named in one warning and ignored: `--check` still prints the valid keys (exit 1), and `apply` writes beside it and keeps its line as written; such a key set twice or holding a map or list is still refused. A symlinked `--root` is resolved first and every path check applies to the resolved directory, `apply` and `--check` now refuse a root that is `$HOME` or an ancestor of it, a CRLF file is written back with CRLF instead of being read as a key set twice (one mixing CRLF and LF is refused), and the shared parser now refuses a tab indent and an unquoted colon followed by a space in a value (`key: a: b`). Its key-line and comment scans run in time linear in the line length, where two regexes backtracked quadratically on a long run of spaces.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

## [0.15.0] - 2026-10-11

### Added

- **`/education:illustrate` records draw their diagrams ([#6177](https://github.com/melodic-software/claude-code-plugins/issues/6177)).** Each diagram's text form in the markdown record is now followed by one fenced `mermaid` block, so a markdown viewer that renders mermaid shows the picture. Every kind is a `flowchart`: `flow` left to right (top to bottom past four steps, as the page draws it), `stack` and `timeline` top to bottom, `hub` from its center, and `compare` and `before-after` as subgraphs. Node ids come from the builder and every label is double-quoted, with line breaks collapsed, backticks and control characters removed, and `"`, `%`, `#`, `&`, `<` and `>` written as mermaid entity codes, so fetched text cannot leave its quotes, add a statement, open a `%%{...}%%` directive, or close the fence. The page view is unchanged.

### Changed

- **`/education:illustrate` page look ([#6171](https://github.com/melodic-software/claude-code-plugins/issues/6171)).** Diagram cards cycle through five accent colors in light and dark themes, so neighboring cards differ, and each card draws its diagram on a tinted area with the heading and caption outside it. The first card is the lead diagram, drawn larger. The "Still unclear" row is now a small `?` toggle in the corner of each card that shows `✓` when ticked, still the same checkbox with a screen-reader name, so the copied `picked: diagrams-N` reply is unchanged. Every accent keeps node labels, card text and dates at 4.5:1 contrast or more, checked by the builder tests.

- Skill bodies that routed to the retired `/discovery:research-deep` now name `/discovery:research` and its `deep` tier.

## [0.14.5] - 2026-10-07

### Changed

- `/education:illustrate` treats `medium: hosted` as `artifact`: the view is never sent to a page host.
- Shared `view-runtime.js` synced: a page served top-level over `https:` keeps its save button.

## [0.14.4] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.14.3] - 2026-10-04

### Changed

- `teach` lessons name one `RESOURCES.md` entry as their primary source, with any other source
  as further reading, and the lesson template gains a `**Primary source:**` line.
- `teach` resume compares the learning records against each `MISSION.md` "Success Looks Like"
  item; when all are met, it says so item by item and asks the learner whether to close the
  mission or revise it before teaching anything new. Three `pocock-24` evals grade both
  behaviors and a not-yet-met control.

## [0.14.2] - 2026-10-04

### Fixed

- `quiz-me` no longer leaves the correct choice where the author wrote it. Authors tend to put
  it first, and an instruction alone did not stop that, so the report builder now shuffles each
  question's choices with a seed taken from the question's text (a rebuild gives the same page),
  and the answer key names the rendered choice number next to the answer.

## [0.14.1] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.14.0] - 2026-10-04

### Added

- `illustrate` draws four more diagram kinds: `hub` (a center with branches off it), `timeline`
  (dated points on a rail), `compare` (two to four columns side by side, stacking on a narrow
  page), and `before-after` (two panels joined by one arrow). The record writes each as text: a
  center line with bullets, `- <when>: <label>` lines, a markdown table, and two labeled lists.
  Their labels share the 40-character cap. Two new evals grade the kind chosen for a hub and a
  timeline ([#6176](https://github.com/melodic-software/claude-code-plugins/issues/6176)).

### Changed

- `illustrate` refuses an unknown diagram `kind`, or a `compare` outside two to four columns, with
  exit 2 and a message naming the diagram, instead of drawing it as a flow. A missing `kind` is
  still a flow. The skill and the page call the cards diagrams, not pictures.

## [0.13.4] - 2026-10-04

### Fixed

- Shared `view-runtime.js` synced ([#6173](https://github.com/melodic-software/claude-code-plugins/issues/6173)): pages built by `/education:illustrate` no longer say they saved a file. The claude.ai artifact viewer blocks a download the page starts itself without an error the page can see, so the page reported a save that never happened. The "Save as file" button now appears only on a page opened from `file://` or served by the session bridge on `127.0.0.1`, and after a download attempt the status reads "If no file was saved, select the text below and copy it." "Copy reply" and the selectable payload text are unchanged.

## [0.13.3] - 2026-10-04

### Fixed

- `illustrate` page flows no longer wrap, so no line starts with a dangling arrow: a flow of up
  to four steps stays on one line and scrolls inside its card, and a longer flow is drawn one step
  per line. Each arrow now follows its box. A step label over 40 characters is cut at a word with
  `…` in both the record and the page, and the builder prints one stderr warning per cut label
  ([#6170](https://github.com/melodic-software/claude-code-plugins/issues/6170)).

## [0.13.2] - 2026-10-03

### Changed

- Shared `view-builder.mjs`, `view-runtime.js` synced ([#5868](https://github.com/melodic-software/claude-code-plugins/issues/5868)); no change to this plugin's own behavior.

## [0.13.1] - 2026-10-03

### Fixed

- `illustrate` refuses a `--page` that shares a directory with `--record`, and escapes markdown
  link and image brackets in record text. A failed page write removes the record it just wrote. Backslashes in model text are escaped so they cannot cancel a bracket escape.

## [0.13.0] - 2026-10-03

### Added

- `illustrate` explains a concept or a codebase topic as small diagrams, one idea each. It writes a
  markdown record and, by default, an interactive page view of it. Both come from one JSON model
  through `scripts/build-explainer.mjs`. The page is built from a checked-in template through the
  shared view builder (`lib/view-builder.mjs`), so untrusted text reaches it only as JSON data. The
  reader can search the word list, tick the pictures that are still unclear, and copy a short reply
  back into the session.
- `illustrate` options: the `zero-knowledge` preset ("ELI5"), the `ste` register, whose rules it
  loads from `docs-hygiene:write-for-humans`, and the `markdown` format. When the explainer-video
  plugin is installed, it offers a video view of the record. When that plugin is not installed, it
  says the video view is unavailable.

### Removed

- `eli5`. Use `/education:illustrate` with the `zero-knowledge` preset, or say "ELI5".

## [0.12.4] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.
- The `quiz-me` skill description no longer contains angle brackets: placeholders such as `<X>` are now uppercase words. The Agent Skills spec forbids XML tags in a description, and claude.ai strips them.

## [0.12.3] - 2026-10-02

### Security

- `eli5` builds its explainer with a checked-in builder (`scripts/build-explainer.mjs`), and
  `teach` builds a `codebase` lesson the same way (`scripts/build-lesson.mjs`). Each escapes every
  repository-derived field through the rendered-views escape helper, now carried at
  `lib/html-escape.mjs`, and stamps the generator marker. The page has no script, so a hostile
  string in a file, ADR, or commit renders as text. `--check <file>` flags a page that bypassed
  the builder.

### Changed

- `eli5` diagrams are `flow` and `stack` tables of boxes, replacing hand-written inline SVG.
- `eli5` never delegates to the upstream `eli5` plugin and no longer prints its install recipe: the
  fetched text and repository text it works from are untrusted, and the upstream page does not
  pass through the escape helper.
- A `codebase` lesson's quiz is a question list the learner answers in chat, replacing the spliced
  quiz component. `topic` lessons are unchanged.
- A `codebase` lesson chunk takes a `code` list; each snippet renders in a block that keeps its
  line breaks.

## [0.12.2] - 2026-10-02

### Security

- `quiz-me` builds its HTML report with a checked-in builder (`scripts/build-report.mjs`) that
  escapes every diff- and PR-derived field through the rendered-views escape helper, now carried
  at `lib/html-escape.mjs`, and stamps the generator marker. The report has no script, and a
  hostile title or diff line renders as text. `build-report.mjs --check <file>` flags a page that
  bypassed the builder.

## [0.12.1] - 2026-10-02

### Fixed

- `eli5` and `teach` no longer list a cream or off-white background among the styles to leave
  out, since the shared chrome's ivory background is the sanctioned default.

### Changed

- `eli5` points to `visualization:visualize` for choosing a form for content already in the
  conversation.
- `explain` says when to pick `adhd:clarify` (restructure) or `discipline:wait-what` (re-pitch
  one message) instead.

## [0.12.0] - 2026-10-02

### Changed

- Options follow the plugin option naming convention (`docs/conventions/plugin-option-naming/`).
  `quiz_policy` is a picker in `/config` (`off`, `on-request`, `always`, `above-threshold`), so a
  value outside that set is no longer accepted. The `quiz_policy` and `workspace_root` descriptions
  fit 300 characters; the unknown-value fallback, the codebase-mode rule, and the path grammar move
  to the README's "Option details".

## [0.11.13] - 2026-10-02

### Fixed

- The `eli5`, `explain`, and `quiz-me` argument hints use Claude Code's official bracket notation:
  each drops the prose after the grammar, which the skill body now carries.
- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action.

## [0.11.12] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.11.11] - 2026-10-01

### Changed

- Dropped citations of the removed topic-docs convention and the `docs/specs` tree.

## [0.11.10] - 2026-10-01

### Added

- **`education` ships a plugin eval suite for the `quiz-me` non-obvious-behavior-keying case.** Run with `claude plugin eval`, no skill text changes ([#3589](https://github.com/melodic-software/claude-code-plugins/issues/3589)).

## [0.11.9] - 2026-09-30

### Fixed

- **`teach` assembles a lesson with a splice script path that resolves.** `context/lessons.md` cited `splice-assets.sh` through the literal plugin-root token, which does not expand in a context file. It now reads `<skill-dir>/scripts/splice-assets.sh`, and `SKILL.md` gains a `## Spoke paths` section saying `<skill-dir>` is the skill's directory.

## [0.11.8] - 2026-09-29

### Fixed

- **`teach` `**Arguments.**` line leads with the argument hint,** so the hint and the line list the same actions.

## [0.11.7] - 2026-09-29

### Fixed

- **`teach` argument hint** lists the closed action set (`topic`, `codebase`, `mission`, `glossary`, `resources`, `explain`, `primer`, `exercise`, `assess`, `resume`, `status`) instead of `<action>`, still inside the 100-character house style.
- **Eval `quiz-me` case 9** is self-contained: it lists a small auth-middleware diff fixture (public-path guard, rate-limit-before-auth ordering, invalid-token failure path) in `files`, so the sandbox has a change to quiz on ([#3589](https://github.com/melodic-software/claude-code-plugins/issues/3589)).
- **Eval `setup` case 3** prompt no longer carries an escaped em dash.
- In-place corrections to released entries: `[0.11.6]` reworded to say only that the examples moved into the skill body; `[0.11.3]` issue reference linked.

## [0.11.6] - 2026-09-28

### Changed

- **Argument hints** on `teach` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  The examples moved into the skill body.

## [0.11.5] - 2026-09-28

### Added

- **Eval case:** `quiz-me` gains a case checking that quiz questions target non-obvious behaviors (guards, ordering, failure paths), not only obvious renames ([#3589](https://github.com/melodic-software/claude-code-plugins/issues/3589)).

## [0.11.4] - 2026-09-28

### Added

- **Eval floor:** `setup` now ships three or more eval cases each ([#4070](https://github.com/melodic-software/claude-code-plugins/issues/4070)). The skill-authoring checklist's three-case advisory stays advisory; this is coverage, not a new gate.

## [0.11.3] - 2026-09-27

### Fixed

- `teach`'s HTML lessons delegate visual design to "a frontend-design skill" when one is installed, and say none ships in this marketplace (Anthropic's `claude-plugins-official` has a `frontend-design` plugin), instead of routing to `/frontend-design:frontend-design` unmarked ([#4119](https://github.com/melodic-software/claude-code-plugins/issues/4119)).

## [0.11.2] - 2026-09-27

### Fixed

- **setup:** the reconfigure scope caveat now gives the measured reason to pass the scope
  `claude plugin list` reports: a rerun at another scope adds a second install record there and
  enables the plugin at that scope, while the value itself always lands in user settings. It no
  longer says the write lands at a scope that does not load. The advice is unchanged.
  It also says a rejected `--config` value prints a warning yet exits 0, so read the output.

## [0.11.1] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.11.0] - 2026-09-23

### Changed

- `eli5` names the styles an explainer page leaves out (a cream or off-white background, italic
  accent words in headings, numbered "01 / 02 / 03" section labels, pill-shaped badges), plus any
  the user names, passes that list to the upstream skill, and adds a disliked choice to it before
  redoing the page.
- `teach` names the same default styles, plus monospace labels and pill-shaped buttons, to leave
  out when first authoring the shared `lesson.css`, keeps that list as a comment at the top of the
  stylesheet, and appends a style the learner dislikes to it while removing the rule.

## [0.10.10]

### Changed

- The desktop-notification, eol-normalizer, go-format, and github test suites route repeated invocations through shared runner and counter helpers, the eol-normalizer hook derives its status from the taken message directly, and the education workspace lister and firecrawl updater drop a redundant subshell and conjunct, with identical output.

## [0.10.9]

### Fixed

- **teach: the HTML assets splice runs as a shipped script instead of a retyped recipe.** The documented assembly step was an awk program writing a sibling `lesson.html.tmp` and then renaming it over the lesson. That staged-move shape is refused by the guardrails bypass guard, so in any session running that guard the splice failed and the coach had no documented way to finish an HTML lesson without re-emitting the assets through model output. `skills/teach/scripts/splice-assets.sh` now carries the redirect and the overwrite, with the build itself in the sibling `skills/teach/scripts/splice-assets.awk` it runs once validation passes, and `context/lessons.md` invokes the script with two literal argv paths. The script replaces only the markers present in the lesson, exits 1 without touching the lesson when a marker occurs more than once, when a marker line holds anything besides the marker and whitespace (replacing that line whole would silently drop the rest of it, tags included), when a present marker's asset file is missing, unreadable, or empty, or when reading an asset fails partway through the build, and exits 2 on a usage error, a read-only lesson included. It builds the whole lesson in a sibling temp file before overwriting, guarantees a final newline, and preserves carriage returns on unspliced lines. `lessons.md` also states the one fallback: on a host where the script cannot run, inline both assets into that lesson's Write call once and keep `assets/` as the source of truth.

## [0.10.8]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.10.7]

### Changed

- **`quiz-me`: description prose no longer addresses the reader.** Anthropic's skill-authoring guidance keeps first and second person out of a description because it is injected into the system prompt; the rewritten clauses name the user, the session, or the repository instead. Quoted trigger phrases are unchanged.

## [0.10.6]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** Nine surfaces were rewritten: this changelog, `skills/quiz-me/SKILL.md`, `skills/setup/SKILL.md`, and the six `skills/teach/context/` documents. Wording only, with no change to any lesson format, asset rule, or quiz policy. Four headings in `lessons.md` lost a dashed separator and so changed anchor; the one in-file reference to them was updated in the same pass, and nothing outside the file linked to any of them. The released sections corrected in place are 0.9.0, 0.8.2, 0.8.1, 0.8.0, 0.7.0, 0.6.0, 0.5.5, 0.5.4, 0.5.3, 0.5.2, 0.5.1, 0.5.0, 0.4.0, and 0.3.1: their wording changed, their facts did not.
- **`skills/quiz-me/SKILL.md` names its reasons instead of selling them.** "Three value props" is now "Three reasons it exists", because a skill body states what a rule is for rather than advertising it.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, every `skills/*/SKILL.md`, and the `skills/teach/context/` tree.

## [0.10.5]

### Changed

- **teach:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).
- Give every worktree of one repository the same teach workspace on Git for Windows, where the drive-letter answer from git rev-parse --git-common-dir was read as a relative path and the canonical path had several spellings (prompt-audit follow-up F10)

## [0.10.4]

### Changed

- **quiz-me:** the literal-path note states the fallback when a guardrail blocks a write, without
  the cross-plugin issue reference.
- **teach:** the workspace-root ladder states its value grammar and its plugin-data rung without
  the precedent credit or the pre-ladder aside; the gather-call note drops its issue number;
  `context/lessons.md` states the workspace-HTML classification without the deviation note.
- **eli5:** the Examples section agrees with Gotchas that a bare `/eli5` may reach the upstream
  skill; the officialization gotcha states its trigger without narrating the upstream author's
  plans; the description keeps four example phrases.
- **setup:** the Output section reports the teach workspace root alongside the other two keys;
  the matching eval case asserts all three.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.10.3]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.10.2]

### Changed

- **`explain`: each core-move step now states an observable done-condition.** The
  four-step plain-language first pass said what to do but not how to know a step
  was finished, which is the premature-completion shape the completion-criteria
  check warns on. Step 2 (ground the artifact this turn, do not recall it) is
  the one that was invisible in the output when skipped.

## [0.10.1]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.10.0]

### Added

- **`eli5`, the visual explainer lane.** Answers a question as a diagram-led HTML artifact written
  for someone who knows nothing about the topic: one idea per diagram, minimal text, real
  identifiers kept but demoted to parentheses and monospace. It grounds itself in the actual
  artifact first (reads the module, finds the decision record, reads the incident writeup) rather
  than explaining from memory, and covers repository objects and general concepts alike. When the
  community `eli5` plugin is installed it delegates to that skill; when the plugin is absent it
  offers the install commands without running them, and produces the explainer itself either way.
  Interception is best-effort by design: a typed `/eli5` reaches the upstream skill directly, and
  the skill says so rather than claiming a guarantee the platform does not provide.

### Changed

- **`explain` is no longer the ELI5 destination.** The `ELI5` trigger keyword, the rung-1 label,
  the five-year-old tone anchor, the invitation line, and the two eval strings that named ELI5 all
  move to the new sibling. `explain` keeps every other trigger and its full altitude mechanism,
  including the plain rung it opens at: it still simplifies, just not to a five-year-old. This
  **reverses part of the 0.5.2 decision** that closed the explain/clarify trigger design with "All
  existing `explain` trigger keywords are preserved"; that guarantee held while `explain` was the
  only lane, and the split by medium supersedes it.
- **`README.md` documents the two one-shot lanes** and the optional upstream plugin, including why
  this plugin does not declare it as a hard dependency.

## [0.9.0]

### Changed

- **`explain`: vocabulary-ladder entries and an original-ask success condition.** Rung-2 terms of
  art now arrive as ladder entries: the term, an ordinary-words definition, and a modeled "you
  can now say" sentence the user can reuse. When the explanation serves a task the user was
  stuck on, success is judged by whether their next prompt names what they mean (bare
  comprehension asks are exempt by scope). Adopted from the "Finding Your Unknowns" corpus at the
  integration sign-off (team-convention tier; provenance in `docs/FINDING-YOUR-UNKNOWNS.md` in the
  marketplace repository). Evals extended, including a new original-ask case.
- **`quiz-me`: diff-sourced, anchored questions and a fresh-context answer key.** Quiz questions
  are authored from the change's actual diff and the report's own sections; every question is
  anchored to the section that teaches its answer and a miss routes the reader to that exact
  section before any retry; the embedded answer key is produced or verified by a fresh-context
  pass reading only the report and diff (re-derived from the artifact alone when no fresh surface
  is available). Same adoption basis; evals extended for all three contract lines.

## [0.8.8]

### Changed

- **Authoring-doctrine pass over `README.md`, `skills/teach/SKILL.md`, `skills/teach/context/exercises.md`.** Fixed pointers and cross-references that did not resolve; sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.8.7]

### Changed

- **`teach`'s pedagogy model moves to `context/pedagogy.md`.** The three layers, the
  fluency-versus-storage-strength distinction, the research grounding, and the zone of proximal
  development shape how every action behaves but are not themselves actions, in a body that was
  over the recommended size. The hub keeps the one-paragraph model and says when to read the rest.
  Docs-hygiene sweep, L2-progressive-disclosure.

## [0.8.6]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.8.5]

### Changed

- **setup:** remaining instruction-surface punctuation after the 0.8.4
  plugin-wide rewrite. The headless reconfigure example now starts
  `already installed` as its own sentence.

## [0.8.4]

### Changed

- **Instruction-surface de-slop (#2891, education cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.8.3]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.8.2]

### Fixed

- **`setup` skill:** the headless reconfiguration route no longer prescribes `claude plugin
  uninstall` + reinstall. That instruction rested on an unversioned claim that `claude plugin
  install --config` is ignored once a plugin is installed, and following it dropped the plugin's
  whole stored `pluginConfigs` entry, resetting every declared option to its manifest default.
  On Claude Code 2.1.240 a plain `claude plugin install … --config` against an already-installed
  plugin prints `already installed` and still writes the value, so that is now the documented
  route, stamped with the CLI version it was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). This skill is
  check-only, having no `apply` action, and `check` still closes by telling the reader to
  rerun it in a fresh session and report the observed value, never asserting an unobserved
  change.
- **Docs:** the generated options block's headless route no longer implies `--config` applies
  only at install time, and now carries the CLI version its claim was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). The block also
  now separates the write from its effect: the value is stored immediately, but hooks are handed
  their `CLAUDE_PLUGIN_OPTION_*` at session start, so a check run in the same session still
  reports the old value and that is not a failed write. Two upstream links that pointed at empty
  backward-compatibility anchors on the settings page were repointed at the headings that hold
  the content.

## [0.8.1]

### Changed

- **`teach`: the whole research-grounding ladder names the Skill tool (#3002).** Tier 1's
  `/discovery:research` and its `/context7:lookup` / `/firecrawl:firecrawl` fallback rungs, tier 2's
  `/discovery:research-deep`, tier 3's `/knowledge:map-corpus`, and the adjacent intake/sources
  line (`/discovery:blindspot`, `/dometrain:grounding`, `/x:read`) now all say "via the Skill
  tool". Applying the rule to one rung of a ladder and not the rest was the defect. Tier 1 also
  lost a mid-sentence lowercase "invoke" left by the first pass. `context/lessons.md`'s visual-design
  delegation to `/frontend-design:frontend-design` carries the phrasing too: the rubric's
  `disable-model-invocation: true` exemption is keyed on the TARGET, and `teach` being `true`
  itself says nothing about what it may reach.
  Wording only. The tier order, presence gates, and the terminal WebSearch rung are unchanged.
  `education:setup` references are left as prose: it is `disable-model-invocation: true`, so the
  rubric's invocation-reach invariant keeps it human-only.

## [0.8.0]

### Added

- **`teach`: build a diagram up rather than opening with the finished one, and stop a lesson
  degenerating into a reference dump.** Two rules absorbed from an upstream cursor/plugins skill
  (`docs/upstream/cursor-pstack.md`, the `teach` section) into the lesson contract.

  When a system has three parts or more, the lesson grows its picture in steps: every new diagram
  repeats the one before it plus one added part. A lesson on a PreToolUse hook first shows the tool
  call reaching the tool, next puts the hook between them, and last adds the deny result going back
  to the model. Each step stays small and holds one idea, so a few growing diagrams teach more than
  one busy one. A figure that shows every part at once, most of all when it closes the lesson, works
  as reference material. A fleet-wide check found this rule missing before it landed.

  The second rule names the failure the first one prevents in prose: enumerating the functions,
  constants, or fields a thing has produces something shaped like a lesson that teaches nothing. Say
  what problem each part solves and how it works; if the draft reads like a changelog it belongs in
  the concept's `reference.md`.

  Both landed in `context/lessons.md` rather than in `visualization:visualize` or
  `education:explain`, which an adversarial audit of the plan showed were both wrong homes.
  `visualize` declares itself a form-and-medium router that "is not a craft teacher" and does not do
  comprehension work, and the build-up rule is comprehension-driven by upstream's own words. And
  `explain` is an ELI5 altitude drop that never lists functions in the first place, whereas the
  Teach/Practice/Go-deeper lesson unit is exactly what can degenerate into one.

## [0.7.1]

### Changed

- **Explicit `disable-model-invocation` on `explain` and `quiz-me` (#2968).** Both skills now state the
  invocation mode the harness already applied for an absent key (`false`), so the choice is
  auditable and gated by `skill-quality:check` check 24. No behavior change. Rubric:
  `docs/conventions/invocation-mode/README.md`.

## [0.7.0]

Two consumer-visible default changes (lesson format, topic-workspace location). The
`teach-skill-comparison` topic audit (PR #2958 carries the full Brief and plan) is the design record.

### Changed

- **Learning workspaces are classified as user documents, not machine state: a deliberate,
  documented deviation from the plugin philosophy's plugin-data default.** A learning workspace
  is the user's own long-lived study material (mission, glossary, lessons, references): it should
  be visible, portable, and survive plugin removal the way documents do, not live in an opaque
  machine-state directory. `teach` therefore resolves a workspace-root ladder: project
  declaration → `workspace_root` userConfig → one-time ask → the OS Documents folder's
  `Claude Learning/` home → `${CLAUDE_PLUGIN_DATA}`. Topic-mode workspaces default to the
  Documents home where one is eligible. **Codebase-mode workspaces stay under plugin data by
  default**: their lessons embed repo snippets, and Documents roots are commonly cloud-synced
  (OneDrive/iCloud), so repo-derived state must not silently leave the machine for a private
  repo. Privacy beats visibility there. Existing plugin-data workspaces stay readable forever
  (the ladder always scans that root); migration is a one-time offer, never forced.
- **Lessons default to interactive, self-contained HTML where the learner's host can render
  it** (headless/SSH/remote/cloud hosts keep markdown; so do lessons where interactivity pays
  nothing). The durable trio of `reference.md`, learning records, and `GLOSSARY.md` stays
  markdown. Lesson HTML embeds shared assets by a scripted splice from the workspace `assets/`
  library (stylesheet + answer-shuffling quiz component), never re-emitted per lesson; in-page
  quizzes end in a copy-out result block graded in conversation, recorded as learning-record
  evidence. The page never self-certifies.
- **Mission interview runs BEFORE workspace creation** (it crystallizes the raw subject name
  the slug and collision guard need) and harvests fields the opening message already answers;
  whole-repo/deictic subjects route to codebase mode under a stable derived content name.
- **codebase action argument renamed `<concept>` → `<topic>`** with the concepts-are-smaller-
  units mapping stated.

### Added

- **Storage-strength pedagogy** (from the upstream teach skill, re-adopted): fluency-vs-storage
  distinction, desirable-difficulty triad for skills practice only (retrieval practice, spacing,
  interleaving), the knowledge/skills difficulty asymmetry, and the equal-length quiz-answer
  rule.
- **Graduated research-grounding ladder** for lesson claims: tier 0 no-dispatch (repo files
  Read this turn, verified RESOURCES.md citations) → tier 1 `/discovery:research` with
  inline-fetch fallbacks → tier 2 seeding via `/discovery:research-deep` → tier 3
  `/knowledge:map-corpus` + digests. Every cross-plugin name is presence-gated; roughly one
  research dispatch per session; parametric recall banned at every tier.
- **Spaced review**: `resume` surfaces due-for-review floor concepts (record age × domain
  velocity) before advancing the frontier; `status` adds a due-for-review flag from
  filename/mtime heuristics only.
- **Open-lesson affordance** (permission-gated `open`/`xdg-open`/`start`; skipped on
  remote/web hosts) and a presence-gated publish-as-artifact flavor.
- **`workspace_root` userConfig** for teach, mirroring the `knowledge.library_dir` value
  grammar; surfaced by `/education:setup`.
- **`list-workspaces.sh` multi-root scan + `--default-root`** (OS Documents resolution with the
  exists-and-not-`$HOME` guard), linked-worktree slug hoisting via `git rev-parse
  --git-common-dir` with legacy per-worktree slugs still scanned and labeled; regression suite
  extended to 29 checks.
- **Five new teach evals** (research-tier selection, root-ladder resolution, platform-aware
  lesson format, due-for-review surfacing, deictic routing); eval 1 amended to the root-ladder
  expectation.

## [0.6.4]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.6.3]

### Added

- **`/education:setup` check-only setup skill** for `quiz_policy` and `report_library_dir`
  userConfig verification (#988).

## [0.6.2]

### Fixed

- **education:teach loads under worktree isolation (#1687).** Workspace listing moved out of the pre-compute block into a body Bash call.

## [0.6.1]

### Fixed

- **education:teach loads under worktree isolation (#1687).** Workspace listing moved out of
  the pre-compute block into a body Bash call so `${CLAUDE_PROJECT_DIR}` / `${CLAUDE_PLUGIN_DATA}`
  expansions no longer refuse at skill load.

## [0.6.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.5.5]

### Added

- **`quiz-me`: report narrative sections get a length calibration.** The report contract densely
  specified self-containment, answer-key embedding, and retention slugging but carried no length
  guidance for the four free-form narrative sections, the most padding-prone genre (explanatory
  narrative for a human reader) in a retained, growing library. The contract now carries it:
  match each section's length to what the change needs; no filler, redundant summaries, or
  boilerplate.

## [0.5.4]

### Fixed

- `/education:teach` failed to load entirely when invoked from a worktree-isolated agent.
  Its `## Pre-computed Context` line derived the workspace slug inline, and the harness
  composes a skill's pre-compute commands into a shell invocation the worktree-isolation
  Bash guard checks: the guard refuses any genuine `$`-expansion, and the line carried
  `$p` / `$b` / `$h` locals plus `$(realpath …)`, `$(basename …)` and `$(printf … sha256sum …)`
  substitutions. The derivation now lives in a bundled
  `skills/teach/scripts/list-workspaces.sh`, invoked with plugin variables only
  (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PROJECT_DIR}`, `${CLAUDE_PLUGIN_DATA}`), which the
  harness substitutes into literal paths before any shell sees them, so the composed
  command contains no `$` for the guard to refuse, while the script file uses `$` freely.
  SKILL.md's "Workspace layout" section remains normative for the slug derivation and now
  names the script as its implementation. Refs #1687.
- The teach pre-compute probe reported **nothing at all** for a project with no
  workspaces, instead of the `none` its own fallback intended. `ls -d … 2>/dev/null |
  head -20 || echo "none"` binds `||` to the pipeline, whose status is `head`'s, and `head`
  exits 0 even when `ls` matched nothing, so the fallback was unreachable and the skill
  loaded with an empty value that reads the same as a broken probe. The bundled script now
  prints `none` on a no-match; the invoking line keeps its own `|| echo "none"` for the
  distinct case of the script itself being unavailable.

## [0.5.3]

### Fixed

- `/education:teach`'s optional HTML output no longer calls itself "ephemeral placement"
  while writing into persistent machine state, and no longer offers two placements for
  one artifact. The bullet in `skills/teach/context/lessons.md` allowed either the
  workspace concept slice **or** OS temp, which made placement non-deterministic, and its
  title collided with the marketplace topic-docs **ephemeral tier**, a tier a workspace
  artifact does not belong in. A concept's HTML *is* that concept's lesson artifact: the
  workspace is durable cross-session coaching state that `resume` reopens, so it is
  machine state, and the single placement is now the concept slice. "Ephemeral" in the
  eagerly-loaded `skills/teach/SKILL.md` surfaces as well as in this doc is pedagogical
  (rarely revisited, regenerable) and is now stated as such at each. The classification is justified by the slice
  the file belongs to, and explicitly **not** by any claim that something re-reads the
  lesson. `resume` opens `concepts/<concept>/`, so a lesson rendered to temp would leave
  that concept holding a reference and an exercise with its lesson missing. The Staleness
  check covers references and the glossary, never lessons.
  `skills/teach/SKILL.md` no longer calls the HTML "session output" either.
- The `primer` action's HTML vocabulary ladder had **no resolvable path**: it routed
  through the workspace placement above while creating no workspace, so there was no
  `<mode>`, `<topic>`, or `<concept>` to substitute. It is read once and never again, so
  it is now routed explicitly through the topic-docs ephemeral tier: one file per run
  via the platform's temp primitive, resolved deterministically, never the session
  scratchpad, and never deleted before the path is handed back. Its `mktemp` invocation
  names the temp root in the template, the one form that cannot land the file in the
  working directory, and takes the `-d` run-directory form with `primer.html` written
  inside it: BSD `mktemp` on macOS substitutes only **trailing** `XXXXXX`, so the
  `…-XXXXXX.html` file template this entry originally prescribed could not create the
  primer on macOS. See `docs/conventions/topic-docs/README.md` §"The ephemeral tier".
- An HTML lesson now has a **canonical filename and a replacement rule**. Allowing a
  lesson to be HTML left the name unspecified while the workspace schema and the
  `explain` action both named `concepts/<concept>/lesson.md`, so re-rendering a concept
  could leave a stale `lesson.md` beside an unnamed HTML file with nothing telling a
  resumed session which was current. The HTML lesson is `lesson.html`. It **replaces**
  `lesson.md` rather than joining it, so there is one lesson file per concept and never
  both, and every surface that names the file now says so.
- **The slug-collision guard survives an HTML lesson.** Letting `lesson.html` replace
  `lesson.md` removed the guard's only identity source: `skills/teach/SKILL.md` "Path
  resolution rules" compares an existing slice's recorded raw concept name before reusing
  its slug directory, and that name lived solely in the Markdown `**Concept:**` line. With
  an HTML lesson there was no equivalent field, so `C++` and `C#`, which both normalize
  to `c`, could silently share one slice. `lesson.html` now MUST carry
  `<meta name="concept" content="<raw concept name>">`, and the rule names the marker per
  format rather than per file, so the guard no longer depends on the lesson's extension.

## [0.5.2]

### Changed

- `/education:explain` description gains a disjoint-trigger boundary vs the new
  `adhd:clarify`: `explain` changes ALTITUDE (plain words, lossy), `clarify`
  changes STRUCTURE (faithful restructure, no altitude loss). This keeps the two
  auto-firing skills from colliding on the shared "previous response" default
  target. Routing is on intent, not overlapping phrases. All existing `explain`
  trigger keywords are preserved.

## [0.5.1]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention. Bash-only pipelines must not fall through to a
  PowerShell host.

## [0.5.0]

### Added

- New `quiz-me` skill (`/education:quiz-me`), a post-work comprehension
  check. After a change is complete it generates a self-contained HTML
  report of what was done (context, intuition, decisions) with a quiz at
  the bottom the user answers, verifying that the HUMAN absorbed the work
  rather than the artifact. Non-gating by default; the new `quiz_policy`
  userConfig (`off`, `on-request`, `always`, `above-threshold`) tunes how
  often a quiz is offered, never whether the merge is blocked. A
  `recall <query>` action answers "what did we do
  on `<ticket>`" from a retained report library first, git/tracker
  archaeology second. Reports are keyed on repo identity and stored under
  `${CLAUDE_PLUGIN_DATA}` (or the new `report_library_dir` userConfig),
  never in the consuming repo's tree.

### Changed

- The plugin now declares `userConfig` (`quiz_policy`,
  `report_library_dir`), both optional with defaults that preserve
  zero-config behavior. The README Configuration section documents them.

## [0.4.0]

### Added

- New `explain` skill (`/education:explain`), a one-shot, plain-language
  sibling to the multi-session `teach` coach. It drops any concept, code,
  error, architecture, or the previous assistant response to genuinely plain
  words (concrete analogy, zero jargon), then layers altitude up only on
  request (high-school, then peer level). An empty argument targets the
  previous assistant response (anaphora), so "I don't get it" needs no topic
  named. Unlike `teach`, it auto-invokes on colloquial triggers, runs a Feynman
  gap check that surfaces an understanding gap instead of papering over it, and
  closes by offering `/education:teach topic <x>` for ongoing coaching.

## [0.3.2]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.3.1]

### Changed

- README Requirements now declare the skill's Bash + coreutils mechanics
  (`sha256sum`/`shasum`, `realpath`, `tr`, `sed`) with their Windows path
  (Git Bash bundles all of them), replacing the inaccurate "none beyond
  Claude Code", as part of the cross-platform declaration wave.

## [0.3.0]

First versioned release covered by this changelog; see the git history of
`plugins/education/` for earlier changes.
