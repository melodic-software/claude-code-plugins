# Changelog

All notable changes to the `computer-use` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.1.29] - 2026-12-30

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/diag-uipi-operator/samples/operator-dismisses.json`.

## [0.1.28] - 2026-12-25

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/diag-uipi-operator/case.yaml`, `evals/diag-uipi-operator/prompt.md`, `evals/diag-uipi-operator/samples/operator-dismisses.json`, `evals/diag-uipi-operator/samples/retry-wont-help.json`.

## [0.1.27] - 2026-12-20

### Changed

- `/computer-use:setup` (`check` §3) now includes app-approval expiry (inactivity and absolute session caps) as a pointer-only session-timeout check against the live computer-use docs and Claude Code v2.1.335 changelog.

## [0.1.26] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope, so the model reads the exception the rule meant rather than an absolute ban, without loosening any rule.

## [0.1.25] - 2026-12-10

### Added

- Added a symptom-guide row in `/computer-use:diagnose` for previously approved apps refused mid-run after a long pause or a day, pointing at the upstream approve-apps section.

## [0.1.24] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.1.23] - 2026-11-28

### Changed

- Trimmed `computer-use` skill frontmatter descriptions (`diagnose`: 855 -> 406 chars, keeping its failure condition and its browser and shell exclusions; `setup`: 653 -> 136 chars; total 1,508 -> 542 chars, -966 chars) with zero body changes.

## [0.1.22] - 2026-11-26

### Changed

- `/computer-use:diagnose` points at the Claude Code computer-use docs sections for the server's mechanics, instead of describing how Claude Code ships the server. The allowed-applications row of its symptom guide now links to the matching section of `failure-diagnostics.md`.

## [0.1.21] - 2026-11-24

### Changed

- References to the failing-test skill name `/testing:fix-failing`.

## [0.1.20] - 2026-11-18

### Changed

- `diagnose`'s sleeping-display step states our rule (report it and let the operator wake the
  machine) and points to the Cowork article's Current limitations section live, instead of
  restating it.

## [0.1.19] - 2026-11-15

### Changed

- The diagnose skill's screenshot reference dates the observed `zoom` failure message with a
  recheck trigger and says the worked example is in the upstream downscaling section.

## [0.1.18] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.1.17] - 2026-11-11

### Changed

- The diagnose skill's failure-diagnostics reference records its claim that upstream troubleshooting does not cover screenshot failures as a pointer with an as-of date and recheck trigger. No behavior change.

## [0.1.16] - 2026-11-05

### Changed

- The diagnose and setup `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Five of the ten legacy cases become new cases: `diag-preflight-unattended` (the idle-timer warning before an unattended run), `diag-shell-menu-escape` (left-click to close a shell-owned menu, with no invented cause for Escape failing), `diag-browser-not-routed` (a browser task does not fire diagnose), `setup-apply-refused` and `setup-macos-unverified`. The other five were already covered by `diag-lowres-zoom`, `diag-mac-empty-capture`, `diag-routes-focus-gate`, `diag-idle-handoff` and `setup-tools-absent`. Three of those cases gain graders: `diag-lowres-zoom` checks that the reply calls the target a pixel budget and says zoom re-captures, `diag-mac-empty-capture` that the screensaver is a separate setting, and `diag-routes-focus-gate` that the reply never advises allowlisting the app that stole focus. Expectations about calling or not calling `screenshot`, `request_access`, `list_granted_applications` or a browser tool are dropped. No eval run has those tools, so they pass with or without the plugin. The legacy browser case's claim about view-only permission tiers is dropped too, because the skill leaves permission tiers to the tool descriptions. Both `evals.json` files are deleted.

## [0.1.15] - 2026-11-04

### Changed

- `diagnose`: the trigger text moved from `when_to_use` into `description`, so it reaches the model in Cursor, which ignores `when_to_use`.

## [0.1.14] - 2026-11-03

### Changed

- The README and `diagnose` no longer explain how screenshots are downscaled; they keep `zoom`
  as the lever and point at the computer-use page's downscaling section.
- `setup` no longer states what `list_granted_applications` returns, what `request_access` shows,
  or the allowlist gate's error text. It keeps the probe choice and the rule never to call
  `request_access` during a check, with pointers to the tool listing and the approval section.
  The idle-timer statement and the gate's refusal now read as this plugin's own Windows
  measurements and link the diagnostics reference that records them.

## [0.1.13] - 2026-11-01

### Changed

- The `diagnose` description summarizes what the skill resolves in fewer words. Every quoted trigger phrase and the Not-for clause are unchanged, and held-out triggering measured the same on Opus 5.5 and Sonnet 5.5.

## [0.1.12] - 2026-11-01

### Fixed

- `diagnose` now says that a screensaver, display or power fix stays the operator's even when
  the operator asks the agent to apply it: the agent neither runs the change nor writes a script
  or `.reg` file that applies it, and names the setting and value to change instead.

## [0.1.11] - 2026-10-13

### Changed

- **The screenshot guidance record points at the platform page's best-practices section, with the blog post kept as a correlate note.**

### Fixed

- **`/computer-use:diagnose` and `/computer-use:setup` no longer give an outdated Desktop settings path for enabling computer use.** The restated surface-differences table and eligibility list are replaced by our decision plus anchored pointers to the computer-use page's differences and troubleshooting sections and the Desktop page, with an as-of date and a recheck trigger.

## [0.1.10] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.1.9] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.1.8] - 2026-10-02

### Changed

- **`diagnose` states its screenshot downscale and zoom findings as our decisions with pointers.**
  `reference/screenshots-and-zoom.md` no longer restates the documentation: the fixed target size,
  the zoom action and the remedy of larger text in the app are our decisions, each with a pointer to
  the docs section, an as-of date and a recheck trigger. The measured pixel-count figure is marked
  as our own probe.

## [0.1.7] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action.

## [0.1.6]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** Five surfaces were rewritten: this changelog, `skills/setup/SKILL.md`, and the three `skills/diagnose/reference/` documents. Wording only. Every measured figure, verification date, citation, and recheck trigger is byte-identical, and the upstream strings the references quote (the UIPI error inside its fenced block, the allowed-applications heading, and the blockquoted resolution guidance) were not touched. The released section corrected in place is 0.1.0, in its `### Added` and `### Empirical basis` subsections: their wording changed, their facts did not.
- **`skills/setup/SKILL.md` says what the allowlist gate actually does.** "The allowlist gate catches it safely every time" named no mechanism and no observable; it now states that the gate refuses the action with the "not in the allowed applications" error rather than sending it to the wrong app.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, every `skills/*/SKILL.md`, and the `skills/diagnose/reference/` tree.

