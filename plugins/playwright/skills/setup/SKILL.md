---
description: "Check playwright-cli and browser prerequisites (check, read-only) or resolve findings (apply; apply install-cli runs global CLI install)."
argument-hint: "[check|apply] [install-cli]"
user-invocable: true
disable-model-invocation: true
allowed-tools:
  - "Bash(command -v playwright-cli*)"
shell: bash
---

# Setup

## Pre-computed context

`check`'s `playwright-cli` probe ran at load time. Read this row instead of re-issuing it; it shows
the tool's path when present, or `absent` when missing:

- `playwright-cli`: !`command -v playwright-cli 2>/dev/null || echo absent`

A row reading `[shell command execution disabled by policy]` carries no result: run that tool's
`command -v` probe via Bash instead.

- **Pointer**: for the placeholder a skipped load-time command leaves, fetch
  [skills § Inject dynamic context](https://code.claude.com/docs/en/skills#inject-dynamic-context)
  live.
- **As of**: 2026-11-11
- **Recheck trigger**: the placeholder text changes.

## Purpose

Thin check-centric setup per the uniform setup contract (`docs/plugin-philosophy.md`
"Setup is explicit and repeatable" in the marketplace repository): `check` inspects and
reports, `apply` resolves. This plugin reads one optional team file, `playwright.yaml` in the
repository's convention home (keys: the plugin README, "Configuration"), and this skill does not
write it. Its `userConfig` options are set through the plugin's options, not by this skill. It recommends
`@playwright/cli`'s own defaults: this skill checks the `playwright-cli` binary and a browser,
and `/playwright:demo-video` reports its own prerequisites through its launcher. `apply` is
guidance-and-verify with exactly one write path: the explicitly invoked `apply install-cli`
global npm install described below.

Action routing: no argument or `check` runs the check; `apply` runs the check first, then
offers the resolution for each finding; `apply install-cli` additionally authorizes the global
CLI install. All are non-interactive. When the action is given, run it without asking.

## `check` (read-only)

The main skill and its reference files are the single source of truth for what the CLI
requires: `${CLAUDE_PLUGIN_ROOT}/skills/playwright/SKILL.md` (the "Requires `playwright-cli`" line + quick start) and
`${CLAUDE_PLUGIN_ROOT}/skills/playwright/reference/` (`commands.md`, `windows-quirks.md`).

**Read it first.** Probe what it actually does, don't recite this file. Then read the
pre-computed `playwright-cli` row, run the remaining probes via Bash, and report a PASS/FAIL/INFO
table with one remediation line per FAIL. Do not modify anything.

1. **`playwright-cli` binary**. The pre-computed `playwright-cli` row (the binary name the skill
   drives; the npm package is `@playwright/cli`). FAIL if absent. Remediation is `apply install-cli`
   below. When present, report the version (`playwright-cli --version`).
2. **Browser availability**. The CLI needs a browser beyond its own install. Per the plugin's
   own `skills/playwright/reference/windows-quirks.md`, local sessions on Windows/macOS/Linux auto-detect system
   Chrome, while a sandboxed/cloud session must run `playwright-cli install-browser` and that
   download can be egress-blocked. INFO: state whether a system browser is resolvable on this
   host and, when it is not, surface the `playwright-cli install-browser` step and the
   sandbox-egress caveat from that reference. Do not assert a browser requirement the shipped
   docs do not; read them and report what they say.
3. **Artifact directory**. INFO: captures go to the artifact directory the main skill resolves; one
   given no path, and every trace, lands in `.playwright-cli/` relative to the working directory, so
   note whether that folder is gitignored in the current project (the skill recommends adding it).
   No write. Reporting only.

## `apply` (idempotent)

Run `check`, then for each FAIL offer the resolution. `apply install-cli` is the one write
path. State the change before running it:

- **CLI absent**. `apply install-cli` runs `npm install -g @playwright/cli`. This is a
  **global install that mutates the user's machine** (the global npm prefix), stated before it
  runs; without the `install-cli` argument, `apply` only prints this command for the user to
  run. After the install, re-run `command -v playwright-cli` and report the actual result.
  Report success only after the rerun probe passes; npm's exit code alone is not evidence.
- **browser not resolvable**. Point at `playwright-cli install-browser` per the plugin's
  reference, and note the sandbox-egress caveat when relevant. Guidance only. This skill does
  not provision browsers.
- **`.playwright-cli/` not gitignored**. Suggest adding it to the project `.gitignore`;
  guidance only, no edit.

The vendored-baseline update flow (`/playwright:playwright update`) is **not** this skill's
job. Point at it, do not wrap it. Re-running `apply` when everything already passes changes
nothing and reports "already configured".

## What this skill does not do

- Write the plugin cache, Claude Code user settings, or `pluginConfigs`. Nor project files. The
  one explicitly invoked `apply install-cli` global npm install is the only write it performs.
- Provision browsers, run E2E flows, or take screenshots. That is `/playwright:playwright`.
- Run or wrap the maintainer update flow (`/playwright:playwright update`).
