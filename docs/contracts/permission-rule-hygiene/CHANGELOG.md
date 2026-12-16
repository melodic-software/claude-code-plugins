# Changelog for the Permission Rule Hygiene Convention

Notable changes to the permission-rule-hygiene convention. The convention states a principle and three
anti-patterns; it is enforced by `/claude-config:audit-permission-grants` (checks
P1/P2/P3), whose detector and criteria version independently of this document.

## [1.7.1] - 2026-12-16

The principle, the three anti-patterns, and the correct pattern are unchanged.

- **Anti-pattern 1 and Probed behaviors:** cites changelog 2.1.340 for auto mode blocking flagged
  MCP browser and simulator actions (such as Playwright clicks) even when an allow rule covers
  them, which the permission-modes page does not state yet, and clarifies that this is a runtime
  safety-check override outside the static P1 table (#21463).

## [1.7.0] - 2026-11-21

The principle, the three anti-patterns, and the correct pattern are unchanged.

- **Anti-pattern 1:** quotes the permission-modes page's current eight-class drop list (re-fetched
  2026-11-21), which adds a wrapper followed only by a wildcard, shell rules that start with a
  wildcard, and some wildcarded paths. It cites changelog 2.1.327 for the widened package-runner
  class (path and version forms), which the page does not state yet, and adds a table of which
  classes the P1 detectors cover.
- **Known gap:** the leading-wildcard wrapper candidate is now rejected, since auto mode drops rules
  that start with a wildcard.

## [1.6.5] - 2026-11-18

Wording only; the principle, the three anti-patterns, and the correct pattern are unchanged.

- **Auto-mode section:** renamed "Write every rule for the auto-mode case", since the old heading
  restated the permission-modes page; the moved-stub in `docs/conventions/` links the new anchor.
  The pointer drops its as-of date and recheck trigger, and the source conflict names its topic
  without restating either page's position.
- **Known gap:** the bundled-path consequence states this convention's rule for a `bash <path>`
  rule and points at the process-wrappers section, in place of restating which wrappers are
  stripped.

## [1.6.4] - 2026-11-04

Wording only; the principle, the three anti-patterns, and the correct pattern are unchanged.

- **`env.PATH` substitute:** the pointer for what `env` covers moves to the settings reference's
  `env` entry, since the settings page no longer carries that text.

## [1.6.3] - 2026-10-24

Evidence only; the principle, the three anti-patterns, and the correct pattern are unchanged.