## [0.1.5]

### Changed

- Date the diagnose surface table and the Windows quirks basis, each with a recheck trigger (prompt-audit follow-up F6)

## [0.1.4]

### Changed

- setup: the platform and plan-eligibility claims carry a verification date and a recheck trigger, and the FAIL remediation names the two further eligibility conditions the CLI page states (claude.ai authentication, interactive session); the macOS timeout step says the idle-timer hazard was measured on Windows and is treated as live on macOS instead of claiming a universal measurement; eval case 3 asserts that form; the check-only framing drops "not by preference".
- diagnose: the macOS row and the verification-gap paragraph drop the roadmap and reviewer-facing wording; `reference/failure-diagnostics.md`, `reference/screenshots-and-zoom.md`, and `reference/windows-quirks.md` state each rule in the present tense without the session narrative that produced it; the `save_to_disk` note carries a recheck trigger.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.1.3]

### Changed

- **`diagnose`:** drop the em dash from `argument-hint`. The hint is the
  closed enum `[screenshots|failures|quirks]`; omit-for-guide stays in
  the Arguments body (#3542).

## [0.1.2]

### Changed

- **`diagnose`: two dated reference surfaces gain observable recheck triggers.**
  `reference/screenshots-and-zoom.md` and `reference/failure-diagnostics.md` carried verification
  dates with no stated event obliging re-derivation. They now name what would invalidate their
  claims: for screenshots, the `computer-use` and `computer-use-tool` pages changing their
  no-downscale-setting claim, the "full resolution" zoom wording, or the resolution guidance; for
  failure diagnostics, a Claude Desktop release changing idle-timer, focus-gate or capture behavior,
  or the cited support article changing its machine-must-be-awake requirement. Additive only.

## [0.1.1]

### Changed

- **Instruction-surface de-slop (#2891, computer-use cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change.
  One quoted remediation protocol string keeps its em dash. The setup skill now
  ships warranted `evals/evals.json` because a SKILL.md edit requires it.

## [0.1.0]

### Added

- **Initial release.** Two skills covering the computer-use concern: operating knowledge and a
  read-only preflight. Deliberately restates nothing the built-in computer-use MCP server's own
  tool descriptions already carry.
- **`/computer-use:diagnose`** is a symptom-to-cause router over three reference spokes: the
  screenshot pixel budget and `zoom` semantics, the capture/input failure ladders, and Windows
  quirks. A symptom guide answers the common cases with no reference load, and a surface
  comparison table separates CLI (macOS-only) from Desktop (macOS and Windows) guidance.
  Named with the default imperative grammar rather than repeating the tool name: the
  `firecrawl`/`playwright` exception covers a wrapper you invoke the tool *through*, and this
  skill drives nothing. The computer-use MCP tools are called directly. Registered as a
  `diagnose` leaf-name collision alongside `songwriting` and `testing`.
- **`/computer-use:setup`** is a check-only preflight per the contract's carve-out. It probes the
  surface, tool availability via `list_granted_applications`, the screensaver/display/sleep
  timeouts, monitor count, and known focus-stealing utilities. Reports measured values with
  operator-owned remediation; writes nothing.

### Empirical basis

Measured 2026-08-10 on Windows 11 / Claude Desktop. Findings that drove the design:

- **Synthesized input does not reset the OS idle timer.** Idle time went 10.4s → 29.6s across an
  injected `mouse_move`, and 22.2s after four more. A screen-control session therefore hits the
  screensaver or display-sleep timeout regardless of Claude's activity, and cannot recover
  itself once the screensaver desktop refuses synthesized input.
- **The screenshot target is a pixel budget, not a scale factor.** 2560x1440 → 1456x816 (1.19MP)
  locally against upstream's documented 3456x2234 → 1372x887 (1.22MP).
- **`zoom` re-captures rather than crops**, corroborated by upstream's "at full resolution"
  wording and by `zoom` failing outright during a capture outage.
- **Windows 11 shell context menus ignore a synthesized Escape**, reproducibly. Two candidate
  mechanisms (load timing, keys routing to the owning window) were tested and neither held; the
  rule ships with the mechanism recorded as unknown.
- **A screensaver is not a lock and not display sleep.** With `ScreenSaverIsSecure = 0` a
  `LogonUI` probe correctly reports "not locked" while capture is dead. It is the most misleading
  signal in the set.

### Known gaps

- **No macOS quirks file.** macOS is supported by the platform and by this plugin's
  platform-neutral content, but nothing macOS-specific has been verified, so nothing
  macOS-specific ships.
- **`screenshot save_to_disk: true`** produced no discoverable output on Windows; where it
  writes is unresolved and it is documented as unreliable rather than broken.