- **Known gap: re-surveyed on Windows on Claude Code 2.1.309.** All 8 fresh sessions carried a
  plugin `bin/` on `PATH`, so the intermittent non-delivery did not reproduce. The section records
  the result and its limits, and says to re-survey with fresh sessions because snapshots no longer
  outlive their session. The bundled-path guidance stands
  ([#6760](https://github.com/melodic-software/claude-code-plugins/issues/6760)).

## [1.6.2] - 2026-10-11

Changelog only; the convention text is unchanged.

- **Declared in-place correction to the released 1.3.1 entry.** Its quote of the old opening
  sentence carried the sentence's original markdown link to
  `../../../plugins/claude-config/skills/audit-permission-grants`, a path that no longer exists, so
  the repository's link check failed on it. The quoted sentence, markdown and historical path
  included, is now an inline code span instead of a live link; its text is unchanged.

## [1.6.1] - 2026-10-10

Wording only; the principle, the three anti-patterns, and the correct pattern are unchanged.

- **"Auto mode is the built-in default" no longer restates which sessions start in auto mode.**
  The quoted version floors and one-time offer, and the claim that the default is plan-scoped and
  skips provider-routed sessions, are replaced by our assumption (any session may start in auto
  mode, and our unattended lanes launch in it) with a pointer to the permission-modes section that
  says which mode a session starts in, plus a source-conflict record for the release that first did
  so.

## [1.6.0] - 2026-10-08

Additive; the principle, the three anti-patterns, and the correct pattern are unchanged.

- **Added a Probed behaviors section
  ([#6645](https://github.com/melodic-software/claude-code-plugins/issues/6645)).** Four records
  measured by `/harness-ops:behavior-probes` cases on Claude Code 2.1.295: a narrow allow rule
  passes a classifier-blocked command and matches only the literal string; a PreToolUse hook
  `allow` also skips the classifier; an ask rule becomes a denial under `claude -p`, including in a
  foreground subagent; and `autoMode` rules apply from `--settings` but not from project settings,
  with the defaults kept when `"$defaults"` is omitted.

## [1.5.0] - 2026-09-29

Additive guidance; the principle, the three anti-patterns, and the correct pattern are unchanged.

- **Recorded the house position on inline-dependency runners.** Anti-pattern 1 gains a short
  subsection: bundled scripts are not launched through PEP 723 inline-dependency runners (`uvx`,
  `pipx run` and the like), because an allow rule written for a package runner is dropped in auto
  mode and grants nothing.

## [1.4.0] - 2026-09-12

Substantive correction to anti-pattern 2. The convention asserted that `${CLAUDE_PLUGIN_ROOT}` is not
substituted in `allowed-tools`, on the stated evidence that the token "does not appear anywhere on
that page". Both halves were false against a live raw-markdown fetch (2026-09-12): the token appears
twice on the skills page, and that page states *"In a plugin skill, Claude Code substitutes
`${CLAUDE_PLUGIN_ROOT}` and `${CLAUDE_PLUGIN_DATA}` in the same two places"* as `${CLAUDE_SKILL_DIR}`
and `${CLAUDE_PROJECT_DIR}`. The upstream changelog corroborates independently: the substitution was
a bug fixed in **v2.1.0**, so the claim was wrong for the convention's whole life.

The corrected rule keeps the boundary the docs draw rather than inverting the claim wholesale. The
plugin-scoped pair is *"Substituted only in plugin skills"*, so it stays inert in a personal or
project skill, in an agent or command, and in any settings file's `permissions.allow` array, which no
page documents as a substitution site at all.

Also corrected: the anti-pattern-1 drop-list enumeration in the leading-wildcard bullet omitted
`Monitor` allow rules, a sixth documented class added upstream in v2.1.236.

Consumers must re-sync. The `audit-permission-grants` detector's P4 check was the executable form of
the false claim and emitted 17 false positives in this repository alone.

## [1.3.2] - 2026-08-31

Docs-only patch. The anti-pattern-3 bullet quoting the skills page's `allowed-tools` semantics now
cites the owning section by anchor and carries a re-verified date (2026-08-31) with a divergence
trigger, per the upstream-drift convention's four-part shape; the quoted spans themselves were
re-verified verbatim against a live raw-markdown fetch and are unchanged.

## [1.3.1] - 2026-08-28

Corrective patch: the principle, the three anti-patterns, and the correct pattern are all unchanged.
The enforcement sentence names its enforcer by public invocation instead of by a filesystem path
into another plugin's tree, and this file's own preamble stops naming a skill that does not exist.

- **The enforcement citation was a path an installed reader cannot resolve.** The opening section
  read ``Enforced by the [`audit-permission-grants`](../../../plugins/claude-config/skills/audit-permission-grants) skill in the `claude-config` plugin``. That link resolves only inside the marketplace checkout, and
  three plugin surfaces fetch this README over `raw.githubusercontent.com` at run time, so the
  enforcement route was unreachable exactly where the convention binds.
  ADR 0018
  makes the plugin the encapsulation boundary for citation: name the public invocation, never a path
  into another plugin's private tree. The sentence now reads
  "Enforced by `/claude-config:audit-permission-grants`", which resolves for an installed reader and
  drops the redundant plugin restatement the slash form already carries.
- **This changelog's preamble named `permission-hygiene`, a skill that no longer exists.** That was
  the skill's name when this convention shipped in
  [#175](https://github.com/melodic-software/claude-code-plugins/pull/175); the naming-grammar batch
  in [#371](https://github.com/melodic-software/claude-code-plugins/pull/371) renamed it to
  `audit-permission-grants` and this preamble was not carried along, so it has sent readers after
  nothing since. Same failure as the citation above, reached by rot rather than by form, and fixed
  the same way. Both found by the whole-repo extract-ssot sweep's encapsulation floor.

## [1.3] - 2026-08-17

- **Refreshed the auto-mode-default citation to the page's current wording.** The block-quoted
  "Starting August 14, 2026" passage is no longer present at the cited URL; the page now states a
  version floor (v2.1.228 on macOS/Linux/WSL, v2.1.233 on native Windows) plus the surviving
  one-time switch-prompt behavior, both quoted verbatim (fetched 2026-08-17). Substance of the
  convention unchanged. Known gap, recorded for a future revision: the convention reasons only
  about *loosening* (allow rules surviving auto mode) and says nothing about *tightening*, the
  deny-rule durability across modes that the `context-budget` design now depends on
  (shipped as `plugins/context-budget/`; its topic slice pruned per topic-docs, evidence
  retrievable via PR #2932's pre-prune SHA).

## [1.2] - 2026-07-26

- **Corrected the known gap: plugin `bin/` delivery is unreliable, not absent.** 1.1 read the gap as
  categorical non-delivery on Windows / Git Bash; that came from sampling only degraded sessions. A
  local shell-snapshot survey found the delivering `export PATH=` line present in some sessions and
  missing in others on the same machine, including sessions carrying the surveyed plugin's own
  `bin/`. The section now states the per-session mechanism and cites both the local corpus (#843) and
  the upstream mechanism report. The operational guidance is unchanged and firmer: an intermittent
  capability still cannot carry a permission story, so invoke by bundled path.
- **Replaced "expect the call to reach the classifier on every invocation" with the mode-dependent
  truth.** An uncovered `bash <path> …` call is decided by the permission mode, not the allow rule: a
  prompting mode issues a per-call prompt, while auto mode routes it to the classifier, which may
  approve or deny without prompting. Helper authors are told to design for both rather than document
  a prompt that some sessions never issue.

## [1.1] - 2026-07-24

- Added a "Known gap" section reading step 1's plugin `bin/` as not delivered on Windows / Git
  Bash: the measured behavior, its harness-wide scope, the two consequences for helper authors,
  why a `~/.local/bin` shim and an `env.PATH` settings entry are not substitutes, and the one
  untested candidate (leading-wildcard rule) with the two specific unknowns that gate it.

## [1.0] - 2026-07-14

Initial published convention.

- Principle: the operative allow-rule for a guarded code-execution helper must be a narrow,
  machine-independent, bare-command rule the operator adds to user-global settings.
- Anti-pattern 1: interpreter-wildcard / blanket allow rules dropped in auto mode.
- Anti-pattern 2: hardcoded absolute machine/user paths (Bash rules match literally, no expansion).
- Anti-pattern 3: assuming a skill or plugin can self-grant an auto-mode-gated action class.
- Correct pattern: bare command on the Bash tool PATH (pre-plugin PATH shim, post-migration plugin
  `bin/`) allowed narrowly by bare name, with an operator-setup boundary note.
