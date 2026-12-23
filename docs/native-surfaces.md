# Native surfaces registry

Generated view over the native-overlap store. The block between the markers below is rendered from
`docs/native-surfaces/records.json` by
`plugins/harness-ops/skills/audit-native-overlap/scripts/overlap.py generate` and kept in sync by CI.
**Never hand-edit it.** Verdicts, evidence, and recheck triggers are edited in the store; this
file is output.

Every verdict here was written by a person or by a session acting on the owner's recorded
direction, never by an unattended run. Rows are recorded per overlap between a native Claude Code
surface and a component in this repository, and each one carries the observable event that obliges
re-deriving it. Availability is never asserted. An observation record says what was seen, where,
and when. See [`docs/contracts/native-references/`](contracts/native-references/README.md).

<!-- BEGIN GENERATED: native-surfaces. Edit the native-overlap store, then run python3 ${CLAUDE_PLUGIN_ROOT}/skills/audit-native-overlap/scripts/overlap.py generate -->

## Summary

| Lane | Rows | Baked | Integration | Verdicts |
|---|---|---|---|---|
| Built-in CLI commands | 35 | 35 | route 4, suggest 31 | complementary 35 |
| Bundled skills | 32 | 29 | route 17, suggest 12, wrap 3 | complementary 30, defer 2 |
| Bundled workflows | 1 | 1 | route 1 | complementary 1 |
| Plugin-backed built-ins | 6 | 5 | route 5, wrap 1 | complementary 6 |
| Built-in subagents | 4 | 3 | route 4 | complementary 4 |
| Built-in tools | 14 | 14 | route 14 | complementary 14 |
| Session-provided skills (observation-only) | 1 | 0 | route 1 | defer 1 |
| First-party marketplace plugins | 13 | 9 | route 13 | complementary 13 |

## Built-in CLI commands

### `auto-mode-setup` → `harness-config:draft-auto-mode-rules`

- **Verdict:** `complementary`: The native command drafts and saves autoMode.environment entries (plus optional rule tweaks); ours interviews for full allow/deny classifier rules and prints only, never writing settings. Reserved for the person to run, so ours suggests it. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation. Keep re-confirmed 2026-12-03 by a session acting under the owner's standing direction (issue #20824): from 2.1.329 the native command may offer allow rules drawn from recent denials, and ours already routes those rules into its allow section (#18046).
- **Integration:** `suggest`
- **Native surface:** `auto-mode-setup` (built-in command; markers: hidden, gated, model-invocation-disabled)
- **Our component:** `harness-config:draft-auto-mode-rules` (skill)
- **Evidence:**
  - `auto-mode-setup` present in the v2.1.334 extraction as builtin-command
  - markers: hidden, gated, model-invocation-disabled
  - native description: Teach auto mode about your environment, plus optional rule tweaks
  - argument hint: [--request-id `<uuid>`] (--wizard posture=… scope=… depth=… --propose | --expect-sha256 `<64-hex>` --apply-file `<path>`)
  - invocation mode (v2.1.334 extraction, 2026-12-03): user-invocable only, model invocation disabled (command type `local`)
  - detect: origin discovered, score 0.6585, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-12-03): documented
  - changelog 2.1.329: `/auto-mode-setup` may offer allow rules from recent auto mode denials, each reviewed before it is saved
- **Observation:** extraction: extracted from binary v2.1.334 on 2026-12-03 (the /harness-ops:inventory --binary-only extraction of the installed native build; builtin_commands lane ok, builtin_tools and builtin_plugins lanes degraded) (2026-12-03)
- **Recheck trigger:** a Claude Code release renames or removes `/auto-mode-setup`, changes its argument contract or what it writes, changes how it draws rules from recent denials, un-hides it, or makes it model-invocable (verified 2026-12-03)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `autofix-pr` → `source-control:babysit-prs`

- **Verdict:** `complementary`: `/autofix-pr` spawns a cloud session that watches the current branch's PR and pushes fixes for CI failures and review comments; ours advances the user's open PRs as a fleet from a local session under tiered autonomy, and never resolves threads or merges at the safe tier. User-only, so ours offers `/autofix-pr` for one PR the person wants watched after the session ends. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `autofix-pr` (built-in command; markers: hidden, gated, model-invocation-disabled)
- **Our component:** `source-control:babysit-prs` (skill)
- **Evidence:**
  - `autofix-pr` present in the extraction as builtin-command
  - markers: hidden, gated, model-invocation-disabled
  - native description: Monitor and autofix any issues with the current PR
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (command type `local-jsx`)
  - detect: origin discovered, score 0.3934, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/autofix-pr`, un-hides it, changes its gating, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `autofix-pr` → `source-control:pull-request`

- **Verdict:** `complementary`: The native command runs a cloud session that monitors the current PR and autofixes it; ours monitors locally. Reserved for the person to run, so ours suggests it during monitor as an alternative or addition. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `autofix-pr` (built-in command; markers: hidden, gated, model-invocation-disabled)
- **Our component:** `source-control:pull-request` (skill)
- **Evidence:**
  - `autofix-pr` present in the extraction as builtin-command
  - markers: hidden, gated, model-invocation-disabled
  - native description: Monitor and autofix any issues with the current PR
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (command type `local-jsx`)
  - detect: origin discovered, score 0.4125, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/autofix-pr`, un-hides it, changes its gating, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `background` → `session-flow:continue-in-background`

- **Verdict:** `complementary`: The built-in command sends this session itself to the background and frees the terminal; ours starts a fresh detached session from a save-point. User-only, so ours suggests it. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `background` (built-in command; markers: gated, model-invocation-disabled)
- **Our component:** `session-flow:continue-in-background` (skill)
- **Evidence:**
  - `background` present in the extraction as builtin-command
  - markers: gated, model-invocation-disabled
  - aliases: bg
  - native description: Send this session to the background and free the terminal
  - argument hint: [prompt]
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (command type `local-jsx`)
  - detect: origin discovered, score 0.7755, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/background` or its `bg` alias, changes its gating, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `bug` → `bugs:write`

- **Verdict:** `complementary`: `/bug` sends a report about Claude Code itself, with the conversation, to Anthropic; ours writes a structured report for a defect in the user's own code and files nothing by default. When the defect is in Claude Code, ours offers `/bug`. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `bug` (built-in command; markers: model-invocation-disabled)
- **Our component:** `bugs:write` (skill)
- **Evidence:**
  - `bug` present in the extraction as builtin-command
  - markers: model-invocation-disabled
  - aliases: share
  - native description: Report a bug or share your conversation
  - argument hint: [report]
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (command type `local-jsx`)
  - detect: origin discovered, score 0.4082, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/bug` or its `share` alias, changes what it sends, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `commit-push-pr` → `source-control:commit`

- **Verdict:** `complementary`: `/commit-push-pr` commits, pushes, and opens a PR in one step; ours creates one commit under the repository's subject convention with surgical staging and never pushes. A request to commit only stays with ours. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `commit-push-pr` (built-in command; markers: none)
- **Our component:** `source-control:commit` (skill)
- **Evidence:**
  - `commit-push-pr` present in the extraction as builtin-command
  - native description: Commit, push, and open a PR
  - invocation mode (2026-09-29, Claude Code 2.1.284): model-invocable and user-invocable (command type `prompt`)
  - detect: origin discovered, score 0.4361, invocable_by model+user, recommended integration route
  - docs cross-check (commands reference, 2026-09-29): undocumented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/commit-push-pr`, changes its invocability, or the commands reference documents it (verified 2026-09-29)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `commit-push-pr` → `source-control:pull-request`

- **Verdict:** `complementary`: The built-in command commits, pushes, and opens a PR in one prompt; ours owns the whole lifecycle and this repo's PR contract. Different scope, same object. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `commit-push-pr` (built-in command; markers: none)
- **Our component:** `source-control:pull-request` (skill)
- **Evidence:**
  - `commit-push-pr` present in the extraction as builtin-command
  - native description: Commit, push, and open a PR
  - invocation mode (2026-09-29, Claude Code 2.1.284): model-invocable and user-invocable (command type `prompt`)
  - detect: origin discovered, score 0.4092, invocable_by model+user, recommended integration route
  - docs cross-check (commands reference, 2026-09-29): undocumented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/commit-push-pr`, changes its command type or invocability, or the commands reference starts documenting it (verified 2026-09-29)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `context` → `context-budget:audit`

- **Verdict:** `complementary`: The built-in command visualizes the current session's context usage as a colored grid with optimization suggestions; ours measures a fresh headless session's startup payload per item, splitting the built-in tool pools /context reports as lump sums, and ledgers before/after deltas. User-only, so ours offers it to the person for a live look at the current window. Ruled 2026-09-30 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `context` (built-in command; markers: gated, model-invocation-disabled)
- **Our component:** `context-budget:audit` (skill)
- **Evidence:**
  - `context` present in the 2.1.285 extraction as builtin-command
  - markers: gated
  - native description: Visualize current context usage as a colored grid; argument hint `[all]`
  - invocation mode (2026-09-30, Claude Code 2.1.285): user-invocable only, model invocation disabled (command type `local-jsx`)
  - detect: origin discovered, score 0.3859 from shared tokens context, usage
  - docs cross-check (commands reference, 2026-09-30): the `/context [all]` row documents the grid, optimization suggestions for context-heavy tools, memory bloat and capacity warnings, and `all` to expand the per-item breakdown
  - our Boundary: 'If /context is available in your session (gate basis: the verification record below), you can run `/context` to see what fills the current window'; the description carries no /context clause
- **Observation:** extraction: extracted from binary v2.1.285 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; builtin_commands lane integrity ok) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/context`, makes it model-invocable, or widens it to a fresh session's startup payload or a before/after comparison (verified 2026-09-30)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes

### `export` → `session-flow:clean-stop`

- **Verdict:** `complementary`: No component duplicates /export and none may invoke it: /export is a non-prompt command type the Skill tool never lists, and the command is confirmed unavailable headless. clean-stop, handoff (prompt-only path), and retro instead suggest that the user run it at session-end moments, because transcripts are retention-swept and the conversation otherwise has no durable artifact. The native surface does the exporting; the skills only name the moment and a destination convention (`<memory_dir>/exports/`). Verdict recorded per the user-approved export-session-flow Brief (PR #3355).
- **Integration:** `suggest`
- **Native surface:** `export` (built-in command; markers: model-invocation-disabled)
- **Our component:** `session-flow:clean-stop` (skill)
- **Evidence:**
  - probed on the live v2.1.241 binary 2026-08-24: `claude --bare -p "/export <path>"` returned `/export isn't available in this environment.` and wrote no file, so the command is an interactive-terminal surface
  - documented at code.claude.com/docs/en/commands.md: /export renders the current conversation as plain text to clipboard or a file (optional filename argument), no format or redaction flags
  - output written to user paths sits outside the cleanupPeriodDays retention sweep (path-scoped to ~/.claude), which is the durability property the suggestions exist for
  - suggestion sites: plugins/session-flow/skills/clean-stop/SKILL.md (durability sweep), handoff/SKILL.md (prompt-only close), retro/SKILL.md (post-chain-coverage offer); all body text, presence-gated with the canonical token, none baked into a description or Boundary section
  - invocation mode (2026-09-11, Claude Code 2.1.263): local-jsx command type, not a prompt, so the Skill tool never lists /export
- **Observation:** live-roster: probed on the live v2.1.241 binary in a Linux container (headless form unavailable; interactive form documented but not observed here); one environment, one day (2026-08-24)
- **Recheck trigger:** a Claude Code release note or docs change adds an /export format/redaction flag, a headless or programmatic form, or an official conversation-sharing surface; any of these reopens whether suggestion-only is still the right integration shape (verified 2026-08-24)
- **Baked:** description phrase no · Boundary section no · Native step no · suggest sentence yes

### `export` → `session-flow:handoff`

- **Verdict:** `complementary`: No component duplicates /export and none may invoke it: /export is a non-prompt command type the Skill tool never lists, and the command is confirmed unavailable headless. clean-stop, handoff (prompt-only path), and retro instead suggest that the user run it at session-end moments, because transcripts are retention-swept and the conversation otherwise has no durable artifact. The native surface does the exporting; the skills only name the moment and a destination convention (`<memory_dir>/exports/`). Verdict recorded per the user-approved export-session-flow Brief (PR #3355).
- **Integration:** `suggest`
- **Native surface:** `export` (built-in command; markers: model-invocation-disabled)
- **Our component:** `session-flow:handoff` (skill)
- **Evidence:**
  - probed on the live v2.1.241 binary 2026-08-24: `claude --bare -p "/export <path>"` returned `/export isn't available in this environment.` and wrote no file, so the command is an interactive-terminal surface
  - documented at code.claude.com/docs/en/commands.md: /export renders the current conversation as plain text to clipboard or a file (optional filename argument), no format or redaction flags
  - output written to user paths sits outside the cleanupPeriodDays retention sweep (path-scoped to ~/.claude), which is the durability property the suggestions exist for
  - suggestion sites: plugins/session-flow/skills/clean-stop/SKILL.md (durability sweep), handoff/SKILL.md (prompt-only close), retro/SKILL.md (post-chain-coverage offer); all body text, presence-gated with the canonical token, none baked into a description or Boundary section
  - suggest site: plugins/session-flow/skills/handoff/SKILL.md
  - invocation mode (2026-09-11, Claude Code 2.1.263): local-jsx command type, not a prompt, so the Skill tool never lists /export
- **Observation:** live-roster: probed on the live v2.1.241 binary in a Linux container (headless form unavailable; interactive form documented but not observed here); one environment, one day (2026-08-24)
- **Recheck trigger:** a Claude Code release note or docs change adds an /export format/redaction flag, a headless or programmatic form, or an official conversation-sharing surface; any of these reopens whether suggestion-only is still the right integration shape (verified 2026-08-24)
- **Baked:** description phrase no · Boundary section no · Native step no · suggest sentence yes

### `export` → `session-flow:retro`

- **Verdict:** `complementary`: No component duplicates /export and none may invoke it: /export is a non-prompt command type the Skill tool never lists, and the command is confirmed unavailable headless. clean-stop, handoff (prompt-only path), and retro instead suggest that the user run it at session-end moments, because transcripts are retention-swept and the conversation otherwise has no durable artifact. The native surface does the exporting; the skills only name the moment and a destination convention (`<memory_dir>/exports/`). Verdict recorded per the user-approved export-session-flow Brief (PR #3355).
- **Integration:** `suggest`
- **Native surface:** `export` (built-in command; markers: model-invocation-disabled)
- **Our component:** `session-flow:retro` (skill)
- **Evidence:**
  - probed on the live v2.1.241 binary 2026-08-24: `claude --bare -p "/export <path>"` returned `/export isn't available in this environment.` and wrote no file, so the command is an interactive-terminal surface
  - documented at code.claude.com/docs/en/commands.md: /export renders the current conversation as plain text to clipboard or a file (optional filename argument), no format or redaction flags
  - output written to user paths sits outside the cleanupPeriodDays retention sweep (path-scoped to ~/.claude), which is the durability property the suggestions exist for
  - suggestion sites: plugins/session-flow/skills/clean-stop/SKILL.md (durability sweep), handoff/SKILL.md (prompt-only close), retro/SKILL.md (post-chain-coverage offer); all body text, presence-gated with the canonical token, none baked into a description or Boundary section
  - suggest site: plugins/session-flow/skills/retro/SKILL.md
  - invocation mode (2026-09-11, Claude Code 2.1.263): local-jsx command type, not a prompt, so the Skill tool never lists /export
- **Observation:** live-roster: probed on the live v2.1.241 binary in a Linux container (headless form unavailable; interactive form documented but not observed here); one environment, one day (2026-08-24)
- **Recheck trigger:** a Claude Code release note or docs change adds an /export format/redaction flag, a headless or programmatic form, or an official conversation-sharing surface; any of these reopens whether suggestion-only is still the right integration shape (verified 2026-08-24)
- **Baked:** description phrase no · Boundary section no · Native step no · suggest sentence yes

### `fork` → `session-flow:continue-in-background`

- **Verdict:** `complementary`: The built-in command spawns a background agent that inherits the full conversation; ours hands off through a durable save-point and a detached session. User-only, so ours suggests it. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `fork` (built-in command; markers: gated, model-invocation-disabled)
- **Our component:** `session-flow:continue-in-background` (skill)
- **Evidence:**
  - `fork` present in the extraction as builtin-command
  - markers: gated, model-invocation-disabled
  - native description: Spawn a background agent that inherits the full conversation
  - argument hint: `<directive>`
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (command type `local-jsx`)
  - detect: origin seeded, score 0.0611, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/fork` (the changelog records a 2.1.77 rename to `/branch` that the 2.1.284 registration does not show), changes its gating, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `goal` → `planning:draft-goal-condition`

- **Verdict:** `complementary`: Ours drafts the completion condition the native command runs; the person sets it with `/goal`. User-only, so ours suggests it. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `goal` (built-in command; markers: model-invocation-disabled)
- **Our component:** `planning:draft-goal-condition` (skill)
- **Evidence:**
  - `goal` present in the extraction as builtin-command
  - markers: model-invocation-disabled
  - native description: Set a goal Claude checks before stopping
  - argument hint: [`<condition>` | clear]
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (command type `local-jsx`)
  - detect: origin discovered, score 0.8063, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/goal`, changes its condition contract or length limit, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `heapdump` → `harness-ops:audit-performance`

- **Verdict:** `complementary`: The built-in command writes a heap snapshot and a memory breakdown of the running Claude Code process; ours captures host and install state around slowness and never reads process memory. audit-performance offers /heapdump for a high-memory case and asks only for the -diagnostics.json file: the .heapsnapshot holds the conversation and credentials, so it is never requested or handed to /debugging:analyze-profile without the person's informed choice. Ruled 2026-12-02 by owner direction ('go with recommendations') on native-surface review row C24.
- **Integration:** `suggest`
- **Native surface:** `heapdump` (built-in command; markers: model-invocation-disabled)
- **Our component:** `harness-ops:audit-performance` (skill)
- **Evidence:**
  - `heapdump` present in the 2.1.333 extraction's builtin_commands lane: type local (invocation mode: a local command, not a prompt), user_invocable true, model_invocable false, gated false, hidden true
  - native description: Dump the JS heap to the Desktop; on Linux with no Desktop folder, the home directory
  - docs cross-check (commands reference, 2026-12-01): documented; the troubleshooting page's high CPU or memory usage section says the .heapsnapshot contains every string in the process, including the conversation and credentials, and to share only the -diagnostics.json file (read 2026-12-02)
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction of the installed native build used by the native-surface review), with its docs cross-check (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes `/heapdump`, makes it model-invocable, or changes which file it writes is safe to share (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `init` → `docs-hygiene:write-for-agents`

- **Verdict:** `complementary`: `/init` generates a starter CLAUDE.md from the codebase; ours writes and trims agent-consumed markdown and does not generate a starter file. A repository with no CLAUDE.md or AGENTS.md, or a from-scratch CLAUDE.md request, goes to `/init` first and this skill trims the result; every other write stays with ours. Ruled 2026-12-01 by the owner's direction ("go with recommendations") on the native-surface review rows D1 and D13.
- **Integration:** `route`
- **Native surface:** `init` (built-in command; markers: none)
- **Our component:** `docs-hygiene:write-for-agents` (skill)
- **Evidence:**
  - `init` present in the extraction as builtin-command
  - native description: Initialize a new CLAUDE.md file with codebase documentation
  - invocation mode (2026-12-01, Claude Code 2.1.333): model-invocable and user-invocable (command type `prompt`), not gated, not hidden
  - our description (abridged): Write or trim agent-consumed markdown (CLAUDE.md, AGENTS.md sections, rules, agent references); model-invocable
  - docs cross-check (commands reference, All commands, 2026-12-01): `/init` row present
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction behind the native-surface review; advisories note 2.1.333 differs from the last validated build, so counts are believed, not verified) (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes `/init`, changes its invocability, or widens it to trim or audit existing instruction files (verified 2026-12-01)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `insights` → `session-flow:audit-sessions`

- **Verdict:** `complementary`: The built-in command generates an HTML report across recent sessions; ours keeps a durable store of every session on the machine, flags sessions over measured thresholds and routes each finding to a skill. User-only, so ours suggests it. Ruled 2026-10-02 by the user at plan approval.
- **Integration:** `suggest`
- **Native surface:** `insights` (built-in command; markers: model-invocation-disabled)
- **Our component:** `session-flow:audit-sessions` (skill)
- **Evidence:**
  - `insights` present in the extraction as builtin-command
  - markers: model-invocation-disabled
  - native description: Generate a report analyzing your Claude Code sessions
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (command type `prompt`)
  - detect: human-added pair
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/insights`, changes its report scope, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `insights` → `session-flow:retro`

- **Verdict:** `complementary`: The built-in command generates a report analyzing the person's Claude Code sessions; ours runs a structured retrospective of one session and codifies learnings durably. User-only, so ours suggests it. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `insights` (built-in command; markers: model-invocation-disabled)
- **Our component:** `session-flow:retro` (skill)
- **Evidence:**
  - `insights` present in the extraction as builtin-command
  - markers: model-invocation-disabled
  - native description: Generate a report analyzing your Claude Code sessions
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (command type `prompt`)
  - detect: human-added pair, not emitted at threshold 0.30 / top-k 3 (discovery score 0.0105)
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/insights`, changes its report scope, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `install-github-app` → `github:advise`

- **Verdict:** `complementary`: `/install-github-app` installs the Claude GitHub App for one repository and optionally sets up its Actions workflow and secrets; ours is read-only guidance across the GitHub settings plane. When the ask is setting up Claude in GitHub Actions, ours offers `/install-github-app`. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `install-github-app` (built-in command; markers: gated, model-invocation-disabled)
- **Our component:** `github:advise` (skill)
- **Evidence:**
  - `install-github-app` present in the extraction as builtin-command
  - markers: gated, model-invocation-disabled
  - native description: Set up Claude GitHub Actions for a repository
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (command type `local-jsx`)
  - detect: origin discovered, score 0.3046, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/install-github-app`, ungates it, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `memory` → `harness-memory:stateless`

- **Verdict:** `complementary`: `/memory` is the interactive dialog to edit CLAUDE.md files, turn auto memory on or off, and view its entries; ours reports auto-memory state across every scope and disables or purges it persistently through settings. Ours offers `/memory` for an interactive toggle or a look at the entries. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `memory` (built-in command; markers: model-invocation-disabled)
- **Our component:** `harness-memory:stateless` (skill)
- **Evidence:**
  - `memory` present in the extraction as builtin-command
  - markers: model-invocation-disabled
  - native description: Edit CLAUDE.md files and memory settings
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (command type `local-jsx`)
  - detect: origin discovered, score 0.5276, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/memory`, drops its auto-memory toggle, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `output-style` → `adhd:shape`

- **Verdict:** `complementary`: `/output-style` switches the response style and saves the choice in settings, so a terse built-in style such as Concise stays on across sessions; ours is a per-session posture with ADHD-specific rules (numbered steps, restated state, capped lists, concrete sizing) no built-in style carries. User-only, so ours suggests it for a standing terse baseline. Ruled 2026-12-02 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `output-style` (built-in command; markers: hidden, gated, model-invocation-disabled)
- **Our component:** `adhd:shape` (skill)
- **Evidence:**
  - `output-style` present in the extraction as builtin-command
  - markers: hidden, gated, model-invocation-disabled
  - native description: List output styles or switch to one
  - argument hint: [style]
  - invocation mode (2026-11-30, Claude Code 2.1.333): user-invocable only, model invocation disabled (command type `local`)
  - detect: no candidate for this pair; paired by the 2026-11-30 native-surface review, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-11-30): documented, example `/output-style concise`
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-11-30 (the /harness-ops:inventory extraction of the installed native build; the builtin_commands lane ok, other lanes degraded) (2026-11-30)
- **Recheck trigger:** a Claude Code release renames or removes `/output-style`, drops or renames the Concise style, stops saving the choice in settings, or makes it model-invocable (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `output-style` → `writing:be-concise`

- **Verdict:** `complementary`: `/output-style` switches the session's output style and saves the choice, so its built-in Concise style is a standing terse baseline for replies; ours sets a one-session posture over all reader-facing prose, not only replies, and reshapes a target with a meaning guard. After a bare call ours offers `/output-style`, leaving the style to the person. Ruled 2026-11-30 by operator direction on the orchestrator's recommendation (native-surface review row C31).
- **Integration:** `suggest`
- **Native surface:** `output-style` (built-in command; markers: hidden, gated, model-invocation-disabled)
- **Our component:** `writing:be-concise` (skill)
- **Evidence:**
  - `output-style` present in the extraction as builtin-command
  - markers: hidden, gated, model-invocation-disabled
  - native description: List output styles or switch to one
  - invocation mode (2026-11-30, Claude Code 2.1.333): user-invocable only, model invocation disabled (command type `local`)
  - review rating (native-surface review, 2026-11-30): relation adjacent, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference and output styles page, 2026-11-30): documented, built-in Concise style named
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-11-30 (the /harness-ops:inventory extraction of the installed native build; its integrity advisory says counts are believed, not verified, since 2.1.333 differs from the last validated build 2.1.318) (2026-11-30)
- **Recheck trigger:** a Claude Code release renames or removes `/output-style` or its Concise style, un-hides it, changes its gating, or makes it model-invocable (verified 2026-11-30)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `pause-memory` → `harness-memory:stateless`

- **Verdict:** `complementary`: `/pause-memory` pauses auto memory for the current session only; ours inspects auto memory across scopes, disables it durably, and purges the store. User-only (hidden, gated), so ours offers `/pause-memory` to the person for a one-session pause. Ruled 2026-12-02 by owner direction (native-surface review U15, row C32).
- **Integration:** `suggest`
- **Native surface:** `pause-memory` (built-in command; markers: hidden, gated, model-invocation-disabled)
- **Our component:** `harness-memory:stateless` (skill)
- **Evidence:**
  - `pause-memory` present in the extraction as builtin-command
  - markers: hidden, gated, model-invocation-disabled
  - aliases: memory-pause, toggle-memory
  - native description: Pause automemory for this session
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (command type `local`)
  - detect: human-added pair, not emitted at threshold 0.30 / top-k 3 (discovery score 0.1724)
  - docs cross-check (commands reference, 2026-09-29): undocumented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release un-hides or ungates `/pause-memory` (aliases `memory-pause`, `toggle-memory`), or the commands reference documents it (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes

### `permissions` → `harness-config:audit-permission-grants`

- **Verdict:** `complementary`: `/permissions` views and edits allow, ask, and deny rules interactively; ours audits grants for portability and auto mode durability and writes nothing. When a finding calls for changing a rule, ours offers `/permissions`. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `permissions` (built-in command; markers: model-invocation-disabled)
- **Our component:** `harness-config:audit-permission-grants` (skill)
- **Evidence:**
  - `permissions` present in the extraction as builtin-command
  - markers: model-invocation-disabled
  - aliases: allowed-tools
  - native description: Manage allow and deny tool permission rules
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (command type `local-jsx`)
  - detect: origin discovered, score 0.8541, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames `/permissions`, changes its `allowed-tools` alias, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `permissions` → `harness-config:audit-permission-state`

- **Verdict:** `complementary`: The built-in command is the interactive viewer and editor for allow and deny rules (with recent denials and an auto mode tab); ours merges every settings scope into the effective set with sources, report-only. User-only, so ours suggests it. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `permissions` (built-in command; markers: model-invocation-disabled)
- **Our component:** `harness-config:audit-permission-state` (skill)
- **Evidence:**
  - `permissions` present in the extraction as builtin-command
  - markers: model-invocation-disabled
  - aliases: allowed-tools
  - native description: Manage allow and deny tool permission rules
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (command type `local-jsx`)
  - detect: origin discovered, score 0.8253, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/permissions` or its `allowed-tools` alias, changes its tabs, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `plan` → `planning:plan`

- **Verdict:** `complementary`: The built-in command enters plan mode or shows the session plan; ours produces a persisted plan with test strategy, blast radius, and an approval gate. User-only, so ours suggests it. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `plan` (built-in command; markers: model-invocation-disabled)
- **Our component:** `planning:plan` (skill)
- **Evidence:**
  - `plan` present in the extraction as builtin-command
  - markers: model-invocation-disabled
  - native description (binary 2.1.337, 2026-12-05): Turn on plan mode or view the plan
  - argument hint (binary 2.1.337): [`open|<description>`]
  - docs cross-check (commands reference, 2026-12-05): documents only the /plan [description] form
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (command type `local-jsx`)
  - detect: origin discovered, score 0.6733, invocable_by user-only, recommended integration suggest
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/plan`, changes what it persists, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `plugin eval` → `evals:plugin-eval`

- **Verdict:** `complementary`: The CLI runs and scores: `claude plugin eval <target>` loads the plugin, runs every case in a with-plugin arm and a no-plugin baseline arm, grades each run, and reports WITH, W/OUT, and the delta. evals:plugin-eval is the guided practice around that command, which the CLI does not ship: a preflight that reports the CLI version against the floor, whether a sandbox backend exists on this machine, and the target type (plugin, wrapped skill, wrapped agent, hooks as advisory; CLAUDE.md and rules refused because the run strips them by design); static validation of the case files with no model call; a cost estimate from cases x runs x arms and a ceiling from plugin user config passed as --max-cost-usd; and a delta-first reading with the iteration loop. Neither replaces the other: the skill never grades, and the command never preflights, prices, or reads. The skill's Boundary section names the command; no listing phrase is baked, because the native-references gate token is a condition on the model's skill listing, and a CLI subcommand never enters that listing, so the skill gates on the CLI itself (preflight's version floor) instead. The gated marker rests on two switches: below the floor the binary prints an early-access refusal, and a server-side switch prints an unavailable refusal that nothing local restores.
- **Integration:** `route`
- **Native surface:** `plugin eval` (built-in command; markers: gated)
- **Our component:** `evals:plugin-eval` (skill)
- **Evidence:**
  - `claude plugin eval --help` at 2.1.269 (read 2026-09-11): 'Run eval cases (`<eval dir>/**/case.yaml` or prompt.md + graders/*.md; the eval dir is evals/ unless --eval-dir or the manifest says otherwise) against a plugin and report scored results. Target is a path, a plugin name, or a plugin@marketplace id: installed and skills-dir plugins both resolve (and add a no-plugin baseline arm)'; `--ablation` defaults to with-without whenever a plugin resolves and reports the score delta, and under it graders marked with-only, including `tool_used: Skill`, are a plugin-fired indicator rather than part of the score
  - the same help text: `--max-cost-usd` is an optional hard ceiling checked before each run launches (exit 2 with partial results when hit; paid graders skipped on the breaching run while free graders still score it); `--trust-plugin` answers the first-run trust prompt for CI; `--threshold` defaults to 1.0; `--allow-tools` is the operator grant for Bash, Write, Edit, WebFetch, and mcp__*; `init` takes only --bare, --eval-dir, and -i
  - https://code.claude.com/docs/en/plugin-evals.md (the raw variant; read 2026-09-11) documents the same flag set, the case layout, the exit codes 0/1/2/130/143, and the aggregate-result.json fields; the raw page matched `--help` exactly where a summarizer over the rendered page had fabricated a flag table
  - gate basis: the command shipped in Claude Code 2.1.269 (anthropics/claude-code, 2026-09-11); below that floor the binary prints `plugin eval is currently in early access`, and a server-side switch prints `plugin eval is currently unavailable`, which no local setting restores
  - the docs page: the run strips user settings, hooks, CLAUDE.md, MCP servers, other plugins, memory, and skills, so a rules or CLAUDE.md target has nothing to measure; native Windows has no sandbox backend, so a case granting Bash, Write, or Edit is refused rather than run unconfined, with WSL2 named for Windows and bubblewrap plus socat for Linux
  - the docs page: the case format (`prompt.md` plus `graders/*.md`, or `case.yaml` with `schema_version: "1.1"`) is not the skill-creator `evals/evals.json` format; new cases here use the suite format, checked by `evals:validate`, and `skill-quality:check validate-evals` checks only the legacy per-skill files until they are converted
  - our planned description: preflight, validate without spending, price, and read the delta for a `claude plugin eval` run; the CLI runs and scores, this skill guides the practice around it (shipped as `plugins/evals/skills/plugin-eval` in melodic-software/claude-code-plugins#4154)
  - `plugin eval` is absent from the 2.1.232 and 2.1.251 extractions; absence from an extraction is a statement about the extraction, and the command postdates both
  - `claude plugin eval --help` at 2.1.333 (read 2026-12-01): the subcommand is present; since 2.1.269 it gained --concurrency, --disallow-tools, --mocks, --allow-real-servers, --judge-model, --report, --publish-report and --no-publish, and still has no preflight, validate-only, dry-run or cost-estimate mode, so the verdict holds
- **Observation:** extraction: `claude plugin eval --help` from the installed CLI at 2.1.333, read live on 2026-12-01; a targeted observation of one subcommand's help text, not a re-extraction of the binary's roster (2026-12-01)
- **Recheck trigger:** a Claude Code release after 2.1.333 changes the plugin eval flag set, the case schema version, the exit codes, the ablation exclusion rule for with-only and `tool_used: Skill` graders, the early-access or unavailable gate strings, or the sandbox backend list; or the command or its docs page gains a preflight, validate-only, dry-run, or cost-estimate mode that makes any part of evals:plugin-eval redundant (verified 2026-12-01)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `recap` → `session-flow:orient`

- **Verdict:** `complementary`: The built-in command generates a one-line recap of the current session; ours orients from durable state (ledgers, handoffs, PRs, work items, git) the recap never sees. User-only, so ours suggests it. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `recap` (built-in command; markers: model-invocation-disabled)
- **Our component:** `session-flow:orient` (skill)
- **Evidence:**
  - `recap` present in the extraction as builtin-command
  - markers: model-invocation-disabled
  - native description: Generate a one-line session recap now
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (command type `local`)
  - detect: origin seeded, score 0.1948, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/recap`, widens it beyond the current session, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `release-notes` → `harness-ops:changelog`

- **Verdict:** `complementary`: The built-in command shows Claude Code release notes in the session and is user-invocable only; ours reads the changelog into a file and adds what the command lacks: a range, a repository impact report (diff, status) and integration (apply). changelog's fetch ends by offering /release-notes to a person who only wants to read the notes. Ruled 2026-12-02 by owner direction ('go with recommendations') on native-surface review row C6.
- **Integration:** `suggest`
- **Native surface:** `release-notes` (built-in command; markers: model-invocation-disabled)
- **Our component:** `harness-ops:changelog` (skill)
- **Evidence:**
  - `release-notes` present in the 2.1.333 extraction's builtin_commands lane: type local-jsx, user_invocable true, model_invocable false, gated false, hidden false
  - native description: View release notes
  - docs cross-check (commands reference, 2026-12-01): documented
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction of the installed native build used by the native-surface review), with its docs cross-check (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes `/release-notes`, makes it model-invocable, or gives it a release range or a repository impact report (verified 2026-12-01)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `skill-doctor` → `context-budget:audit`

- **Verdict:** `complementary`: The two meet only on skills. We send the choice of which skills to turn off to the built-in command, which the person runs; context-budget:audit measures a fresh headless session's startup payload per item, splits the built-in tool pools, and ledgers what each toggle measurably saved. User-only, so ours offers it to the person. Human-added pair: discovery scored it under the 0.30 floor. Ruled 2026-10-02 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `skill-doctor` (built-in command; markers: gated, model-invocation-disabled)
- **Our component:** `context-budget:audit` (skill)
- **Evidence:**
  - `skill-doctor` present in the 2.1.285 extraction as builtin-command (source builtin)
  - invocation mode (2026-10-02, Claude Code 2.1.285): user-invocable only, model invocation disabled (command type `local-jsx`)
  - markers: model-invocation-disabled from the extraction; gated from the docs pointers below, since the extraction sets no gated flag (the same basis as the sibling harness-ops:audit-skill-visibility row), so `native.docs_markers` lists gated and the changelog's native-drift pass does not compare it
  - 2.1.296 recheck (2026-10-25, item #6885): the 2.1.265..2.1.296 changelog apply's native-drift pass extracted skill-doctor with model-invocation-disabled and no gated flag; the docs pointers below, reread, still state the same version and feature-flag gate, so gated stands
  - detect: origin discovered only at threshold 0.01, score 0.0729 from shared tokens cost, context; not emitted at the default 0.30
  - docs pointers (read 2026-10-25, not restated here): https://code.claude.com/docs/en/skills#find-unused-skills and the /skill-doctor and /doctor rows on https://code.claude.com/docs/en/commands
  - our route-out sends skill pruning to /skill-doctor and unused MCP servers and plugins to /doctor; our Boundary: 'If /skill-doctor is available in your session (gate basis: the records linked below), you can run `/skill-doctor` to choose which skills to turn off'; the description carries no /skill-doctor clause
- **Observation:** extraction: extracted from binary v2.1.285 on 2026-10-02 (the /harness-ops:inventory --binary-only extraction of the installed native build; every lane ok, overall degraded only because 2.1.285 differs from the validated 2.1.287, so counts are floors) (2026-10-02)
- **Recheck trigger:** a Claude Code release or docs change removes or renames /skill-doctor, folds it into /doctor, makes it model-invocable, changes its version or feature-flag gate, or widens it to startup measurement or a before/after comparison (verified 2026-10-25)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `skill-doctor` → `harness-ops:audit-skill-visibility`

- **Verdict:** `complementary`: The sibling doctor row's split, narrowed to the surface that now owns the question. Built-in /skill-doctor is a one-shot report of what each loaded skill costs in context and how often it is used, so unused ones can be turned off. audit-skill-visibility answers why a skill is unseen: it reconciles three usage sources (native ~/.claude.json counters, its own JSONL store, OTEL) under a max-across-sources rule, computes an observed horizon and withholds every verdict the span cannot support, diagnoses reachability causes, and analyses listing-budget starvation. It disables nothing by contract. This row is separate from the doctor row rather than folded into it because the two surfaces carry different gates: /doctor answers to DISABLE_DOCTOR_COMMAND, /skill-doctor to a minimum version and to feature-flag fetching, so a session can resolve either, both, or neither, and each routing line needs its own presence gate.
- **Integration:** `suggest`
- **Native surface:** `skill-doctor` (built-in command; markers: gated, model-invocation-disabled)
- **Our component:** `harness-ops:audit-skill-visibility` (skill)
- **Evidence:**
  - upstream commit d7dbd9a09f59775726ed14bbea8fc9dfdff62f7b in anthropics/claude-code (2026-09-04) added the `## 2.1.261` CHANGELOG heading and, under it, `Added /skill-doctor to show which loaded skills go unused and what they cost in context, so you can prune them`; read from the commit diff, not from the rendered changelog page
  - https://code.claude.com/docs/en/commands.md carries a /skill-doctor row in the all-commands table, and that row does NOT carry the bold `[Skill](/docs/en/skills#bundled-skills).` prefix the same table puts on /doctor, /run, /run-skill-generator and /simplify; that prefix is how the table marks a bundled skill, so this row is classed builtin-command rather than bundled-skill (read 2026-09-07)
  - the same table row and https://code.claude.com/docs/en/skills.md ('Find unused skills') both state that /skill-doctor requires Claude Code v2.1.252 or later and is unavailable in sessions that skip feature-flag fetching, and the skills page adds that it answers `Skill usage reports are not available on this connection.` over Remote Control; that is the gate this row records, and it is not doctor's
  - the version the surface was announced in and the version it is documented to require disagree upstream: the CHANGELOG lands it at 2.1.261 while commands.md and skills.md say v2.1.252 or later, so no shipped routing line in this repository states a version for it (read 2026-09-07)
  - our description: audit which skills the model can see, which are starved or dropped, and whether the skill listing is over budget; when built-in skill-doctor resolves in this session, prefer it for cost, and this skill for unseen skills
  - our description's routing clause names skill-doctor behind its own `resolves in this session` gate and names no /doctor; the SKILL.md `What this skill does not do` table names /skill-doctor and the bundled /doctor skill, each behind its own resolves gate
  - invocation mode (2026-09-11, Claude Code 2.1.263): local-jsx command type, not a prompt, so the Skill tool never lists it; the native report excludes bundled skills
- **Observation:** upstream-source: d7dbd9a09f59775726ed14bbea8fc9dfdff62f7b, the anthropics/claude-code commit that added the 2.1.261 CHANGELOG entry naming /skill-doctor, plus the commands.md and skills.md pages read the same day. Not an extraction and not a live roster: this container runs 2.1.258, below the release that announced the surface, so nothing here observed the command itself. (2026-09-07)
- **Recheck trigger:** a Claude Code release note or docs change removes /skill-doctor, folds its report back into /doctor, gives its all-commands row the bundled-skill marker (which moves this row to the bundled-skill lane and changes which switch disables it), changes its version or feature-flag gate, or gives it a multi-source reconciliation or observation-horizon discipline of its own (verified 2026-09-07)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `status` → `harness-config:audit-permission-state`

- **Verdict:** `complementary`: From 2.1.327 the built-in command lists ignored permission settings in a live session; ours merges every settings scope off a live session and its `inert` record names the rule that outranked each beaten entry, with evidence, report-only. /status lists; ours explains. User-only, so ours names it and never runs it. Ruled 2026-12-03 keep by a session acting under the owner's standing direction (issue #20824), not an owner quote.
- **Integration:** `suggest`
- **Native surface:** `status` (built-in command; markers: model-invocation-disabled)
- **Our component:** `harness-config:audit-permission-state` (skill)
- **Evidence:**
  - `status` present in the v2.1.334 extraction as builtin-command
  - markers: model-invocation-disabled
  - native description: Show version, account, model, MCP servers, and setup warnings
  - invocation mode (v2.1.334 extraction, 2026-12-03): user-invocable only, model invocation disabled (command type `local-jsx`)
  - origin: human-added from the 2.1.327 release-lane nomination 327-004 (#16982); detect does not propose the pair
  - changelog 2.1.327: `/status` lists broken agent, skill, command and output style files and ignored permission settings, among others
  - docs cross-check (commands reference, 2026-12-03): documented
- **Observation:** extraction: extracted from binary v2.1.334 on 2026-12-03 (the /harness-ops:inventory --binary-only extraction of the installed native build; builtin_commands lane ok, builtin_tools and builtin_plugins lanes degraded) (2026-12-03)
- **Recheck trigger:** a Claude Code release renames or removes `/status`, makes it model-invocable, or makes its ignored-settings list name which rule outranked each ignored entry (verified 2026-12-03)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `status` → `plugin-quality:audit`

- **Verdict:** `complementary`: From 2.1.327 the built-in command lists broken agent, skill, command and output-style files in a live session; ours audits a component after use with evidence and a remediation per finding and hands them to its maintainers as a work item. /status lists; ours diagnoses and proposes the fix. User-only, so ours names it and never runs it. Ruled 2026-12-03 keep by a session acting under the owner's standing direction (issue #20824), not an owner quote.
- **Integration:** `suggest`
- **Native surface:** `status` (built-in command; markers: model-invocation-disabled)
- **Our component:** `plugin-quality:audit` (skill)
- **Evidence:**
  - `status` present in the v2.1.334 extraction as builtin-command
  - markers: model-invocation-disabled
  - native description: Show version, account, model, MCP servers, and setup warnings
  - invocation mode (v2.1.334 extraction, 2026-12-03): user-invocable only, model invocation disabled (command type `local-jsx`)
  - origin: human-added from the 2.1.327 release-lane nomination 327-004 (#16982); detect does not propose the pair
  - changelog 2.1.327: `/status` lists broken agent, skill, command and output style files and ignored permission settings, among others
  - docs cross-check (commands reference, 2026-12-03): documented
- **Observation:** extraction: extracted from binary v2.1.334 on 2026-12-03 (the /harness-ops:inventory --binary-only extraction of the installed native build; builtin_commands lane ok, builtin_tools and builtin_plugins lanes degraded) (2026-12-03)
- **Recheck trigger:** a Claude Code release renames or removes `/status`, makes it model-invocable, or adds a cause or fix to its broken-file list (verified 2026-12-03)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `subtask` → `session-flow:continue-in-background`

- **Verdict:** `complementary`: The built-in command sends a subagent off with the full context and returns its result here; ours writes a save-point and launches a detached background session seeded with a resume prompt. User-only, so ours suggests it. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `subtask` (built-in command; markers: gated, model-invocation-disabled)
- **Our component:** `session-flow:continue-in-background` (skill)
- **Evidence:**
  - `subtask` present in the extraction as builtin-command
  - markers: gated, model-invocation-disabled
  - native description: Send a subagent off with your full context; its result comes back here
  - argument hint: `<task>`
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (command type `local-jsx`)
  - detect: origin seeded, score 0.0771, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes `/subtask`, changes its gating, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `ultrareview` → `review:council`

- **Verdict:** `complementary`: The council is a local multi-model panel over the change with optional fix rounds; ultrareview is a deeper multi-agent bug review in a cloud session that only the person starts and that draws on the plan's limited ultra runs. Neither replaces the other, so an attended council run ends by suggesting `/code-review ultra` for a deep cloud bug review of the branch, and an unattended run withholds it. Ruled 2026-12-02 by owner direction (native-surface review U15, row C9).
- **Integration:** `suggest`
- **Native surface:** `ultrareview` (built-in command; markers: gated, model-invocation-disabled)
- **Our component:** `review:council` (skill)
- **Evidence:**
  - `ultrareview` present in the extraction as builtin-command (gated, not hidden)
  - invocation mode (2026-12-01, Claude Code 2.1.333): user-invocable only, model invocation disabled (command type `local-jsx`)
  - docs: the command is `/code-review ultra` and `/ultrareview` is an alias; Claude does not start an ultrareview on its own (ultrareview#run-ultrareview-from-the-cli, read 2026-12-02)
  - docs: the plan includes a limited allotment of ultra runs (ultrareview#pricing-and-free-runs, read 2026-12-02); owner, 2026-12-02: extra usage is off on the account, so a run past the allotment fails rather than bills
  - the bundled code-review skill's description reserves the ultra level for an explicit request; owner rule: ultra is run by hand only, within free runs, never routine or unattended (REPORT.md row C9 of the native-surface review)
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction of the installed native build; integrity degraded: the builtin_plugins lane is a floor, builtin_commands and builtin_tools ok) (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes `/ultrareview` or the `ultra` level of `/code-review`, makes it model-invocable, or the pricing section changes the plan's ultra-run allotment (verified 2026-12-01)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `ultrareview` → `review:quality-gate`

- **Verdict:** `complementary`: quality-gate's `pr` mode is a single standards-grounded lens over the pull request; ultrareview is a deeper multi-agent bug review in a cloud session that only the person starts and that draws on the plan's limited ultra runs. An attended `pr` run ends by suggesting `/code-review ultra`; an unattended run withholds it, and the gate never starts it. Ruled 2026-12-02 by owner direction (native-surface review U15, row C9).
- **Integration:** `suggest`
- **Native surface:** `ultrareview` (built-in command; markers: gated, model-invocation-disabled)
- **Our component:** `review:quality-gate` (skill)
- **Evidence:**
  - `ultrareview` present in the extraction as builtin-command (gated, not hidden)
  - invocation mode (2026-12-01, Claude Code 2.1.333): user-invocable only, model invocation disabled (command type `local-jsx`)
  - docs: the command is `/code-review ultra` and `/ultrareview` is an alias; Claude does not start an ultrareview on its own (ultrareview#run-ultrareview-from-the-cli, read 2026-12-02)
  - docs: the plan includes a limited allotment of ultra runs (ultrareview#pricing-and-free-runs, read 2026-12-02); owner, 2026-12-02: extra usage is off on the account, so a run past the allotment fails rather than bills
  - the bundled code-review skill's description reserves the ultra level for an explicit request; owner rule: ultra is run by hand only, within free runs, never routine or unattended (REPORT.md row C9 of the native-surface review)
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction of the installed native build; integrity degraded: the builtin_plugins lane is a floor, builtin_commands and builtin_tools ok) (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes `/ultrareview` or the `ultra` level of `/code-review`, makes it model-invocable, or the pricing section changes the plan's ultra-run allotment (verified 2026-12-01)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

## Bundled skills

### `batch` → `implementation:implement-dispatch`

- **Verdict:** `complementary`: The bundled skill researches and plans a large change, then runs it across 5 to 30 isolated worktree agents that each open a PR; ours dispatches an approved plan's phases to scope-fenced workers with verification at each boundary. User-only, so ours suggests it. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `batch` (bundled skill; markers: model-invocation-disabled)
- **Our component:** `implementation:implement-dispatch` (skill)
- **Evidence:**
  - `batch` present in the extraction as bundled-skill
  - markers: model-invocation-disabled
  - native description: Research and plan a large-scale change, then execute it in parallel across 5–30 isolated worktree agents that each open a PR.
  - argument hint: `<instruction>`
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled
  - detect: origin seeded, score 0.0782, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes the bundled `batch` skill, changes its worker range or PR behavior, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `claude-api` → `evals:methodology`

- **Verdict:** `complementary`: Different jobs on the same object. The bundled skill's hillclimb and build-eval subcommands act on an eval suite, as their published guides describe; evals:methodology is knowledge about designing the suite (criteria, anatomy, grading, effort as an axis) and runs nothing. The two chain: design the suite here, then the user types the subcommand. Routing by repository kind and the hillclimb step map live in the methodology skill and its reference/hillclimb.md.
- **Integration:** `route`
- **Native surface:** `claude-api` (bundled skill; markers: gated)
- **Our component:** `evals:methodology` (skill)
- **Evidence:**
  - binary extraction 2026-09-09 (claude.exe 2.1.263): subcommand array includes build-eval and hillclimb
  - subcommand pointer: https://code.claude.com/docs/en/skills#work-on-claude-api-projects; published guides: https://github.com/anthropics/skills/blob/8a1541c4a3ffa5a20a5a91de0dcf3f0bab1d1ef4/skills/claude-api/shared/evals/eval-hillclimb.md and build-eval.md at the same commit (as of 2026-10-01)
  - our description: 'Knowledge (WHY/WHAT of eval design), not a runner; ... for running and scoring a plugin's suite against a no-plugin baseline use /evals:plugin-eval'
  - reference/hillclimb.md names each hillclimb step by a link to its section and states only this repository's facts; reference/eval-design.md 'Effort as an eval axis' points to it behind the presence gate
  - re-derived 2026-12-16 against Claude Code 2.1.335/2.1.336 (https://code.claude.com/docs/en/skills#work-on-claude-api-projects and https://code.claude.com/docs/en/changelog): 2.1.335 added harness-audit (no local skill audits agent harness code) while build-eval and hillclimb remain listed unchanged, so complementary holds (owner triage decision A3 on #20812, 2026-12-10)
- **Observation:** extraction: extracted from binary v2.1.336 on 2026-12-03 (docs/upstream/claude-code-native-surfaces.min.json, bundled_skills lane ok: claude-api present as a gated, model-invocable bundled skill; live skills docs re-read 2026-12-16) (2026-12-03)
- **Recheck trigger:** a Claude Code release changes the bundled claude-api skill's subcommand set, the platform claude-api-skill docs page lists build-eval and hillclimb, or a commit to anthropics/skills changes skills/claude-api/shared/evals/ (verified 2026-12-16)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `claude-api` → `harness-config:audit-instructions`

- **Verdict:** `complementary`: Composite posture, decided at the ClaudeDevs cost-performance adoption interview: wrap or point to the bundled subcommand where it fits the use case, and run our own processes where they fit, rather than routing one way on paper. Model migrations and application-code prompts go to the bundled skill's prompt-audit subcommand; audit-instructions stays a standing report-only audit of locally-owned Claude Code instruction surfaces with the versioned I-catalog, target-model scoping, and deterministic pre-scans, and never chains into a prompt-audit apply. The fleet-wide prompt-audit lane already composes both: run the vendor procedure per model change, feed recurring gap shapes back into the catalog. The app-code surface stays with the bundled skill (scope widening rejected at the same interview).
- **Integration:** `route`
- **Native surface:** `claude-api` (bundled skill; markers: gated)
- **Our component:** `harness-config:audit-instructions` (skill)
- **Evidence:**
  - binary extraction 2026-09-09 (claude.exe 2.1.263) and 2026-10-02 (Claude Code 2.1.287): registerClaudeApiSkill present; the subcommand array includes prompt-audit
  - distribution pointer: https://platform.claude.com/docs/en/agents-and-tools/agent-skills/claude-api-skill#in-claude-code-bundled (as of 2026-10-02)
  - subcommand pointer: https://code.claude.com/docs/en/skills#work-on-claude-api-projects; published guides: https://github.com/anthropics/skills/blob/8a1541c4a3ffa5a20a5a91de0dcf3f0bab1d1ef4/skills/claude-api/shared/prompt-audit.md and model-migration.md at the same commit (as of 2026-10-02)
  - the routing, mutation gate and presence records live in the skill's reference/bundled-claude-api.md, links-only
  - executed composition precedent: the fleet-wide prompt-audit lane (fleet-wide prompt-audit run, 805 findings applied; repeats per model change; findings are edits, not criteria)
  - verdict recorded from the owner's interview answers in docs/upstream/claudedevs-cost-performance.md Lane M and Lane T2, 2026-09-10
  - re-derived 2026-12-16 against Claude Code 2.1.335/2.1.336 (https://code.claude.com/docs/en/skills#work-on-claude-api-projects and https://code.claude.com/docs/en/changelog): 2.1.335 added harness-audit (for agent harness code) and improved prompt-audit, and 2.1.319 added latency-optimize; no local skill audits agent harness code and audit-instructions keeps its Claude Code instruction-surface lane, so complementary holds (owner triage decision A3 on #20812, 2026-12-10)
- **Observation:** extraction: extracted from binary v2.1.336 on 2026-12-03 (docs/upstream/claude-code-native-surfaces.min.json, bundled_skills lane ok: claude-api present as a gated, model-invocable bundled skill; live skills docs re-read 2026-12-16) (2026-12-03)
- **Recheck trigger:** a Claude Code release changes the bundled claude-api skill's subcommand set or names prompt-audit or the model-migration guide, the platform claude-api-skill docs page lists build-eval and hillclimb, or a commit to anthropics/skills changes skills/claude-api/shared/prompt-audit.md or model-migration.md (verified 2026-12-16)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `claude-api` → `playbooks:fable-5`

- **Verdict:** `complementary`: The playbook's chapters defer every current fact (model ID, price, beta boundary, parameter shape) to the bundled claude-api skill by standing rule, and its API prompt-caching chapter names cost-optimize as the automation for the cost levers it describes. The bundled skill resolves live facts and acts (prompt-audit, cost-optimize, hillclimb edit prompts and configuration when asked); the playbook is operating doctrine and mechanisms that outlive any one price, and performs no work. Neither replaces the other.
- **Integration:** `route`
- **Native surface:** `claude-api` (bundled skill; markers: gated)
- **Our component:** `playbooks:fable-5` (skill)
- **Evidence:**
  - binary extraction 2026-09-09 (claude.exe 2.1.263): registerClaudeApiSkill present; subcommand array cost-optimize, migrate, managed-agents-onboard, prompt-audit, upgrade, build-eval, hillclimb
  - skills docs page, Work on Claude API projects (https://code.claude.com/docs/en/skills, fetched 2026-11-01, Claude Code 2.1.316): the subcommand table now also lists api-version, managed-agents-secure and preserved-thinking-migration; cost-optimize and prompt-audit, which this verdict names, are still listed, so the verdict holds
  - platform docs claude-api-skill page (fetched 2026-09-09): bundled with Claude Code and published in the open-source skills repository
  - fable-5 skill body, Boundary section, standing rule: the chapters carry no model ID, price, or limit, and current facts resolve through the claude-api skill at the moment of use (restated for request assembly in reference/prompt-caching.md, 'Request assembly', 2026-11-01)
  - reference/prompt-caching.md 'Automation' bullet cites cost-optimize behind the presence gate
  - re-derived 2026-12-16 against Claude Code 2.1.335/2.1.336 (https://code.claude.com/docs/en/skills#work-on-claude-api-projects and https://code.claude.com/docs/en/changelog): subcommand table also lists latency-optimize (v2.1.319+) and harness-audit (v2.1.335+, for agent harness code; no local skill audits agent harness code) while cost-optimize and prompt-audit remain listed, so complementary holds (owner triage decision A3 on #20812, 2026-12-10)
- **Observation:** extraction: extracted from binary v2.1.336 on 2026-12-03 (docs/upstream/claude-code-native-surfaces.min.json, bundled_skills lane ok: claude-api present as a gated, model-invocable bundled skill; live skills docs re-read 2026-12-16) (2026-12-03)
- **Recheck trigger:** a Claude Code release changes the bundled claude-api skill's subcommand set or moves it between bundled and marketplace distribution (verified 2026-12-16)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `claude-code-docs` → `discovery:read-docs`

- **Verdict:** `complementary`: The bundled skill answers questions about Claude Code's own features; ours reads one named upstream docs page from any vendor through the shared lookup and cache, marks what the page does not state, and keeps inference apart. They share a job only on questions about Claude Code itself, so neither replaces the other. Same complementary and route shape as the store's Explore, WebFetch and WebSearch rows. Ruled 2026-10-26 by the owner's recorded direction on #9105.
- **Integration:** `route`
- **Native surface:** `claude-code-docs` (bundled skill; markers: gated)
- **Our component:** `discovery:read-docs` (skill)
- **Evidence:**
  - `claude-code-docs` present in the extraction as bundled-skill
  - markers: gated
  - native description: Answers questions about Claude Code features
  - invocation mode (2026-10-31, Claude Code 2.1.314): model-invocable and user-invocable
  - detect (2026-10-31, Claude Code 2.1.314): score 0.6736, invocable_by model+user
  - our description (abridged): Read an upstream docs page through the shared docs lookup and cache, with the page's silences marked and inference kept apart; model-invocable
  - the skills docs page's Bundled skills section names examples and does not list claude-code-docs (read 2026-10-31), so the extraction is this row's only basis
- **Observation:** extraction: extracted from binary v2.1.314 on 2026-10-31 (the /harness-ops:inventory --binary-only extraction recorded on #9105; bundled_skills degraded with 19 unresolved computed names, so counts are floors) (2026-10-31)
- **Recheck trigger:** a Claude Code release renames or removes the bundled `claude-code-docs` skill, makes it model-disabled, or widens its job past Claude Code's own features, or the skills docs page's Bundled skills section starts listing it (verified 2026-10-31)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `code-review` → `review:code-review`

- **Verdict:** `complementary`: Same object, different invocation surface. The bundled skill is a session-driven review of the current diff or a named PR, with mutating flags (--fix writes the working tree, --comment posts to the PR). review:code-review is a non-interactive CI lane a reusable workflow invokes for one pull request, deliberately scoped out of security when a security lane exists. Neither replaces the other: a CI lane cannot be typed into a session, and the session surface has no workflow contract. The route is cost and shape: the native surface fans out its own agents, and a CI lane cannot be typed into a session. Skill-tool reach is not the reason.
- **Integration:** `route`
- **Native surface:** `code-review` (bundled skill; markers: none)
- **Our component:** `review:code-review` (skill)
- **Evidence:**
  - `code-review` present in the extraction as bundled-skill
  - aliases: review
  - native description: Review the current diff, or a PR number/branch/path target, for correctness bugs (plus broken CLAUDE.md rules and cleanups where the model's recipe covers them; see /simplify) at the effort level given first, before any target (…: from few high-confidence findings to many, some uncertain); with no level given, it reuses the level you typed last. Pass --comment to post findings as inline PR comments, or --fix to apply them to the working tree after the review. Pass --max-findings `<n>` to report up to n findings, or --max-findings all for every finding. The choice stays until you pass --max-findings default.
  - our description: CI code-review lane for a GitHub pull request. High-signal correctness and maintainability findings only, scoped out of security when a security lane exists
  - the review plugin already documents this overlap organically in plugins/review/skills/quality-gate/context/pr.md's Boundary section, naming the bundled command, the marketplace plugin, and the managed service as three distinct surfaces
  - `ship:review` alias added in Claude Code 2.1.332; direction: plugins/harness-ops/skills/audit-native-overlap/reference/choosing-a-verdict.md
- **Observation:** extraction: extracted from binary v2.1.330 on 2026-11-22 (the /harness-ops:inventory extraction of the installed native build; integrity degraded: the bundled_skills, builtin_tools and builtin_plugins lanes are floors) (2026-11-22)
- **Recheck trigger:** a Claude Code release changes the bundled `code-review` skill's roster entry, its `review` alias, or its invocation mode. The alias was re-pointed at 2.1.220 and the alias-under-shadowing fix landed at 2.1.233, so this pair has moved twice in one quarter (verified 2026-11-22)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `code-review` → `review:code-reviewer`

- **Verdict:** `complementary`: The bundled skill reviews the current diff or a named PR for correctness bugs at a chosen effort; the agent is a dispatched reviewer for convention adherence and design judgment in a finished change set. Agents are registry rows only: the routing line belongs at the dispatching skill. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `code-review` (bundled skill; markers: none)
- **Our component:** `review:code-reviewer` (agent)
- **Evidence:**
  - `code-review` present in the extraction as bundled-skill
  - aliases: review
  - native description: Review the current diff, or a PR number/branch/path target, for correctness bugs (plus broken CLAUDE.md rules and cleanups where the model's recipe covers them; see /simplify) at the effort level given first, before any target (…: from few high-confidence findings to many, some uncertain); with no level given, it reuses the level you typed last. Pass --comment to post findings as inline PR comments, or --fix to apply them to the working tree after the review. Pass --max-findings `<n>` to report up to n findings, or --max-findings all for every finding. The choice stays until you pass --max-findings default.
  - argument hint: […|ultra] [--fix] [--comment] [`<pr#>|<branch>|<path>`] [--max-findings `<n>|all`]
  - invocation mode (2026-11-22, Claude Code 2.1.330): model-invocable and user-invocable
  - detect (2026-11-22, Claude Code 2.1.330): not among the discovered candidates at the default threshold and top-k
  - docs cross-check (commands reference, 2026-11-22): documented
- **Observation:** extraction: extracted from binary v2.1.330 on 2026-11-22 (the /harness-ops:inventory extraction of the installed native build; integrity degraded: the bundled_skills, builtin_tools and builtin_plugins lanes are floors) (2026-11-22)
- **Recheck trigger:** a Claude Code release changes the bundled `code-review` skill's roster entry, its `review` alias, or its invocation mode (verified 2026-11-22)
- **Baked:** description phrase no · Boundary section no · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `code-review` → `review:quality-gate`

- **Verdict:** `complementary`: Both review the session's diff, and from 2.1.333 both follow a REVIEW.md committed in the reviewed repository. quality-gate's self and code modes also resolve the organization's REVIEW.md, its citations and subscribed standards layers, apply the loosened-check criterion, stay report-only, and verify every finding, the native pass's included, into one severity vocabulary. The owner's ruling (Q11/H1, 2026-11-30) stands: the native pass runs first in those modes, so quality-gate wraps it as a Native step and keeps its own reviewer; neither replaces the other. Keep re-confirmed 2026-12-02 by a session acting under the owner's standing direction, on changelog issues #20281 and #20413.
- **Integration:** `wrap`
- **Native surface:** `code-review` (bundled skill; markers: none)
- **Our component:** `review:quality-gate` (skill)
- **Evidence:**
  - `code-review` present in the v2.1.333 extraction as bundled-skill, aliases: review, user- and model-invocable
  - native description: Review the current diff, or a PR number/branch/path target, for correctness bugs ... Pass --comment to post findings as inline PR comments, or --fix to apply them to the working tree after the review
  - changelog 2.1.333-001 and 2.1.334-007: local /code-review follows the root REVIEW.md on the default branch and folder-level REVIEW.md files above a change; the code-review-local page still says it does not read REVIEW.md (read 2026-12-02)
  - this repository commits no REVIEW.md; its review criteria come from the organization's REVIEW.md, which quality-gate resolves; the two changelog items name only REVIEW.md files in the reviewed repository, and no page read 2026-12-02 says native /code-review reads an organization layer
  - owner ruling Q11/H1 in the native-surface review interview, 2026-11-30
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction of the installed native build; integrity degraded: the bundled_skills and builtin_plugins lanes are floors, plugin_backed ok) (2026-12-01)
- **Recheck trigger:** a Claude Code release lets the bundled `code-review` skill resolve standards outside the reviewed repository (an organization layer or included files), makes a bare run edit or post, or drops its target argument (verified 2026-12-02)
- **Baked:** description phrase yes · Boundary section yes · Native step yes · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `commit` → `source-control:commit`

- **Verdict:** `complementary`: Ours resolves the repo's commit convention (layered source-control config, project convention, Conventional Commits default) and stages surgically, never `git add -A`; the bundled skill is a generic commit workflow the model is told to use whenever it is about to commit. Both create commits, so the Boundary names which one a session takes. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `commit` (bundled skill; markers: gated)
- **Our component:** `source-control:commit` (skill)
- **Evidence:**
  - `commit` present in the extraction as bundled-skill
  - markers: gated
  - native description: Create a git commit. Use whenever you are about to create a commit, whether the user asked for one or it is a step in your current task - it gathers git context and applies the required commit workflow (message style, staging rules, attribution).
  - argument hint: [guidance]
  - invocation mode (2026-09-29, Claude Code 2.1.284): model-invocable and user-invocable
  - detect: origin discovered, score 0.734, invocable_by model+user, recommended integration route-or-wrap
  - docs cross-check (commands reference, 2026-09-29): undocumented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes the bundled `commit` skill, changes its invocability or gating, or the commands reference starts documenting it (verified 2026-09-29)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `debug` → `debugging:debug`

- **Verdict:** `complementary`: The bundled skill debugs Claude Code itself (it turns on session debug logging and reads that log) and is user-invocable only; ours debugs the user's application through a reproduction loop. Ours offers `/debug` to the person when the problem is Claude Code, not their app. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `debug` (bundled skill; markers: model-invocation-disabled)
- **Our component:** `debugging:debug` (skill)
- **Evidence:**
  - `debug` present in the extraction as bundled-skill
  - markers: model-invocation-disabled
  - native description: Enable debug logging for this session and help diagnose issues
  - argument hint: [issue description]
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled
  - detect: origin discovered, score 0.6786, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes the bundled `debug` skill, widens it beyond Claude Code's own session log, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `debug` → `harness-ops:known-issues`

- **Verdict:** `complementary`: The bundled skill turns on debug logging for the session and diagnoses Claude Code from it, and is user-invocable only; ours searches and tracks public Claude product issues. known-issues offers /debug to the person when Claude Code misbehaves in this session, mirroring the debugging:debug row. Ruled 2026-12-02 by owner direction ('go with recommendations') on native-surface review row C40.
- **Integration:** `suggest`
- **Native surface:** `debug` (bundled skill; markers: model-invocation-disabled)
- **Our component:** `harness-ops:known-issues` (skill)
- **Evidence:**
  - invocation mode (2.1.333 extraction): `debug` is a bundled-skill with model invocation disabled (disable_model_invocation true), user_invocable true
  - native description: Enable debug logging for this session and help diagnose issues
  - docs cross-check (commands reference, 2026-12-01): documented
  - the debugging:debug row carries the same suggest line for the same surface
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction of the installed native build used by the native-surface review), with its docs cross-check (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes the bundled `debug` skill, widens it beyond Claude Code's own session log, or makes it model-invocable (verified 2026-12-01)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `design` → `prototype:explore-directions`

- **Verdict:** `complementary`: The bundled design skill is model-invocation-disabled, so explore-directions does not route the model to it. When the intent selector lands on the HTML mockup substrate, it builds the mockup either way and tells the person they can run /design instead of or alongside it. The canvas persists under the user's account; the mockup is thrown away once the winning-variant key is captured. Same surface as the visualize row, sibling component; the Boundary section carries the suggest sentence, the split, and the mutation gate. Switched from route to suggest by operator ruling at the 2026-09-29 interview. The offer stays beside the skill's opt-in review mode: the canvas is user-run, hand-editable artboards with no structured decision capture, while review mode records per-screen decisions from several reviewers on the planning interview's shared page.
- **Integration:** `suggest`
- **Native surface:** `design` (bundled skill; markers: gated, model-invocation-disabled)
- **Our component:** `prototype:explore-directions` (skill)
- **Evidence:**
  - binary extraction of Claude Code 2.1.285 (2026-09-29): one bundled registration named `design`, model_invocable false (disable_model_invocation true, so the model invocation mode is user-only), user_invocable true, gated true, description unresolved; a targeted string search of the same 2.1.285 binary (2026-09-30) resolves its identity: the `design` config carries description 'Make a new Design artifact from a brief' and argument hint '[what to design]', its prompt has the model create a new Artifact from the published Artifact type titled 'Design', its `slides` sibling registers with disableModelInvocation true, the 2.1.263 canvas strings ('Draft a design on a canvas', 'Create a design canvas') no longer occur, and the claude.ai/design hub text now belongs to a separate ClaudeDesign tool, so the name answers to a user-only design-Artifact creator, not the hub
  - our Boundary: 'If /design is available in your session (gate basis: the verification record below), you can run `/design <scope>` instead of or alongside this skill for a hand-editable design canvas'; the description no longer carries a design clause
  - string search of the installed binary v2.1.263 (2026-09-11): the canvas skill registers model-invocable and user-invocable with no disableModelInvocation, enabled by a first-party-context check, a rollout flag that defaults on, and an Artifact tool whose schema carries capabilities; a second same-named Claude Design hub registration carries disableModelInvocation true behind an allow_design_sync setting (detail in the sibling visualize row)
  - commands page (2026-09-11) carries a /design row labeled Skill describing the canvas and its gates (artifacts availability, v2.1.234+); the changelog names no design-family surface through v2.1.268
  - prior: binary extraction v2.1.251 (2026-08-31) registered the canvas skill research-preview gated with no model-invocation gate; the 2.1.263 registration matches except that the rollout flag now defaults on
  - name collision (2026-09-11, Claude Code 2.1.263): the canvas registration (`registerDesignCanvasSkill`, model-invocable, no invocation-control field) is the surface this row describes; the claude.ai/design hub is a separate model-invocation-disabled registration this row does not describe; a `local` access command shares the name
- **Observation:** extraction: extracted from binary v2.1.285 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; bundled_skills lane integrity ok), refreshing the v2.1.263 targeted string search (2026-09-29)
- **Recheck trigger:** a Claude Code release makes the `design` registration model-invocable, changes its description (the identity string both Boundary offers quote), changes its gating or enablement, splits or merges its registrations, or the commands-page row stops describing the canvas (verified 2026-09-30)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes

### `design` → `visualization:visualize`

- **Verdict:** `complementary`: The bundled design skill is model-invocation-disabled, so visualize does not route the model to it. For a hand-tweakable visual layout (UI mockup, poster, one-pager) it renders its own rich page and, where the medium permits publishing, tells the person they can run /design instead of or alongside it. The canvas is a persistent, shareable Artifact whose edits save automatically; this skill's page paths are throwaway or plain-static. The Boundary section carries the suggest sentence, the split, and the mutation gate; the catalog spoke carries the surface facts. Switched from route to suggest by operator ruling at the 2026-09-29 interview.
- **Integration:** `suggest`
- **Native surface:** `design` (bundled skill; markers: gated, model-invocation-disabled)
- **Our component:** `visualization:visualize` (skill)
- **Evidence:**
  - binary extraction of Claude Code 2.1.285 (2026-09-29): one bundled registration named `design`, model_invocable false (disable_model_invocation true, so the model invocation mode is user-only), user_invocable true, gated true, description unresolved; a targeted string search of the same 2.1.285 binary (2026-09-30) resolves its identity: the `design` config carries description 'Make a new Design artifact from a brief' and argument hint '[what to design]', its prompt has the model create a new Artifact from the published Artifact type titled 'Design', its `slides` sibling registers with disableModelInvocation true, the 2.1.263 canvas strings ('Draft a design on a canvas', 'Create a design canvas') no longer occur, and the claude.ai/design hub text now belongs to a separate ClaudeDesign tool, so the name answers to a user-only design-Artifact creator, not the hub
  - our SKILL.md Boundary: 'If /design is available in your session (gate basis: the verification record below), you can run it instead of or alongside this skill for a hand-editable design canvas'; the description and plugin.json no longer carry a design clause
  - catalog spoke plugins/visualization/skills/visualize/context/decision-matrix.md carries the canvas surface facts with their own verified-on line
  - string search of the installed binary v2.1.263 (2026-09-11): the canvas skill registers model-invocable and user-invocable (menu line 'Draft a design on a canvas Artifact, editable where saving is enabled (Claude Design preview)'; description 'Create a design canvas...'; argument hint '[what to design]'; no disableModelInvocation; enabled by a first-party-context check, a rollout flag that defaults on, and an Artifact tool whose schema carries capabilities); it is listed to the model with the canvas description in a first-party session on that build
  - string search of the same binary: a second bundled registration named design is a Claude Design hub (menu line 'Work with Claude Design (claude.ai/design): create, import, export, sync, login') with disableModelInvocation true, enabled only behind an allow_design_sync setting, a policy gate, and a feature flag; a local design consent|revoke command beside it; so the listed description is the presence check
  - commands page (2026-09-11) carries a /design row labeled Skill describing the canvas (artboards on one canvas published as an artifact running a research preview of Claude Design's editor; requires artifacts availability and v2.1.234+); the artifacts page's 'Draft a design canvas' shows /design `<brief>`; the changelog names no design-family surface through v2.1.268
  - prior: binary extraction v2.1.251 (2026-08-31) registered the canvas skill with a /design dispatch table and no model-invocation gate, and the rollout flag defaulted off at v2.1.234; the 2.1.263 registration matches except that the flag now defaults on
  - name collision (2026-09-11, Claude Code 2.1.263): the canvas registration (`registerDesignCanvasSkill`, model-invocable, no invocation-control field) is the surface this row describes; the claude.ai/design hub is a separate model-invocation-disabled registration this row does not describe; a `local` access command shares the name
- **Observation:** extraction: extracted from binary v2.1.285 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; bundled_skills lane integrity ok), refreshing the v2.1.263 targeted string search (2026-09-29)
- **Recheck trigger:** a Claude Code release makes the `design` registration model-invocable, changes its description (the identity string both Boundary offers quote), changes its gating or enablement, splits or merges its registrations, or the commands-page row stops describing the canvas (verified 2026-09-30)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes

### `doctor` → `harness-config:audit-instructions`

- **Verdict:** `complementary`: `/doctor prompt-audit` (added 2.1.283) audits CLAUDE.md files, skills, agents and commands for prompting patterns; ours audits standing instructions for over-prescription, misstated Claude Code behavior, and cross-surface drift, report-only. Model invocation is disabled on the native side, so ours suggests it. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `doctor` (bundled skill; markers: gated, model-invocation-disabled)
- **Our component:** `harness-config:audit-instructions` (skill)
- **Evidence:**
  - `doctor` present in the extraction as bundled-skill
  - markers: gated, model-invocation-disabled
  - aliases: checkup
  - native description: Health-check the user's Claude Code setup and fix issues: diagnose installation health - what the `claude doctor` terminal diagnostics cover - from local data (duplicate or leftover installs, PATH, unparsable settings files, broken or colliding agent definitions, skills whose frontmatter fails to parse); find unused skills, MCP servers, and plugins versus their context cost and disable dead weight; deduplicate local CLAUDE.md files against checked-in ones; trim checked-in CLAUDE.md files by cutting content a session could derive from the codebase (directory layouts, tech-stack lists, architecture overviews) while keeping gotchas, rationale, and non-standard conventions; migrate always-loaded CLAUDE.md guidance into lazy skills and nested CLAUDE.md files; flag slow hooks and context-heavy extensions; check the installed version is current; make auto mode the default permission mode; and pre-approve frequently denied read-only commands. Use when the user asks for a doctor run, checkup, audit, tune-up, or cleanup of their Claude Code setup or configuration.
  - argument hint: [prompt-audit [`<path>`]]
  - invocation mode (2026-10-10, Claude Code 2.1.296): user-invocable only, model invocation disabled (`disableModelInvocation: true`, `aliases: ["checkup"]` read from the binary)
  - detect: human-added pair, not emitted at threshold 0.30 / top-k 3 (discovery score 0.0565)
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: read from binary v2.1.296 on 2026-10-10: the doctor skill registration carries `disableModelInvocation: true` and `aliases: ["checkup"]`; the native description and argument hint above are from the v2.1.284 extraction of 2026-09-29 (2026-10-10)
- **Recheck trigger:** a Claude Code release changes the `prompt-audit` subcommand of `/doctor`, the skill's alias or gating, or lets the model invoke it (verified 2026-10-10)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `doctor` → `harness-ops:audit-install-state`

- **Verdict:** `complementary`: Bundled `doctor` is the quick native health-and-fix pass over an installation, and it offers to fix, which puts it outside the read-only contract audit-install-state holds. audit-install-state is the deep read-only inventory of the install tree: every file classified, product-managed retention separated from genuinely unmanaged state, filename schemes resolved before any liveness check, and a deliberate-or-experimental state detected before anything is called stale. Prefer the native pass for a fast check; ours when the question is what is actually in the tree and what nothing manages.
- **Integration:** `suggest`
- **Native surface:** `doctor` (bundled skill; markers: gated, model-invocation-disabled)
- **Our component:** `harness-ops:audit-install-state` (skill)
- **Evidence:**
  - `doctor` present in the extraction as bundled-skill
  - markers: gated
  - aliases: checkup
  - native description at the 2026-08-23 extraction: Health-check your setup and fix issues: installation, unused extensions, duplicated or bloated memory files, slow hooks, updates, permissions
  - the native surface offers to fix; audit-install-state is report-only by contract and never writes to the target tree
  - invocation mode (2026-09-11, Claude Code 2.1.263): model-invocation-disabled (`disableModelInvocation`, survives `disableBundledSkills`); the Skill tool does not list it
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release changes `/doctor`'s status as a bundled skill or its gating switch. It became a bundled skill at 2.1.205, which retargeted DISABLE_DOCTOR_COMMAND, and it is the one bundled skill `disableBundledSkills` does not remove (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes

### `doctor` → `harness-ops:audit-performance`

- **Verdict:** `complementary`: Same native surface, a different one of our lanes. audit-performance is a timed diagnostic capture taken at the moment something feels slow: CLI version, retention-sweep health, a timed stat-walk standing in for the product's own sweep cost, session and plugin-fleet counts, and a process census, all interpreted against a bundled known-issues reference. Bundled `doctor` reports health and offers fixes; it does not capture a timed slowness profile. Complementary by construction: this skill never reads transcripts, and `/doctor` does. Body-level compose row only (capture first, `/doctor` second); the routing sentence for the shared surface lives in audit-install-state.
- **Integration:** `suggest`
- **Native surface:** `doctor` (bundled skill; markers: gated, model-invocation-disabled)
- **Our component:** `harness-ops:audit-performance` (skill)
- **Evidence:**
  - `doctor` present in the extraction as bundled-skill
  - markers: gated
  - native description at the 2026-08-23 extraction: Health-check your setup and fix issues: installation, unused extensions, duplicated or bloated memory files, slow hooks, updates, permissions
  - our description: read-only slowness-diagnostic capture run AT THE MOMENT the machine or a session feels slow, before restarting or deleting anything
  - invocation mode (2026-09-11, Claude Code 2.1.263): model-invocation-disabled (`disableModelInvocation`, survives `disableBundledSkills`); the Skill tool does not list it
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release gives `/doctor` a timed or profiling mode, or changes its status as a bundled skill, or this skill's Never-read rule stops covering transcripts (the engine gains a transcript read) (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes

### `doctor` → `harness-ops:audit-skill-visibility`

- **Verdict:** `complementary`: Same native surface as the two sibling rows, a third of our lanes. Bundled `doctor` ships a one-shot check (its Check 1) that groups unused skills, MCP servers, and plugins against their context cost, labels each group with a token-savings estimate, and offers to disable the selected groups. audit-skill-visibility answers a different question, why a skill is unseen: it reconciles three usage sources (native ~/.claude.json counters, its own JSONL store, OTEL) under a max-across-sources rule, computes an observed horizon and withholds every verdict the span cannot support, diagnoses reachability causes, and analyses listing-budget starvation. It disables nothing by contract. The skill's body (its What-this-skill-does-not-do table, its Boundary section and its run-end suggestion) routes the one-shot unused-versus-context-cost question to the bundled doctor checkup; this row records that routing in the store rather than replacing it.
- **Integration:** `suggest`
- **Native surface:** `doctor` (bundled skill; markers: gated, model-invocation-disabled)
- **Our component:** `harness-ops:audit-skill-visibility` (skill)
- **Evidence:**
  - `doctor` present in the 2026-08-23 extraction as bundled-skill (markers: gated; aliases: checkup), per the two sibling rows
  - the shipped doctor skill carries a check titled 'Check 1: unused skills, MCP servers, and plugins' whose prompt groups unused components, labels each group with a benefit estimate ('37 unused skills, saves ~2.2k est. tokens/session'), and applies only the groups the user selects; confirmed by string search of the installed v2.1.252 binary on 2026-08-31
  - string search of the installed v2.1.284 binary (2026-09-29): the strings are present, spelled with an em dash where the v2.1.252 quotes above use a colon and a comma: the heading 'Check 1 (em dash) unused skills, MCP servers, and plugins', and a 'Let me pick' follow-up whose option labels are 'a short name plus the benefit' (example '37 unused skills (em dash) saves ~2.2k est. tokens/session'), after which only the selected groups are applied. A per-item remove verdict and the disable mechanics are present too, so Check 1's grouping, disable offer, and benefit estimate are confirmed at this build
  - our description: audit which skills the model can see, which are starved or dropped, and whether the skill listing is over budget; it prefers built-in skill-doctor for cost when that resolves and names no /doctor
  - the SKILL.md body names /doctor in its What-this-skill-does-not-do table, its Boundary section and its run-end suggestion
  - recheck trigger fired 2026-09-04 and is discharged as of 2026-09-07: /skill-doctor now has its own row in this store, pinned to the upstream commit that added it, so this row is scoped back to /doctor alone and no longer stands in for two surfaces
  - this row's routing survives the split: the /doctor row of https://code.claude.com/docs/en/commands.md still credits the bundled doctor skill with finding 'unused skills, MCP servers, and plugins versus their context cost' inside its setup checkup, so the deferral recorded here is to a surface that still does the job (read 2026-09-07)
  - invocation mode (2026-09-11, Claude Code 2.1.263): model-invocation-disabled (`disableModelInvocation`, survives `disableBundledSkills`); the Skill tool does not list it
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release changes doctor's unused-components check (Check 1's grouping, its disable offer, or its benefit estimate), gives it a multi-source reconciliation or observation-horizon discipline, or changes /doctor's status as a bundled skill or its gating switch (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes

### `explain-usage` → `context-budget:audit`

- **Verdict:** `complementary`: The bundled skill explains after the fact where the current session's tokens went; ours measures startup context per item with a before/after ledger. Where the session spent versus what loads before it starts. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `explain-usage` (bundled skill; markers: gated)
- **Our component:** `context-budget:audit` (skill)
- **Evidence:**
  - `explain-usage` present in the extraction as bundled-skill
  - markers: gated
  - native description: Explain where this session's tokens went, with one simple chart in plain language. Use when: explain usage, explain my usage, where did my tokens go, token usage breakdown, what used the most tokens.
  - invocation mode (2026-09-29, Claude Code 2.1.284): model-invocable and user-invocable
  - detect: origin seeded, score 0.0698, invocable_by model+user, recommended integration route-or-wrap
  - docs cross-check (commands reference, 2026-09-29): undocumented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes the bundled `explain-usage` skill, adds startup or per-tool attribution to it, or changes its gating (verified 2026-09-29)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `explain-usage` → `harness-ops:observability`

- **Verdict:** `complementary`: The bundled skill explains where the current session's tokens went in one chart; ours reads locally captured telemetry for cross-session trends, hook latency, and cost. Session snapshot versus captured history. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `explain-usage` (bundled skill; markers: gated)
- **Our component:** `harness-ops:observability` (skill)
- **Evidence:**
  - `explain-usage` present in the extraction as bundled-skill
  - markers: gated
  - native description: Explain where this session's tokens went, with one simple chart in plain language. Use when: explain usage, explain my usage, where did my tokens go, token usage breakdown, what used the most tokens.
  - invocation mode (2026-09-29, Claude Code 2.1.284): model-invocable and user-invocable
  - detect: origin seeded, score 0.0951, invocable_by model+user, recommended integration route-or-wrap
  - docs cross-check (commands reference, 2026-09-29): undocumented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes the bundled `explain-usage` skill, widens it beyond the current session, or changes its gating (verified 2026-09-29)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `fewer-permission-prompts` → `harness-config:audit-permission-state`

- **Verdict:** `complementary`: The bundled skill writes a prioritized allowlist into project .claude/settings.json from transcript evidence; ours reports the effective permission state, read-only. One writes rules, the other reports what is in effect. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `fewer-permission-prompts` (bundled skill; markers: none)
- **Our component:** `harness-config:audit-permission-state` (skill)
- **Evidence:**
  - `fewer-permission-prompts` present in the extraction as bundled-skill
  - native description: Scan your transcripts for common read-only Bash and MCP tool calls, then add a prioritized allowlist to project .claude/settings.json to reduce permission prompts.
  - invocation mode (2026-09-29, Claude Code 2.1.284): model-invocable and user-invocable
  - detect: origin seeded, score 0.2718, invocable_by model+user, recommended integration route-or-wrap
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes the bundled `fewer-permission-prompts` skill, changes what it writes, or changes its invocability (verified 2026-09-29)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `fewer-permission-prompts` → `session-flow:audit-friction`

- **Verdict:** `complementary`: Both reduce permission prompts, at different depths. The bundled skill scans transcripts for common read-only calls and writes an allowlist into project settings; audit-friction traces every prompt, denial and hand-off to its cause across sessions and writes a decision brief without editing settings. Step 7 hands the read-only allowlist part of the fix to the bundled skill instead of drafting those allow rules into its user-run script, and keeps the other causes and the re-measure (owner ruling A2, 2026-11-30).
- **Integration:** `route`
- **Native surface:** `fewer-permission-prompts` (bundled skill; markers: none)
- **Our component:** `session-flow:audit-friction` (skill)
- **Evidence:**
  - `fewer-permission-prompts` present in the v2.1.333 extraction as bundled-skill, model- and user-invocable
  - the `/fewer-permission-prompts` row of commands#all-commands: scans transcripts for common read-only Bash and MCP tool calls and adds a prioritized allowlist to project `.claude/settings.json` (read 2026-12-01)
  - audit-friction step 7 already named `/fewer-permission-prompts` for allowlist fixes while its first bullet scripted every blocked settings edit (plugins/session-flow/skills/audit-friction/SKILL.md, step 7)
  - REPORT.md row A2 of the native-surface review
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction of the installed native build; integrity degraded: the bundled_skills and builtin_plugins lanes are floors, plugin_backed ok) (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes the bundled `fewer-permission-prompts` skill, changes which settings file it writes, or widens it past read-only calls (verified 2026-12-01)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no

### `pr` → `source-control:pull-request`

- **Verdict:** `complementary`: Ours runs the full pull-request lifecycle (prep, draft, ready, monitor, merge, CI logs) under the repo's PR contract; the bundled skill creates one PR generically. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `pr` (bundled skill; markers: gated)
- **Our component:** `source-control:pull-request` (skill)
- **Evidence:**
  - `pr` present in the extraction as bundled-skill
  - markers: gated
  - native description: Create a GitHub pull request. Use whenever you are about to open a PR, whether the user asked for one or it is a step in your current task - it gathers branch context and applies the required PR workflow (gh CLI, title/body format, attribution).
  - argument hint: [guidance]
  - invocation mode (2026-09-29, Claude Code 2.1.284): model-invocable and user-invocable
  - detect: origin discovered, score 0.5095, invocable_by model+user, recommended integration route-or-wrap
  - docs cross-check (commands reference, 2026-09-29): undocumented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes the bundled `pr` skill, changes its invocability or gating, or the commands reference starts documenting it (verified 2026-09-29)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `run` → `testing:run-e2e`

- **Verdict:** `complementary`: The bundled skill answers 'did this change work when I ran the app'; run-e2e drives named UI and API flows, captures evidence (screenshots, responses, logs), and carries a non-UI smoke playbook for libraries, MCP servers, hooks, and scripts, none of which have an app to launch. Prefer the native surface for the quick look; ours where the verification has to be reproducible or the target is not an app.
- **Integration:** `wrap`
- **Native surface:** `run` (bundled skill; markers: none)
- **Our component:** `testing:run-e2e` (skill)
- **Evidence:**
  - `run` present in the extraction as bundled-skill
  - native description: Launch this project's app to see your change working
  - our description: End-to-end live app verification. Check prerequisites, start the app, drive UI/API flows, and capture evidence; includes a non-UI smoke-test playbook
  - the non-UI smoke lane has no native counterpart in this extraction
  - invocation mode (2026-09-11, Claude Code 2.1.263): model-invocable (no invocation-control field); a project skill named run is a legitimate target the bundled skill itself defers to
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release changes the bundled `run` skill's roster entry or invocation mode, or gives it an evidence-capture or non-app target mode (verified 2026-09-11)
- **Baked:** description phrase yes · Boundary section yes · Native step yes · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `run-skill-generator` → `app-control:map`

- **Verdict:** `complementary`: The bundled skill writes a project `run-<unit>` skill that records how to build, launch and drive the app; map writes the control skill, whose hub names a launch recipe and never copies or writes into one. When create finds no recipe and Launch falls back to the documented start command, map offers /run-skill-generator to the person in its report and never runs it (REPORT.md row C43 of the native-surface review, owner ruling "go with recommendations").
- **Integration:** `suggest`
- **Native surface:** `run-skill-generator` (bundled skill; markers: model-invocation-disabled)
- **Our component:** `app-control:map` (skill)
- **Evidence:**
  - `run-skill-generator` present in the v2.1.333 extraction as bundled-skill
  - markers: model-invocation-disabled
  - native description: Author or improve the `run-<unit>` skill - a per-project skill that tells agents how to build, launch, and drive this project's app. Use when the user asks to set up the project, get it running, write run instructions, or verify build/run steps work from a clean environment.
  - invocation mode (2026-12-01, Claude Code 2.1.333): user-invocable only, model invocation disabled (`invocable_by` user-only, `model_invocable` false)
  - docs cross-check (commands reference, v2.1.333 inventory): documented
  - app-control:map already offered /run-skill-generator for the person to type when Launch had no recipe (plugins/app-control/skills/map/SKILL.md, create step 4 Hub)
  - REPORT.md row C43 of the native-surface review
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction of the installed native build; integrity degraded: the bundled_skills and builtin_plugins lanes are floors, plugin_backed ok) (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes the bundled `run-skill-generator` skill, changes where it writes, or makes it model-invocable (verified 2026-12-01)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes

### `ship-local` → `source-control:pull-request`

- **Verdict:** `defer`: Undetermined until the owner trials it on a pull request: opening, reviewing and watching a pull request overlaps the pull-request skill's monitor and watch-handoff routing; the ship command now has a docs page, but the five ordered tests still need that trial, and the surface registers only behind a feature gate. Its alias is `ship`.
- **Integration:** `route`
- **Native surface:** `ship-local` (bundled skill; markers: gated, model-invocation-disabled)
- **Our component:** `source-control:pull-request` (skill)
- **Evidence:**
  - `ship-local` registered as a bundled skill behind a feature gate, off under CLAUDE_CODE_DISABLE_SHIP and never under CLAUDE_CODE_REMOTE (Claude Code 2.1.332 binary)
  - user-typed only: the skill text says "Never call it yourself: only a line that the user types starts it"
  - verdict direction: plugins/harness-ops/skills/audit-native-overlap/reference/choosing-a-verdict.md
  - commands page, read 2026-11-30 against Claude Code 2.1.333: lists /ship as a bundled skill and links the ship command page (https://code.claude.com/docs/en/ship-command)
  - boundary: the pull-request skill's Boundary section names /ship and /steward as user-typed and not routed to; boundary_section stays false while the verdict is defer
- **Observation:** extraction: extracted from binary v2.1.332 on 2026-11-27 (feature-gated bundled-skill registrations) (2026-11-27)
- **Recheck trigger:** a Claude Code release changes the `ship-local` roster entry, its `ship` alias or its feature gate, or the /steward and /ship trial issue records a result (verified 2026-11-27)
- **Baked:** description phrase no · Boundary section no · Native step no · suggest sentence no

### `simplify` → `code-tidying:batch-simplify`

- **Verdict:** `complementary`: Scale is the whole difference. The bundled skill handles one target; batch-simplify fans the same job across a time- or branch-scoped window of changed files, grouped by ecosystem and dependency order, for the catch-up case after a multi-session sprint. Its description sends a request to clean up one diff or function to the native surface and keeps whole-file cleanup of AI-written code, because its `repo <path>` route adds a generated-code residue step the native skill does not document. A path alone passed to batch-simplify stays a 48h sweep over that path: what the native skill reviews under a path target is not documented, so an automatic hand-off could widen the sweep.
- **Integration:** `wrap`
- **Native surface:** `simplify` (bundled skill; markers: none)
- **Our component:** `code-tidying:batch-simplify` (skill)
- **Evidence:**
  - `simplify` present in the extraction as bundled-skill
  - native description: Clean up the changed code without changing behavior
  - our description carries `prefer it for one diff or function; this skill for sweeps`
  - seeded rationale: same cleanup job at batch scale across many files
  - invocation mode (2026-09-11, Claude Code 2.1.263): model-invocable (no invocation-control field); takes a [`<target>`] argument so a wrap scopes it per file set
  - the `/simplify [target]` row of commands#all-commands says it takes a path or PR reference and does not say whether a path limits it to changed code (read 2026-12-01); the 2.1.333 prompt adds only a `Review target:` line ahead of its changed-code instructions
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release gives the bundled `simplify` skill a time-window argument form, a repository mode, or ecosystem grouping, or documents what a path target reviews (the multi-file half of this trigger fired by 2026-09-11: the skill accepts a path or PR reference target, so the remaining distinction is the sweep discipline, recorded in the skill's context/bundled-simplify.md) (verified 2026-12-01)
- **Baked:** description phrase yes · Boundary section yes · Native step yes · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `simplify` → `code-tidying:tidy`

- **Verdict:** `complementary`: Different trigger, not a different job. The bundled skill refines the code a change already touched; tidy proactively hunts unfiled structural drift across a rotated, glob-scoped focus area and ships one structure-only PR per invocation. tidy's own description already routes current-diff work away to the native surface, which is the routing this row records rather than replaces.
- **Integration:** `route`
- **Native surface:** `simplify` (bundled skill; markers: none)
- **Our component:** `code-tidying:tidy` (skill)
- **Evidence:**
  - `simplify` present in the extraction as bundled-skill
  - native description: Clean up the changed code without changing behavior
  - our description already carries `When bundled simplify resolves in this session, prefer it for the current diff` and `Not for current diff (/simplify)`
  - seeded rationale: both clean up code without changing behavior
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release adds, removes, or changes the invocation mode of the bundled `simplify` skill, or the skill gains a lane-scoped mode that overlaps tidy's proactive hunt (verified 2026-09-11)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `slides` → `visualization:present`

- **Verdict:** `complementary`: The bundled slides skill builds a Slides Artifact from a brief; ours writes the outline as the record, classifies its content, and fills a deck only behind its own publish gate. slides is model-invocation-disabled and runs none of our publish checks, so present offers it to the person only after its own gate has passed a K0 or K1 deck for publishing, and never runs it (owner ruling A16, 2026-11-30, applied as a suggest line under rule R2).
- **Integration:** `suggest`
- **Native surface:** `slides` (bundled skill; markers: model-invocation-disabled)
- **Our component:** `visualization:present` (skill)
- **Evidence:**
  - targeted string search of the 2.1.333 binary (2026-12-01): the Slides artifact object is registered by `a(y)`, whose registration sets userInvocable true and disableModelInvocation true
  - v2.1.333 inventory (2026-12-01): `slides` listed by the docs as a skill, 'Make a new presentation as a Claude Slides artifact filled from your brief', and not resolved in the binary extraction (docs_only)
  - REPORT.md row A16 of the native-surface review
- **Observation:** extraction: string search of binary v2.1.333 on 2026-12-01 (the `slides` registration's model-invocation flag); the inventory's name-based extraction misses it because the name is a variable (docs_only) (2026-12-01)
- **Recheck trigger:** a Claude Code release makes the `slides` registration model-invocable, renames or removes it, or changes what it publishes (verified 2026-12-01)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes

### `steward` → `source-control:pull-request`

- **Verdict:** `defer`: Undetermined until the owner trials it on a pull request: watching an open pull request for checks, conflicts and comments overlaps the pull-request skill's monitor and watch-handoff routing; the ship command now has a docs page, but the five ordered tests still need that trial, and the surface registers only behind a feature gate. Its alias is `ship:steward`.
- **Integration:** `route`
- **Native surface:** `steward` (bundled skill; markers: gated, model-invocation-disabled)
- **Our component:** `source-control:pull-request` (skill)
- **Evidence:**
  - `steward` registered as a bundled skill behind a feature gate, off under CLAUDE_CODE_DISABLE_SHIP and never under CLAUDE_CODE_REMOTE (Claude Code 2.1.332 binary)
  - user-typed only: the skill text says "Never call it yourself: only a line that the user types starts it"
  - verdict direction: plugins/harness-ops/skills/audit-native-overlap/reference/choosing-a-verdict.md
  - commands page, read 2026-11-30 against Claude Code 2.1.333: lists /steward as a bundled skill and links the ship command page (https://code.claude.com/docs/en/ship-command)
  - boundary: the pull-request skill's Boundary section names /ship and /steward as user-typed and not routed to; boundary_section stays false while the verdict is defer
- **Observation:** extraction: extracted from binary v2.1.332 on 2026-11-27 (feature-gated bundled-skill registrations) (2026-11-27)
- **Recheck trigger:** a Claude Code release changes the `steward` roster entry, its `ship:steward` alias or its feature gate, or the /steward and /ship trial issue records a result (verified 2026-11-27)
- **Baked:** description phrase no · Boundary section no · Native step no · suggest sentence no

### `update-config` → `harness-config:audit`

- **Verdict:** `complementary`: The bundled skill writes settings.json on request (hooks, permissions, env vars); ours audits configuration for correctness, security, and drift, report-only unless --fix. Make a change versus audit what exists. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `update-config` (bundled skill; markers: none)
- **Our component:** `harness-config:audit` (skill)
- **Evidence:**
  - `update-config` present in the extraction as bundled-skill
  - native description: Use this skill to configure the Claude Code harness via settings.json. Automated behaviors ("from now on when X", "each time X", "whenever X", "before/after X") require hooks configured in settings.json - the harness executes these, not Claude, so memory/preferences cannot fulfill them. Also use for: permissions ("allow X", "add permission", "move permission to"), env vars ("set X=Y"), hook troubleshooting, or any changes to settings.json/settings.local.json files. Examples: "allow npm commands", "add bq permission to global settings", "move permission to user settings", "set DEBUG=true", "when claude stops show X". For simple settings like theme/model, suggest the /config command.
  - invocation mode (2026-09-29, Claude Code 2.1.284): model-invocable and user-invocable
  - detect: human-added pair, not emitted at threshold 0.30 / top-k 3 (discovery score 0.2957)
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes the bundled `update-config` skill, changes what it writes, or changes its invocability (verified 2026-09-29)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `update-config` → `harness-config:audit-automation-gaps`

- **Verdict:** `complementary`: audit-automation-gaps decides which automations a repository should add; its --implement phase then writes them, and some of those writes are settings edits (hook entries, permission rules, MCP toggles). Those settings edits now go through the bundled update-config skill when it resolves, the same split harness-config:audit already uses for --fix; skill, agent, script and .mcp.json files are still written directly. harness-config:audit owns the plugin's description phrase and Boundary for update-config; this skill's Boundary points at it (owner ruling A6, 2026-11-30).
- **Integration:** `route`
- **Native surface:** `update-config` (bundled skill; markers: none)
- **Our component:** `harness-config:audit-automation-gaps` (skill)
- **Evidence:**
  - `update-config` present in the v2.1.333 extraction as bundled-skill, model- and user-invocable
  - harness-config:audit Phase 5 already routes each confirmed settings edit through update-config (plugins/harness-config/skills/audit/SKILL.md, Boundary section)
  - audit-automation-gaps Phase 4 step 4 implemented chosen items with no named path for settings edits (plugins/harness-config/skills/audit-automation-gaps/SKILL.md, Phase 4)
  - REPORT.md row A6 of the native-surface review
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction of the installed native build; integrity degraded: the bundled_skills and builtin_plugins lanes are floors, plugin_backed ok) (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes the bundled `update-config` skill, or narrows which settings files it edits (verified 2026-12-01)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no

### `verify` → `verification:confirm`

- **Verdict:** `complementary`: The bundled skill exercises a change end to end and observes behavior, bootstrapping a project verify skill when none exists; ours runs the mechanical prerequisite and then outcome verification against the plan or intent by change type. Its registration disables model invocation, so ours suggests it. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `suggest`
- **Native surface:** `verify` (bundled skill; markers: model-invocation-disabled)
- **Our component:** `verification:confirm` (skill)
- **Evidence:**
  - `verify` present in the extraction as bundled-skill
  - markers: model-invocation-disabled
  - native description: Verify that a code change actually does what it's supposed to by exercising it end-to-end and observing behavior - drive the affected flow, not just tests or typecheck. Run before committing nontrivial changes; bootstraps this repo's project verify skill if none exists yet. Don't invoke it on a diff that only touches tests, docs, or other code with no runtime surface to drive (a change to product source always has one) - there's nothing to observe.
  - invocation mode (2026-09-29, Claude Code 2.1.284): user-invocable only, model invocation disabled (`model_invocable` undetermined at this build, `disable_model_invocation: true` read instead)
  - detect: origin discovered, score 0.3204, invocable_by user-only, recommended integration suggest
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes the bundled `verify` skill, changes what it bootstraps, or makes it model-invocable (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence yes
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

## Bundled workflows

### `deep-research` → `discovery:research`

- **Verdict:** `complementary`: The bundled workflow answers one question with a cited, cross-checked report; ours researches with source tiers and a coverage ledger, splits a multi-topic ask across researchers, and grades a RESEARCH.md a later stage reads. Its 2.1.333 registration is model-invocable, so the deep tier launches it for one question whose reader is the person, when the Workflow tool's opt-in rules allow it and the run is attended; every other deep ask keeps our path (owner ruling A18, 2026-11-30).
- **Integration:** `route`
- **Native surface:** `deep-research` (bundled workflow; markers: none)
- **Our component:** `discovery:research` (skill)
- **Evidence:**
  - `deep-research` present in the v2.1.333 extraction as bundled-workflow, model- and user-invocable
  - native description: Deep research harness - fan-out web searches, fetch sources, adversarially verify claims, synthesize a cited report.
  - docs (workflows, Bundled workflows, read 2026-12-01): requires the WebSearch tool; the page does not say who may start it
  - REPORT.md row A18 of the native-surface review
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction of the installed native build; integrity degraded: the bundled_skills and builtin_plugins lanes are floors, plugin_backed ok) (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes the bundled `deep-research` workflow, changes its phases, or disables its model invocation (verified 2026-12-01)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no

## Plugin-backed built-ins

### `cc-plugin-agents-md` → `instruction-placement:migrate`

- **Verdict:** `complementary`: Different jobs on the same file. The built-in `cc-plugin-agents-md` plugin is how Claude Code loads AGENTS.md as project instructions where no CLAUDE.md exists (the memory page's built-in `agents-md` plugin, `agents-md@builtin`; its gate default is extraction evidence below, not a documented fact); instruction-placement:migrate moves a repository's instruction content into AGENTS.md and keeps a one-line CLAUDE.md shim while the shim is what makes it load. The plugin is the loading mechanism the migration's shim decisions are judged against, not a replacement for the migration. Route: nothing invokes a plugin, so the migration reads the plugin's state (enabled in /plugin, the instructionFiles option) rather than calling it. Ruled 2026-10-01 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `cc-plugin-agents-md` (plugin-backed built-in; markers: gated)
- **Our component:** `instruction-placement:migrate` (skill)
- **Evidence:**
  - `cc-plugin-agents-md` present in the extraction as plugin-backed-builtin (the `builtin_plugins` lane), aliases: agents-md
  - markers: gated; gate flag `tengu_agents_md_mod`, default true; loaded unconditionally; default_enabled true (absent-default); declares userConfig
  - native description: AGENTS.md as project instructions: by default loaded where the project has no CLAUDE.md; by its instructionFiles option, loaded beside CLAUDE.md, left out, or with the project instructions dropped
  - our description: Move instruction content to AGENTS.md as the one content home, keeping a one-line CLAUDE.md shim while a shim is what makes it load
  - hand-seeded pair (canonical-pairs.json); not discovered by detect at the default threshold
- **Observation:** extraction: extracted from binary v2.1.287 on 2026-10-01 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals; `cc-plugin-agents-md` read in the builtin_plugins lane) (2026-10-01)
- **Recheck trigger:** an extraction stops reporting `cc-plugin-agents-md` in the builtin_plugins lane, reads its `tengu_agents_md_mod` gate default as false, or the plugin gains a skill or command; or the memory page changes which sessions read AGENTS.md directly (verified 2026-10-01)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `cc-plugin-easel` → `visualization:visualize`

- **Verdict:** `complementary`: Partial overlap, kept. The built-in `cc-plugin-easel` mod gives Claude a chart tool and draws charts under time-series MCP results; visualization:visualize picks a visual form and medium for any conversation content (mermaid, tables, hand-authored SVG/CSS charts, ASCII, rich pages), of which a quantity chart is one form. The mod covers only that chart form and only where it loads: it needs a claude.ai subscription, Claude Code v2.1.321 or later (v2.1.326 on Team and Enterprise) and macOS or Linux outside WSL, and its automatic charts can be turned off in /config, so it is not routable everywhere. Route: where the mod resolves, a request for a chart of quantities can go to its chart tool; every other form stays with this skill. Ruled 2026-11-21 by owner direction ('go w/ recommendations' to option (a), keep the skill and record easel as a partial overlap; melodic-software/architecture#148).
- **Integration:** `route`
- **Native surface:** `cc-plugin-easel` (plugin-backed built-in; markers: gated)
- **Our component:** `visualization:visualize` (skill)
- **Evidence:**
  - `cc-plugin-easel` present in the extraction as plugin-backed-builtin (the `builtin_plugins` lane), aliases: easel
  - markers: gated; gate flag `tengu_joyful_otter`, default false; load conditional; default_enabled true (absent-default); declares userConfig; hooks module on session.start, session.attach, prompt.section, tool.call, ui.render; no skills, agents or commands
  - native description: Draws charts in the transcript: a chart tool for Claude, and automatic charts for MCP results that are metrics over time
  - docs: https://code.claude.com/docs/en/plugins/mods/overview.md, sections 'Mods built into Claude Code' and 'Check the charts mod requirements', read 2026-11-21 (HTTP 200, sha256 5a4b5ffd892271c8): requirements are a claude.ai subscription, v2.1.321 or later (v2.1.326 for Team and Enterprise), macOS or Linux outside WSL; turn off in /plugin, or only the automatic charts via Auto charts in /config
  - our description: Decide the best visual form and medium for what is in the conversation right now, then render it (a mermaid diagram, a markdown table, a hand-authored SVG/CSS chart, ASCII/Unicode art, code-shape sketches, or a rich rendered page)
  - changelog item 2.1.330-002, handed off by the v2.1.330 changelog apply run (melodic-software/claude-code-plugins#17713, #17830)
- **Observation:** extraction: extracted from binary v2.1.330 on 2026-11-21 (the /harness-ops:inventory --binary-only extraction of the installed native build; `cc-plugin-easel` read in the builtin_plugins lane; that lane reported components of cc-plugin-hipaa-default and claude-platform as floors, not easel's) (2026-11-21)
- **Recheck trigger:** an extraction stops reporting `cc-plugin-easel` in the builtin_plugins lane, reads its `tengu_joyful_otter` gate default as true or drops the gate, or the mod gains a skill or command; or the mods overview page changes the charts mod's requirements or what it draws (verified 2026-11-21)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `claude-platform` → `discovery:read-docs`

- **Verdict:** `complementary`: The built-in plugin gives the model tools to search and read the platform.claude.com developer docs; ours reads one named page from any vendor through the shared lookup and cache, checks it against raw bytes, and marks what the page does not state. They share a job only on platform.claude.com pages. Route: for such a page, prefer the claude-platform tools when they resolve in this session; keep read-docs for raw-byte verification and silences. Ruled 2026-12-01 by owner direction ('go with recommendations', native-surface review interview Q10, REPORT.md row D2).
- **Integration:** `route`
- **Native surface:** `claude-platform` (plugin-backed built-in; markers: gated)
- **Our component:** `discovery:read-docs` (skill)
- **Evidence:**
  - `claude-platform` present in the extraction as plugin-backed-builtin (the `builtin_plugins` lane), id claude-platform@builtin, version 0.1.0
  - markers: gated; load conditional; mcp_servers present; partial fields default_enabled, gate_flags, skills, so its component list is a floor and it may also ship skills
  - native description: Connects Claude to the Claude Platform developer docs (platform.claude.com) so it can search and read them while building with the Claude API (/claude-api)
  - invocation: model-only (MCP tools)
  - docs: no code.claude.com page describes it (search 2026-12-02)
  - our description (abridged): Read an upstream docs page through the shared docs lookup and cache, with the page's silences marked and inference kept apart; model-invocable
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory --binary-only extraction of the installed native build; builtin_plugins lane degraded: claude-platform among the built-in plugins whose component lists are floors) (2026-12-01)
- **Recheck trigger:** an extraction stops reporting `claude-platform` in the builtin_plugins lane, resolves its skills or gate flags, or a docs page starts describing it; or its tools stop covering platform.claude.com page reads (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `security-review` → `review:quality-gate`

- **Verdict:** `complementary`: The plugin-backed command is a single security pass over the session's current branch with no target; quality-gate's security mode dispatches a diff-scoped security-reviewer grounded in the project's standards and folds P1-P5 findings into the gate's report. Running the native pass first adds an independent second reading at no routing cost; the mode keeps its reviewer and skips the native pass whenever the diff under review is not the session's own branch.
- **Integration:** `wrap`
- **Native surface:** `security-review` (plugin-backed built-in; markers: none)
- **Our component:** `review:quality-gate` (skill)
- **Evidence:**
  - the v2.1.333 extraction's `plugin_backed` map reports {"security-review": "security-review"}
  - REPORT.md row D4 of the native-surface review: quality-gate security mode can run /security-review as its first pass
  - the command takes no target argument (the `/security-review` row of commands#all-commands, read 2026-12-01)
  - invocation mode (2026-12-01, Claude Code 2.1.333): the session's skill listing carries `security-review` with its description, so the Skill tool reaches it; it takes no argument
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction of the installed native build; integrity degraded: the bundled_skills and builtin_plugins lanes are floors, plugin_backed ok) (2026-12-01)
- **Recheck trigger:** an extraction stops reporting `security-review` under `plugin_backed`, or the command gains a target argument (verified 2026-12-01)
- **Baked:** description phrase yes · Boundary section yes · Native step yes · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `security-review` → `review:security-review`

- **Verdict:** `complementary`: The native side is not a bundled skill at all. The extraction reports it under `plugin_backed`, backed by the `security-review` plugin, and it runs in-session over the change at hand. review:security-review is the CI lane a reusable workflow invokes for a pull request, targeting logic, trust-boundary, and Actions findings static analysis misses. Reading the wrong extraction key is the failure this row exists to prevent: under `builtin_commands` the surface looks absent. The row stays route because the CI lane runs a pinned workflow in another repository whose tool roster this repository does not control, and the native command diffs against `origin/HEAD`, which that checkout does not provide. `allowed-tools` does not decide reach.
- **Integration:** `route`
- **Native surface:** `security-review` (plugin-backed built-in; markers: none)
- **Our component:** `review:security-review` (skill)
- **Evidence:**
  - `security-review` present in the extraction as plugin-backed-builtin
  - the extraction's `plugin_backed` map reports {"security-review": "security-review"}; the name appears in neither `builtin_commands` nor `bundled_skills`
  - our description: CI security-review lane for a GitHub pull request. Logic, trust-boundary, and Actions security findings static analysis misses
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals; `security-review` read in the plugin_backed lane) (2026-09-29)
- **Recheck trigger:** an extraction stops reporting `security-review` under `plugin_backed`: it moves into the bundled-skill or built-in-command lane, or its backing plugin name changes (re-verified 2026-09-11: the installed 2.1.263 binary registers it plugin-backed and the commands page gives the row no Skill label; the skill's reference/bundled-security-review.md carries the record) (verified 2026-09-11)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `security-review` → `review:security-reviewer`

- **Verdict:** `complementary`: The plugin-backed built-in analyzes the current branch's changes for security vulnerabilities in a session; the agent is a dispatched cross-ecosystem security reviewer for logic flaws and architectural gaps. Agents are registry rows only: the routing line belongs at the dispatching skill. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `security-review` (plugin-backed built-in; markers: none)
- **Our component:** `review:security-reviewer` (agent)
- **Evidence:**
  - `security-review` present in the extraction as plugin-backed-builtin
  - invocation mode (2026-09-29, Claude Code 2.1.284): not recorded by the extraction for this lane
  - detect: origin discovered, score 0.8379, invocable_by unknown, recommended integration None
  - docs cross-check (commands reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.284 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, counts are totals) (2026-09-29)
- **Recheck trigger:** a Claude Code release moves `security-review` out of the plugin-backed lane, renames it, or changes what it reviews (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section no · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

## Built-in subagents

### `Explore` → `discovery:explore`

- **Verdict:** `complementary`: The built-in agent locates code and returns excerpts, one-shot and convention-blind; ours runs a persisted, resumable exploration that writes EXPLORE.md, and uses the built-in agent as its locate-tier scout. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `Explore` (built-in subagent; markers: gated)
- **Our component:** `discovery:explore` (skill)
- **Evidence:**
  - `Explore` present in the extraction as builtin-agent
  - markers: gated
  - native description: Fast read-only search agent for locating code. Use it to find files by pattern (eg. "src/components/**/*.tsx"), grep for symbols or keywords (eg. "API endpoints"), or answer "where is X defined / which files reference Y." Do NOT use it for code review, design-doc auditing, cross-file consistency checks, or open-ended analysis — it reads excerpts rather than whole files and will miss content past its read window. When calling, specify search breadth: "quick" for a single targeted lookup, "medium" for moderate exploration, or "very thorough" to search across multiple locations and naming conventions. <!-- ai-slop-ignore: verbatim native text -->
  - disallowed tools: Agent, Artifact, ArtifactComments, ArtifactData, ArtifactCheck, ExitPlanMode, Edit, Write, NotebookEdit; omits CLAUDE.md
  - invocation mode (2026-09-29, Claude Code 2.1.285): model-invocable and user-invocable; roster conditional
  - detect: origin discovered, score 0.5706, invocable_by model+user, recommended integration route
  - docs cross-check (sub-agents page, 2026-09-29): documented as a built-in subagent; removable with CLAUDE_CODE_DISABLE_EXPLORE_PLAN_AGENTS
- **Observation:** extraction: extracted from binary v2.1.285 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, degraded overall only because 2.1.285 is past the extractor's last validated build 2.1.284, so counts are floors) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes the built-in `Explore` agent, lets it write files or read CLAUDE.md, or changes its gating (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `Explore` → `discovery:explorer`

- **Verdict:** `complementary`: The built-in agent locates code and returns excerpts; this agent runs the full /discovery:explore workflow and persists EXPLORE.md. Agents are registry rows only: the routing line belongs at the dispatching skill, /discovery:explore. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `Explore` (built-in subagent; markers: gated)
- **Our component:** `discovery:explorer` (agent)
- **Evidence:**
  - `Explore` present in the extraction as builtin-agent
  - markers: gated
  - native description: Fast read-only search agent for locating code. Use it to find files by pattern (eg. "src/components/**/*.tsx"), grep for symbols or keywords (eg. "API endpoints"), or answer "where is X defined / which files reference Y." Do NOT use it for code review, design-doc auditing, cross-file consistency checks, or open-ended analysis — it reads excerpts rather than whole files and will miss content past its read window. When calling, specify search breadth: "quick" for a single targeted lookup, "medium" for moderate exploration, or "very thorough" to search across multiple locations and naming conventions. <!-- ai-slop-ignore: verbatim native text -->
  - invocation mode (2026-09-29, Claude Code 2.1.285): model-invocable and user-invocable; roster conditional
  - detect: origin discovered, score 0.6029, invocable_by model+user, recommended integration route
  - docs cross-check (sub-agents page, 2026-09-29): documented as a built-in subagent
- **Observation:** extraction: extracted from binary v2.1.285 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, degraded overall only because 2.1.285 is past the extractor's last validated build 2.1.284, so counts are floors) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes the built-in `Explore` agent, lets it write files, or changes its gating (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section no · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `Plan` → `planning:plan`

- **Verdict:** `complementary`: The built-in agent returns a read-only implementation approach to its caller and cannot write files; ours produces a stress-tested, approval-gated plan persisted as PLAN.md for a cleared session. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `Plan` (built-in subagent; markers: gated)
- **Our component:** `planning:plan` (skill)
- **Evidence:**
  - `Plan` present in the extraction as builtin-agent
  - markers: gated
  - native description: Software architect agent for designing implementation plans. Use this when you need to plan the implementation strategy for a task. Returns step-by-step plans, identifies critical files, and considers architectural trade-offs.
  - disallowed tools: Agent, Artifact, ArtifactComments, ArtifactData, ArtifactCheck, ExitPlanMode, Edit, Write, NotebookEdit; omits CLAUDE.md
  - invocation mode (2026-09-29, Claude Code 2.1.285): model-invocable and user-invocable; roster conditional
  - detect: origin discovered, score 0.6849, invocable_by model+user, recommended integration route
  - docs cross-check (sub-agents page, 2026-09-29): documented as a built-in subagent used during plan mode to gather context before presenting a plan
- **Observation:** extraction: extracted from binary v2.1.285 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, degraded overall only because 2.1.285 is past the extractor's last validated build 2.1.284, so counts are floors) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes the built-in `Plan` agent, lets it write files, or changes its gating (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `claude-code-guide` → `discovery:read-docs`

- **Verdict:** `complementary`: The built-in agent answers 'how do I' questions about Claude Code, the Agent SDK and the Claude API; ours reads one named upstream page and grounds the answer in that page's text with silences marked. Route: plain Claude Code Q&A with no citation need goes to the claude-code-guide agent when it resolves in this session; read-docs stays for verified, cited reads. Ruled 2026-12-01 by owner direction ('go with recommendations', native-surface review interview Q10, REPORT.md row D7).
- **Integration:** `route`
- **Native surface:** `claude-code-guide` (built-in subagent; markers: gated)
- **Our component:** `discovery:read-docs` (skill)
- **Evidence:**
  - `claude-code-guide` present in the extraction as builtin-agent
  - markers: gated; roster conditional; model haiku; permission mode dontAsk
  - native description: Use this agent when the user asks questions ("Can Claude...", "Does Claude...", "How do I...") about Claude Code, the Claude Agent SDK, the Claude API, Claude Tag, and claude plugin eval
  - invocation mode (2026-12-01, Claude Code 2.1.333): model-invocable and user-invocable
  - docs cross-check (sub-agents page, Built-in subagents section): documented as a built-in subagent for questions about Claude Code features
  - our description (abridged): Read an upstream docs page through the shared docs lookup and cache, with the page's silences marked and inference kept apart; model-invocable
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory --binary-only extraction of the installed native build; builtin_agents lane ok; overall degraded because 2.1.333 is past the extractor's last validated build 2.1.318) (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes the built-in `claude-code-guide` agent, makes it model-disabled, or narrows its job; or the sub-agents page's Built-in subagents section changes it (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

## Built-in tools

### `ClaudeDesign` → `prototype:explore-directions`

- **Verdict:** `complementary`: The built-in tool reads and writes files in an existing claude.ai/design project; ours builds throwaway variants as a local HTML mockup by default, or on the real stack on request, and keeps only the winning-variant key. When the person names or links an existing claude.ai/design project, or asks for the work to go into one, and the tool resolves in this session, use the tool; otherwise this skill builds its variants as today. Distinct from the bundled `design` skill row, which creates a new Design artifact and is user-only. Ruled 2026-09-30 by the operator: route rows with Boundary, because the tool is in the shipped binary and model-usable, documented or not.
- **Integration:** `route`
- **Native surface:** `ClaudeDesign` (built-in tool; markers: gated)
- **Our component:** `prototype:explore-directions` (skill)
- **Evidence:**
  - `ClaudeDesign` present in the 2.1.285 extraction's builtin_tools lane as builtin-tool: user-facing name 'Claude Design', model_invocable true, user_invocable false, gated true, deferred false; search hint 'work with Claude Design (claude.ai/design) projects'
  - description unresolved in the extraction (description_source 'unresolved', listed under integrity.undetermined.description_unresolved); a separate PR fixes the extractor; a targeted string search of the 2.1.285 binary (2026-09-30) reads the description 'Work with Claude Design (claude.ai/design)', then an em dash, then 'a collaborative canvas for decks, prototypes, landing pages, and UI mockups backed by your team's design system.'
  - operations in the same binary (string search 2026-09-30): list, get_project, write_files, create_support_js, copy_files, finalize_plan (returns a plan_token), list_members, get_conversation; a write needs a one-time interactive durable project approval or a finalize_plan plan_token; writes are denied in subagents, non-interactive sessions, and plan mode without a plan_token
  - docs cross-check (tools reference, 2026-09-29): undocumented
  - our Boundary: 'When the built-in `ClaudeDesign` tool resolves in this session and the person names or links an existing claude.ai/design project, or asks for the work to go into one, use that tool for the project's files'; the description carries the same condition
- **Observation:** extraction: extracted from binary v2.1.285 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; builtin_tools lane integrity ok, degraded overall only because 2.1.285 is past the extractor's last validated build 2.1.284), with a targeted string search of the same binary on 2026-09-30 for the unresolved description and the operations (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes the built-in `ClaudeDesign` tool, makes it user-only or not model-invocable, changes its description or operations, drops or changes the write-approval gate, or the tools reference starts documenting it (verified 2026-09-30)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `ClaudeDesign` → `visualization:visualize`

- **Verdict:** `complementary`: The built-in tool reads and writes files in an existing claude.ai/design project; ours picks a visual form and medium and renders its own output (inline, a local file, or a published Artifact). When the person names or links an existing claude.ai/design project, or asks for the work to go into one, and the tool resolves in this session, use the tool; otherwise this skill renders its own output as today. Same surface as the explore-directions row, sibling component; distinct from the bundled `design` skill row, which creates a new Design artifact and is user-only. Ruled 2026-09-30 by the operator: route rows with Boundary, because the tool is in the shipped binary and model-usable, documented or not.
- **Integration:** `route`
- **Native surface:** `ClaudeDesign` (built-in tool; markers: gated)
- **Our component:** `visualization:visualize` (skill)
- **Evidence:**
  - `ClaudeDesign` present in the 2.1.285 extraction's builtin_tools lane as builtin-tool: user-facing name 'Claude Design', model_invocable true, user_invocable false, gated true, deferred false; search hint 'work with Claude Design (claude.ai/design) projects'
  - description unresolved in the extraction (description_source 'unresolved', listed under integrity.undetermined.description_unresolved); a separate PR fixes the extractor; a targeted string search of the 2.1.285 binary (2026-09-30) reads the description 'Work with Claude Design (claude.ai/design)', then an em dash, then 'a collaborative canvas for decks, prototypes, landing pages, and UI mockups backed by your team's design system.'
  - operations in the same binary (string search 2026-09-30): list, get_project, write_files, create_support_js, copy_files, finalize_plan (returns a plan_token), list_members, get_conversation; a write needs a one-time interactive durable project approval or a finalize_plan plan_token; writes are denied in subagents, non-interactive sessions, and plan mode without a plan_token
  - docs cross-check (tools reference, 2026-09-29): undocumented
  - our Boundary: 'When the built-in `ClaudeDesign` tool resolves in this session and the person names or links an existing claude.ai/design project, or asks for the work to go into one, use that tool for the project's files'; the description carries the same condition
- **Observation:** extraction: extracted from binary v2.1.285 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; builtin_tools lane integrity ok, degraded overall only because 2.1.285 is past the extractor's last validated build 2.1.284), with a targeted string search of the same binary on 2026-09-30 for the unresolved description and the operations (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes the built-in `ClaudeDesign` tool, makes it user-only or not model-invocable, changes its description or operations, drops or changes the write-approval gate, or the tools reference starts documenting it (verified 2026-09-30)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `EnterWorktree` → `source-control:worktree`

- **Verdict:** `complementary`: The built-in tool creates a worktree by name in the in-repo `.claude/worktrees/`, or switches the session into an existing worktree by path; ours creates the worktree at an external root through its helper (never by name, to keep worktrees out of the repository) and then enters it with `EnterWorktree(path:)`, and also owns status, cleanup, and audit. Entering an existing worktree also goes through ours, which runs its claim check before `EnterWorktree(path:)`: the tool refuses only a lock in Claude Code's own form naming a live process, while the claim check also reads this plugin's session claims and stops on an unclaimed worktree. Ruled 2026-10-01 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `EnterWorktree` (built-in tool; markers: none)
- **Our component:** `source-control:worktree` (skill)
- **Evidence:**
  - `EnterWorktree` present in the 2.1.285 extraction's builtin_tools lane as builtin-tool: user-facing name 'Creating worktree', model_invocable true, user_invocable false, gated false, deferred true; search hint 'create an isolated git worktree and switch into it'
  - native description: Creates an isolated worktree (via git or configured hooks) and switches the session into it
  - detect: origin discovered, score 0.4339, invocable_by model-only, recommended integration route
  - docs cross-check (tools reference, 2026-10-01): documented; 'Pass a `path` to switch into an existing worktree instead of creating a new one'
  - our skill already calls the tool: `create` ends with `EnterWorktree(path: "<printed-path>")` and never falls back to `EnterWorktree(name:)`
- **Observation:** extraction: extracted from binary v2.1.285 on 2026-10-01 (the /harness-ops:inventory extraction of the installed native build; builtin_tools lane integrity ok, degraded overall only because 2.1.285 is past the extractor's last validated build, so counts are floors) (2026-10-01)
- **Recheck trigger:** a Claude Code release renames or removes the built-in `EnterWorktree` tool, drops its `path` argument, changes where a named worktree is created, or the tools reference stops documenting it (verified 2026-10-01)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `ExitWorktree` → `source-control:worktree`

- **Verdict:** `complementary`: The built-in tool leaves a worktree session and restores the original directory: `action: "keep"` leaves the worktree and its branch on disk, `action: "remove"` deletes both but is refused for a worktree entered by `path`, which is how ours enters, since 2.1.327 `remove` asks first when the worktree may hold unsaved work and is refused in don't-ask mode or with nobody to answer unless an allow rule, auto mode or bypass permissions mode allows it, and since 2.1.330 neither `remove` nor the worktree exit dialog deletes a worktree another running Claude Code session is working in. Leaving a worktree goes to the tool with `action: "keep"`; removal stays with ours (`cleanup`), which never passes `remove`. Ruled 2026-10-01 by operator direction on the orchestrator's recommendation; reason corrected 2026-10-01 after the binary showed the `remove` action, and 2026-11-21 for changelog items 2.1.327-131 and 2.1.330-012.
- **Integration:** `route`
- **Native surface:** `ExitWorktree` (built-in tool; markers: none)
- **Our component:** `source-control:worktree` (skill)
- **Evidence:**
  - `ExitWorktree` present in the 2.1.285 extraction's builtin_tools lane as builtin-tool: user-facing name 'Exiting worktree', model_invocable true, user_invocable false, gated false, deferred true; search hint 'exit a worktree session and return to the original directory'; gated false stays as observed: the field records whether the tool definition carries an `isEnabled` availability check (inventory.py), which the 2.1.327 removal ask, a permission ask on `remove`, does not change
  - native description: Exits a worktree session created by EnterWorktree and restores the original working directory
  - detect: origin discovered, score 0.4063, invocable_by model-only, recommended integration route
  - docs cross-check (tools reference, 2026-10-01): documented; not available to subagents that already run in their own working directory
  - our skill already names the tool: the `create` pre-flight says to use `ExitWorktree` to leave the current worktree first
  - tool schema in the 2.1.285 binary (string search 2026-10-01): `action` "keep" leaves the worktree and branch on disk, "remove" deletes both (isDestructive, user-facing name 'Cleaning up worktree') and needs `discard_changes` when work would be lost; the EnterWorktree prompt says ExitWorktree will not remove a worktree entered by `path`
  - changelog item 2.1.327-131 (https://github.com/anthropics/claude-code/blob/main/CHANGELOG.md, read 2026-11-21): 'Changed `ExitWorktree` to ask before removing a worktree that may hold unsaved work; refused in don't-ask mode or with nobody to answer, unless an allow rule, auto or bypass permissions mode allows it'; the tools reference ExitWorktree row (read 2026-11-21) names no ask; folded into #17829 from the v2.1.327 triage (melodic-software/claude-code-plugins#16982, row 6)
  - changelog item 2.1.330-012 (https://github.com/anthropics/claude-code/blob/main/CHANGELOG.md, read 2026-11-21): 'Fixed `ExitWorktree` and the worktree exit dialog deleting a worktree that another running Claude Code session was working in'; the worktrees page's 'Clean up worktrees' section (read 2026-11-21) states the exit-dialog half, not the tool's; handed off by the v2.1.330 changelog apply run (melodic-software/claude-code-plugins#17713, #17829)
- **Observation:** extraction: extracted from binary v2.1.285 on 2026-10-01 (the /harness-ops:inventory extraction of the installed native build; builtin_tools lane integrity ok, degraded overall only because 2.1.285 is past the extractor's last validated build, so counts are floors) (2026-10-01)
- **Recheck trigger:** a Claude Code release renames or removes the built-in `ExitWorktree` tool, changes its `action` values or what `remove` deletes, lets `remove` delete a worktree entered by `path` or one another running Claude Code session is working in, changes when `remove` asks or is refused, or the tools reference stops documenting it or documents the removal ask or that other-session exception (verified 2026-10-01)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `ReportFindings` → `review:quality-gate`

- **Verdict:** `complementary`: ReportFindings renders a typed findings list in the host UI; quality-gate's Step 3 report is the gate's record. In an attended single-lens run, when the tool resolves in this session, the gate also emits its verified findings through it and keeps its own report as the source of truth; unattended and CI runs never call it. Ruled 2026-12-02 by owner direction (native-surface review U15, row D30).
- **Integration:** `route`
- **Native surface:** `ReportFindings` (built-in tool; markers: none)
- **Our component:** `review:quality-gate` (skill)
- **Evidence:**
  - `ReportFindings` present in the extraction as builtin-tool (model-invocable, not user-invocable)
  - native description: Report code-review findings as a typed list so the host UI can render them. Use this only when the active code-review instructions tell you to report findings with this tool
  - docs: the tools reference lists ReportFindings as the tool that reports code-review findings as a structured list (tools-reference, read 2026-12-02)
  - REPORT.md row D30 of the native-surface review
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction of the installed native build; integrity degraded: the builtin_plugins lane is a floor, builtin_commands and builtin_tools ok) (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes `ReportFindings`, changes its input shape, or makes it user-invocable (verified 2026-12-01)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no

### `SendFeedback` → `harness-ops:known-issues`

- **Verdict:** `complementary`: The built-in tool drafts a feedback report about Claude Code and queues it locally; nothing is sent until the person reviews and sends it. known-issues files a public GitHub issue through create. When the tool resolves in this session, known-issues offers it first as the report route for a newly found Claude Code defect, since it files no public issue, and keeps create and the registry entry for every GitHub issue. Ruled 2026-12-02 by owner direction ('go with recommendations') on native-surface review row D32.
- **Integration:** `route`
- **Native surface:** `SendFeedback` (built-in tool; markers: gated)
- **Our component:** `harness-ops:known-issues` (skill)
- **Evidence:**
  - `SendFeedback` present in the 2.1.333 extraction's builtin_tools lane as builtin-tool: model_invocable true, user_invocable false, gated true
  - native description: Queue a draft feedback report about Claude Code (the product OR the model's own behavior in this session) for the user to review and send later. No feedback is sent by this tool
  - docs cross-check (tools reference, 2026-12-01): documented, with a SendFeedback tool behavior section (drafts under ~/.claude/feedback/drafts/, left out under Zero Data Retention and HIPAA configurations); the changelog names the feedbackDrafts setting that turns it off
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction of the installed native build used by the native-surface review), with its docs cross-check (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes the `SendFeedback` tool, makes it send without the person's review, or changes what turns it off (verified 2026-12-01)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `SendUserFile` → `education:illustrate`

- **Verdict:** `complementary`: The built-in tool sends a file to the person's device; ours builds the record and the page and gives their paths (or publishes the page when the medium resolver says so). When a page was built, the resolver decided no medium, and the tool resolves in this session, ours also sends the page with it (display render); a resolved medium whose publishes is false keeps the page on the machine, and a published page is not sent again. Ruled by the owner's 'go with recommendations' on native-surface review U15 (REPORT.md row D34).
- **Integration:** `route`
- **Native surface:** `SendUserFile` (built-in tool; markers: gated)
- **Our component:** `education:illustrate` (skill)
- **Evidence:**
  - `SendUserFile` present in the 2.1.333 extraction's builtin_tools lane as builtin-tool: model_invocable true, user_invocable false, gated true; description 'Send one or more files to the user'; search hint 'deliver files (screenshots, reports, artifacts) to the user'
  - docs cross-check (tools reference, read live 2026-12-02): documented; its row says the tool sends files to the person's device with an optional caption and a `display` input (`render`, `attach`, or client choice by file type), available when a Remote Control client is connected or in a cloud session, and not on Amazon Bedrock, Google Cloud's Agent Platform, or Microsoft Foundry
  - our route: SKILL.md Step 4 and its Boundary section
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction of the installed native build), cross-checked against the live tools reference on 2026-12-02 (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes the built-in `SendUserFile` tool, makes it not model-invocable, changes its `display` input, or the tools reference row changes where it is available (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `SendUserFile` → `education:quiz-me`

- **Verdict:** `complementary`: The built-in tool sends a file to the person's device; ours writes the report to the retained library and gives its path. When the tool resolves in this session, ours also sends the report with it (display render); the library copy stays the one recall reads. Ruled by the owner's 'go with recommendations' on native-surface review U15 (REPORT.md row D34).
- **Integration:** `route`
- **Native surface:** `SendUserFile` (built-in tool; markers: gated)
- **Our component:** `education:quiz-me` (skill)
- **Evidence:**
  - `SendUserFile` present in the 2.1.333 extraction's builtin_tools lane as builtin-tool: model_invocable true, user_invocable false, gated true; description 'Send one or more files to the user'; search hint 'deliver files (screenshots, reports, artifacts) to the user'
  - docs cross-check (tools reference, read live 2026-12-02): documented; its row says the tool sends files to the person's device with an optional caption and a `display` input (`render`, `attach`, or client choice by file type), available when a Remote Control client is connected or in a cloud session, and not on Amazon Bedrock, Google Cloud's Agent Platform, or Microsoft Foundry
  - our route: SKILL.md 'Retention mechanics' Delivery bullet and its Boundary section
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction of the installed native build), cross-checked against the live tools reference on 2026-12-02 (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes the built-in `SendUserFile` tool, makes it not model-invocable, changes its `display` input, or the tools reference row changes where it is available (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `SendUserFile` → `education:teach`

- **Verdict:** `complementary`: The built-in tool sends a file to the person's device; ours writes the lesson file or primer page, hands back its path, and offers a local open command only on a host with a display. When the tool resolves in this session, ours also sends the lesson file or primer page with it (display render), on any host, so a learner on Remote Control or in a cloud session gets the page instead of a path they cannot open; a resolved medium whose publishes is false keeps the lesson on the machine. Ruled by the owner's 'go with recommendations' on native-surface review U15 (REPORT.md row D34).
- **Integration:** `route`
- **Native surface:** `SendUserFile` (built-in tool; markers: gated)
- **Our component:** `education:teach` (skill)
- **Evidence:**
  - `SendUserFile` present in the 2.1.333 extraction's builtin_tools lane as builtin-tool: model_invocable true, user_invocable false, gated true; description 'Send one or more files to the user'; search hint 'deliver files (screenshots, reports, artifacts) to the user'
  - docs cross-check (tools reference, read live 2026-12-02): documented; its row says the tool sends files to the person's device with an optional caption and a `display` input (`render`, `attach`, or client choice by file type), available when a Remote Control client is connected or in a cloud session, and not on Amazon Bedrock, Google Cloud's Agent Platform, or Microsoft Foundry
  - our route: context/lessons.md 'Open-lesson affordance' and the primer bullet, plus the SKILL.md Boundary section
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory extraction of the installed native build), cross-checked against the live tools reference on 2026-12-02 (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes the built-in `SendUserFile` tool, makes it not model-invocable, changes its `display` input, or the tools reference row changes where it is available (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `SendUserFile` → `playbooks:repo-sweep`

- **Verdict:** `complementary`: The built-in tool sends session files to the person's device (rendered or as a download) when a Remote Control client is connected or in a cloud session; playbooks:repo-sweep plan writes its HTML selection page on this machine, opens it and prints its path. When the tool resolves in this session, plan also sends the selection page with it, rendered; the selection still comes back as the pasted repo-sweep-selection line. Owner-approved row D34 of the 2.1.333 native surface review ('go with recommendations', interview Q10); its visualization:visualize and education:teach pairs ship in their own plugins' changes.
- **Integration:** `route`
- **Native surface:** `SendUserFile` (built-in tool; markers: gated)
- **Our component:** `playbooks:repo-sweep` (skill)
- **Evidence:**
  - `SendUserFile` present in the 2.1.333 extraction's builtin_tools lane as builtin-tool: model_invocable true, user_invocable false, gated true; description 'Send one or more files to the user'; search hint 'deliver files (screenshots, reports, artifacts) to the user'
  - docs: https://code.claude.com/docs/en/tools-reference.md, the SendUserFile row of the tools table, read 2026-12-02: a `display` input (`render` or `attach`), available with a Remote Control client or in a cloud session, delivery through Anthropic-hosted infrastructure
  - our plan procedure, step 3.2: writes W/plan-page.html from render.sh --page, gives the absolute path and opens it with wslview, xdg-open or open
- **Observation:** extraction: extracted from binary v2.1.333 (the /harness-ops:inventory extraction of the installed native build; builtin_tools lane) for the 2.1.333 native surface review (2026-12-02)
- **Recheck trigger:** a Claude Code release renames or removes the built-in `SendUserFile` tool, makes it user-only, or the tools reference changes where it is available, its display options, or where delivery runs (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no

### `SendUserFile` → `visualization:visualize`

- **Verdict:** `complementary`: The built-in tool sends session files to the person's device (rendered or as a download) when a Remote Control client is connected or in a cloud session; visualization:visualize writes a local HTML page and opens it on this machine. When the tool resolves in this session, send the local page with it, rendered, as well as reporting the path; a resolved medium whose publishes is false keeps the page on the machine. Owner-approved row D34 of the 2.1.333 native surface review ('go with recommendations', interview Q10); its education:teach and playbooks:repo-sweep pairs ship in their own plugins' changes.
- **Integration:** `route`
- **Native surface:** `SendUserFile` (built-in tool; markers: gated)
- **Our component:** `visualization:visualize` (skill)
- **Evidence:**
  - `SendUserFile` present in the 2.1.333 extraction's builtin_tools lane as builtin-tool: model_invocable true, user_invocable false, gated true; description 'Send one or more files to the user'; search hint 'deliver files (screenshots, reports, artifacts) to the user'
  - docs: https://code.claude.com/docs/en/tools-reference.md, the SendUserFile row of the tools table, read 2026-12-02: a `display` input (`render` or `attach`), available with a Remote Control client or in a cloud session, delivery through Anthropic-hosted infrastructure
  - our Local-file placement step writes the page to a private temp directory, opens it with the platform opener and reports the absolute path
- **Observation:** extraction: extracted from binary v2.1.333 (the /harness-ops:inventory extraction of the installed native build; builtin_tools lane) for the 2.1.333 native surface review (2026-12-02)
- **Recheck trigger:** a Claude Code release renames or removes the built-in `SendUserFile` tool, makes it user-only, or the tools reference changes where it is available, its display options, or where delivery runs (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no

### `SetGoal` → `planning:draft-goal-condition`

- **Verdict:** `complementary`: The built-in tool sets a session goal condition, asking the person first unless their own words stated it; ours drafts that condition (lever fit, live shape, length counter). Ours always offers the paste-ready `/goal` line; when the tool resolves in this session and the condition fits the tool's own cap, ours also proposes it through the tool with `ask_user` left true, so the person still approves it. Ruled 2026-10-01 by operator direction on the orchestrator's recommendation; re-keyed from `ProposeGoal` to `SetGoal` 2026-12-01 after the rename, verdict unchanged.
- **Integration:** `route`
- **Native surface:** `SetGoal` (built-in tool; markers: gated)
- **Our component:** `planning:draft-goal-condition` (skill)
- **Evidence:**
  - `SetGoal` present in the 2.1.333 extraction's builtin_tools lane as builtin-tool: aliases ["ProposeGoal"], model_invocable true, user_invocable false, gated true, deferred true; search hint 'set a session goal condition, asking the user first (set_goal)'
  - native description: Set a session goal, a stop check that keeps Claude working until a separate evaluator confirms it is met, asking the user first unless their own words stated it
  - legacy-name map in the same binary (string search 2026-12-01): `ProposeGoal:"SetGoal"`, so the old name still resolves to the tool
  - tool schema in the same binary: `ask_user` defaults to true, and the dialog shows whatever it says while a goal is active; the condition is at most 500 columns once canonicalized for display (tabs expand, double-width characters count twice); the tool cannot clear a goal; it is refused in agent contexts, outside interactive local sessions, while plan mode is active, and when settings disable model-proposed goals
  - siblings `GetGoal` and `PauseGoal` act on a goal already set; their pairs with this skill are dismissed
  - docs cross-check (tools reference, 2026-12-01): undocumented
- **Observation:** extraction: extracted from binary v2.1.333 on 2026-12-01 (the /harness-ops:inventory --binary-only extraction of the installed native build; builtin_tools lane integrity ok), with a targeted string search of the same binary for the tool schema and refusals (2026-12-01)
- **Recheck trigger:** a Claude Code release renames or removes the built-in `SetGoal` tool or its `ProposeGoal` alias, changes its `ask_user` approval default, its condition limit, or its session restrictions, or the tools reference starts documenting it (verified 2026-12-01)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `WebFetch` → `firecrawl:firecrawl`

- **Verdict:** `complementary`: The built-in tool fetches one unprotected page and returns a small model's extraction inline; ours scrapes, crawls, or renders pages WebFetch cannot reach (anti-bot, JS) and writes the full content to disk. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `WebFetch` (built-in tool; markers: gated)
- **Our component:** `firecrawl:firecrawl` (skill)
- **Evidence:**
  - `WebFetch` present in the extraction as builtin-tool
  - markers: gated
  - search hint: fetch and extract content from a URL
  - invocation mode (2026-09-29, Claude Code 2.1.285): model-invocable, not user-invocable; deferred (loads through tool search)
  - detect: human-added pair, not emitted at threshold 0.30 / top-k 3 (discovery score 0.1829)
  - docs cross-check (tools reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.285 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, degraded overall only because 2.1.285 is past the extractor's last validated build 2.1.284, so counts are floors) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes the built-in `WebFetch` tool, stops returning a model extraction in place of the page, or gains JS rendering (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `WebSearch` → `firecrawl:firecrawl`

- **Verdict:** `complementary`: The built-in tool returns result titles and URLs inline for a quick lookup; ours searches with page content scraped and written to disk, for results worth keeping or reading in full. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation.
- **Integration:** `route`
- **Native surface:** `WebSearch` (built-in tool; markers: gated)
- **Our component:** `firecrawl:firecrawl` (skill)
- **Evidence:**
  - `WebSearch` present in the extraction as builtin-tool
  - markers: gated
  - search hint: search the web for current information
  - invocation mode (2026-09-29, Claude Code 2.1.285): model-invocable, not user-invocable; deferred (loads through tool search)
  - detect: human-added pair, not emitted at threshold 0.30 / top-k 3 (discovery score 0.1443)
  - docs cross-check (tools reference, 2026-09-29): documented
- **Observation:** extraction: extracted from binary v2.1.285 on 2026-09-29 (the /harness-ops:inventory extraction of the installed native build; integrity ok on every lane, degraded overall only because 2.1.285 is past the extractor's last validated build 2.1.284, so counts are floors) (2026-09-29)
- **Recheck trigger:** a Claude Code release renames or removes the built-in `WebSearch` tool or makes it fetch result pages (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

## Session-provided skills (observation-only)

### `morning` → `work-items:morning-brief`

- **Verdict:** `defer`: Undetermined, and deliberately so. `morning` was observed in a session roster, not in any binary extraction, so the only evidence available is two session rosters on two days, not a basis for a routing line shipped to every consumer. The overlap is real enough to record and too thin to rule on: nothing is known about what the session-provided skill reads, whether it is gh-based, or whether it exists outside the surface it was seen on. Observation-only, never baked, until an in-session capture protocol exists.
- **Integration:** `route`
- **Native surface:** `morning` (session-provided skill; markers: none)
- **Our component:** `work-items:morning-brief` (skill)
- **Evidence:**
  - `morning` is absent from this extraction. Absence from the extraction is a statement about the extraction, not the product
  - observed in this repository's cloud session roster on 2026-08-23, alongside other session-provided skills (docx, pdf, pptx, xlsx, design, artifact-*) that the local-CLI bundled roster does not carry
  - second observation (2026-09-29, Claude Code 2.1.284, a local session's own skill roster): listed as `anthropic-skills:morning`, namespaced with the other `anthropic-skills:` entries (docs, docx, pdf, pptx, xlsx, google-workspace, skill-creator, import-memory); `morning` is still absent from the v2.1.284 binary extraction's bundled-skill set, which is a floor
  - our description: prints the operator's read-only morning view for the current GitHub repo in one pass: queue-label counts, merge-ready PRs, parked decisions, loop-lane telemetry freshness
- **Observation:** live-roster: observed in a Claude Code cloud session's own skill roster (2026-08-23) and again in a local session's roster as `anthropic-skills:morning` (2026-09-29); two sessions, no repeatable capture protocol (2026-09-29)
- **Recheck trigger:** an in-session roster capture protocol lands and can observe this surface repeatably, or `morning` appears in a binary extraction's bundled-skill set (verified 2026-09-29)
- **Baked:** description phrase no · Boundary section no · Native step no · suggest sentence no

## First-party marketplace plugins

### `atlassian:spec-to-backlog` → `work-items:decompose`

- **Verdict:** `complementary`: Both turn a spec into a backlog. Our jira adapter is consume-only and creates no items, so decompose cannot publish to Jira. With a jira binding, decompose keeps slicing, classification and approval; when the source is a Confluence page, the one input that skill's workflow starts from, it routes the publish step to /atlassian:spec-to-backlog (if enabled) with the approved slices as the breakdown to keep, and any other source is reported for manual entry. Every other tracker publishes through the seam.
- **Integration:** `route`
- **Native surface:** `atlassian:spec-to-backlog` (first-party marketplace plugin; markers: none)
- **Our component:** `work-items:decompose` (skill)
- **Evidence:**
  - `/work-items:setup` provider comparison, `jira` row: the jira adapter is 'Consume-only: no ticket creation, claim, or ...'
  - the Atlassian plugin's spec-to-backlog skill description: 'convert Confluence specification documents into structured Jira backlogs with Epics and implementation tickets' (skills/spec-to-backlog/SKILL.md, installed copy read 2026-12-02)
  - REPORT.md row C46 of the native-surface review: route decompose's Jira publish step to /atlassian:spec-to-backlog (if enabled)
- **Observation:** upstream-source: atlassian/atlassian-mcp-server at commit b74220d41142fae52b4f680c805b2ab81050991a (the sha anthropics/claude-plugins-official's marketplace.json pins for the atlassian plugin, installed copy read 2026-12-02); skills/spec-to-backlog/SKILL.md (2026-12-02)
- **Recheck trigger:** the official marketplace moves the atlassian plugin past the pinned commit with changes to skills/spec-to-backlog, renames or removes that skill, or the work-items jira adapter gains create-item (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no

### `atlassian:triage-issue` → `work-items:triage`

- **Verdict:** `complementary`: Both triage bug reports. work-items:triage moves existing raw intake through its triage states; our jira adapter is consume-only and creates no items. With a jira binding, a request to create a ticket routes to /atlassian:triage-issue (if enabled), which searches Jira for duplicates and files or comments; triaging existing items stays in work-items:triage.
- **Integration:** `route`
- **Native surface:** `atlassian:triage-issue` (first-party marketplace plugin; markers: none)
- **Our component:** `work-items:triage` (skill)
- **Evidence:**
  - `/work-items:setup` provider comparison, `jira` row: the jira adapter is 'Consume-only: no ticket creation, claim, or ...'
  - the Atlassian plugin's triage-issue skill description: 'triage bug reports and error messages by searching for duplicates in Jira and offering to create new issues or add comments to existing ones' (skills/triage-issue/SKILL.md, installed copy read 2026-12-02)
  - REPORT.md row C47 of the native-surface review: in work-items:triage, route Jira ticket creation to /atlassian:triage-issue (if enabled)
- **Observation:** upstream-source: atlassian/atlassian-mcp-server at commit b74220d41142fae52b4f680c805b2ab81050991a (the sha anthropics/claude-plugins-official's marketplace.json pins for the atlassian plugin, installed copy read 2026-12-02); skills/triage-issue/SKILL.md (2026-12-02)
- **Recheck trigger:** the official marketplace moves the atlassian plugin past the pinned commit with changes to skills/triage-issue, renames or removes that skill, or the work-items jira adapter gains create-item (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no

### `claude-code-setup` → `harness-config:audit-automation-gaps`

- **Verdict:** `complementary`: Both recommend Claude Code automations for a repository. The official claude-code-setup plugin's claude-automation-recommender skill reads the codebase and suggests the top one or two automations per type, read-only, which suits a repository with no Claude Code setup yet. audit-automation-gaps proves each gap against the enforcement hierarchy with REJECT-default gated verdicts and implements approved items with --implement. Its Boundary section routes a first pass on an unconfigured repository to /claude-code-setup:claude-automation-recommender (if enabled) and keeps the gated verdicts and --implement. It never starts the plugin itself.
- **Integration:** `route`
- **Native surface:** `claude-code-setup` (first-party marketplace plugin; markers: none)
- **Our component:** `harness-config:audit-automation-gaps` (skill)
- **Evidence:**
  - upstream SKILL.md description: 'Analyze a codebase and recommend Claude Code automations (hooks, subagents, skills, plugins, MCP servers). Use when ... asks how to first set up Claude Code for a project'; body: 'This skill is read-only' and 'Recommend 1-2 of each type'
  - our description: Audit a repo's Claude Code automation vs enforcement hierarchy with PASS/REJECT/CONDITIONAL verdicts (REJECT default); --implement applies
  - REPORT.md row C48 of the native-surface review: route a first pass on a repository with no Claude Code setup to the recommender (if enabled); ours keeps the REJECT-default verdicts and --implement
- **Observation:** upstream-source: anthropics/claude-plugins-official plugins/claude-code-setup at commit 9555ab2ea7f859f614e6302923fc9a4b559c3f99 (HEAD of main, 2026-12-02; last change under the plugin fc49e6815f5562bbfd692e65ab6a9b4d7edb0a5f), skills/claude-automation-recommender/SKILL.md blob 07712a231e19c498391dd819417136c89e142b81, matching the installed 1.0.0 copy (2026-12-02)
- **Recheck trigger:** the upstream repository's default branch moves past the pinned commit with changes under plugins/claude-code-setup, or the plugin is renamed, removed or absorbed into the CLI as a bundled surface (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no

### `claude-security` → `bugs:scan`

- **Verdict:** `complementary`: Both hunt resting code, but for different defects. bugs:scan is a read-only hunt for general defects filed as intake; the official Claude Security plugin is the on-demand deep security scan of a repository, path or diff. bugs:scan keeps general defects and, for a verified security-relevant finding in resting code, recommends /claude-security:claude-security (if enabled) for that path, since /review:security-review is a pull request lane. It never starts the plugin itself.
- **Integration:** `route`
- **Native surface:** `claude-security` (first-party marketplace plugin; markers: none)
- **Our component:** `bugs:scan` (skill)
- **Evidence:**
  - upstream docs list the Claude Security plugin as the 'On demand, deep scan' stage: a scan of a repository or diff with independently reviewed findings and patches (claude-security#how-the-plugin-fits-with-other-security-tools, read 2026-12-01)
  - review:security-review describes itself as the CI security lane for a GitHub PR (plugins/review/skills/security-review/SKILL.md description)
  - REPORT.md rows A7 and A8 of the native-surface review: route bugs:scan's security-relevant findings to claude-security (if enabled) for resting code
  - the plugin's scan workflow refuses a bare call and points at /claude-security (its skill listing in a Claude Code 2.1.333 session, 2026-12-01)
- **Observation:** upstream-source: anthropics/claude-plugins-official plugins/claude-security at commit 0fbfda5a91f4adc311daca25acc99132f40f0b6e (version 0.13.1, the installed copy read 2026-12-01); skills/claude-security/SKILL.md description: 'scan the codebase (the whole repository or a scoped part of it), scan changes ...' (2026-12-01)
- **Recheck trigger:** the plugin moves past the pinned commit with changes to skills/claude-security, is renamed, removed or absorbed into the CLI as a bundled surface, or review:security-review gains a resting-code mode (verified 2026-12-01)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no

### `claude-security` → `review:quality-gate`

- **Verdict:** `complementary`: quality-gate's `security` mode is a diff-scoped review; reducing what an attacker can reach, or auditing what is reachable before login, is the Claude Security plugin's attack surface analysis. The mode names `/claude-security:attack-surface-analysis` (if enabled) beside its existing deep-scan escalation and never starts it. Ruled 2026-12-02 by owner direction (native-surface review U15, row C11).
- **Integration:** `route`
- **Native surface:** `claude-security` (first-party marketplace plugin; markers: none)
- **Our component:** `review:quality-gate` (skill)
- **Evidence:**
  - docs: an attack surface analysis examines what an attacker can reach and proposes changes to shrink it (claude-security#analyze-your-attack-surface, read 2026-12-02)
  - the attack-surface-analysis skill's description says to use it only when the user asks for such an analysis
  - REPORT.md row C11 of the native-surface review
- **Observation:** upstream-source: anthropics/claude-plugins-official plugins/claude-security at commit 0fbfda5a91f4adc311daca25acc99132f40f0b6e (version 0.13.1, the installed copy read 2026-12-02): skills/attack-surface-analysis, skills/threat-model (writes .claude-security/threat-model.md) and the claude-security skill's triage job (2026-12-02)
- **Recheck trigger:** the plugin moves past the pinned commit with changes to skills/attack-surface-analysis, skills/threat-model or the claude-security skill's triage job, or is renamed, removed or absorbed into the CLI as a bundled surface (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no

### `claude-security` → `review:security-review`

- **Verdict:** `complementary`: The CI lane reviews one pull request's diff. The Claude Security plugin owns two jobs the lane never does: an attack surface analysis that proposes changes to shrink what an attacker can reach (`/claude-security:attack-surface-analysis`), and triage of another scanner's SARIF findings against the code (`/claude-security:claude-security`). The lane names both in Related (if enabled) and starts neither. Ruled 2026-12-02 by owner direction (native-surface review U15, rows C11 and C13).
- **Integration:** `route`
- **Native surface:** `claude-security` (first-party marketplace plugin; markers: none)
- **Our component:** `review:security-review` (skill)
- **Evidence:**
  - docs list the attack surface analysis and the triage of an existing findings list as separate plugin jobs (claude-security#analyze-your-attack-surface and #triage-findings-you-already-have, read 2026-12-02)
  - the attack-surface-analysis skill's description says to use it only when the user asks for such an analysis
  - REPORT.md rows C11 and C13 of the native-surface review
- **Observation:** upstream-source: anthropics/claude-plugins-official plugins/claude-security at commit 0fbfda5a91f4adc311daca25acc99132f40f0b6e (version 0.13.1, the installed copy read 2026-12-02): skills/attack-surface-analysis, skills/threat-model (writes .claude-security/threat-model.md) and the claude-security skill's triage job (2026-12-02)
- **Recheck trigger:** the plugin moves past the pinned commit with changes to skills/attack-surface-analysis, skills/threat-model or the claude-security skill's triage job, or is renamed, removed or absorbed into the CLI as a bundled surface (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no

### `claude-security` → `review:security-reviewer`

- **Verdict:** `complementary`: The security-reviewer agent reads a project's threat-model doc when present. The Claude Security plugin's threat-model command writes `.claude-security/threat-model.md`, so the agent names that file among the ones it looks for and a model drafted there shapes our reviews too. Registry-only: an agent row is never baked. Ruled 2026-12-02 by owner direction (native-surface review U15, row C12).
- **Integration:** `route`
- **Native surface:** `claude-security` (first-party marketplace plugin; markers: none)
- **Our component:** `review:security-reviewer` (agent)
- **Evidence:**
  - docs: the threat-model command saves its draft as `.claude-security/threat-model.md` (claude-security#create-a-threat-model, read 2026-12-02)
  - REPORT.md row C12 of the native-surface review
- **Observation:** upstream-source: anthropics/claude-plugins-official plugins/claude-security at commit 0fbfda5a91f4adc311daca25acc99132f40f0b6e (version 0.13.1, the installed copy read 2026-12-02): skills/attack-surface-analysis, skills/threat-model (writes .claude-security/threat-model.md) and the claude-security skill's triage job (2026-12-02)
- **Recheck trigger:** the plugin moves past the pinned commit with changes to skills/attack-surface-analysis, skills/threat-model or the claude-security skill's triage job, or is renamed, removed or absorbed into the CLI as a bundled surface (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section no · Native step no · suggest sentence no

### `figma:figma-generate-diagram` → `visualization:visualize`

- **Verdict:** `complementary`: The official figma plugin's skill turns Mermaid into an editable FigJam diagram through the Figma MCP server; visualization:visualize picks a form and medium and renders inline, to a local page, a published Artifact or a diagram file, and has no FigJam medium. They meet only when the person asks for a diagram in FigJam: route that request to /figma:figma-generate-diagram (if enabled) and keep every other medium here. FigJam is treated as a hosted canvas, so `hosted_canvas: deny` or a medium whose publishes is false holds the route. Route, not suggest, because the skill is model-invocable. Owner-approved row C49 of the 2.1.333 native surface review ('go with recommendations', interview Q10), with the owner's integration ruling of route over the report's suggest.
- **Integration:** `route`
- **Native surface:** `figma:figma-generate-diagram` (first-party marketplace plugin; markers: none)
- **Our component:** `visualization:visualize` (skill)
- **Evidence:**
  - upstream SKILL.md (skills/figma-generate-diagram/SKILL.md) at figma/mcp-server-guide commit 43a06ff1738935ad5c3d9b0437b5373aaf45cdc3, the source the claude-plugins-official marketplace entry pins: '`generate_diagram` takes Mermaid.js syntax and produces an editable FigJam diagram'
  - invoked by the user or the model: the upstream frontmatter sets no disable-model-invocation, and its description triggers on diagram requests visualized in FigJam
  - our description: Decide the best visual form (mermaid, table, chart, sketch, page) and medium, then render
- **Observation:** upstream-source: figma/mcp-server-guide at commit 43a06ff1738935ad5c3d9b0437b5373aaf45cdc3 (pinned by the claude-plugins-official marketplace's figma entry, installed as figma 2.2.211; path confirmed by the GitHub contents API 2026-12-02) (2026-12-02)
- **Recheck trigger:** the claude-plugins-official marketplace's figma entry pins a commit with changes under skills/figma-generate-diagram, or the skill is renamed, removed, made user-only, or stops writing to FigJam (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no

### `frontend-design` → `user-interface:design`

- **Verdict:** `complementary`: The official plugin's skill imposes a distinctive aesthetic direction on new or reshaped UI; user-interface:design lets the project's own system decide look and conventions and offers a style-imposing tool such as frontend-design only as its 'Project first' principle allows, both in Step 2 and in the route filter of Step 4. No description phrase or Boundary section names it. Ruled 2026-12-02 by a session acting on owner direction ("go with recommendations", native-surface review).
- **Integration:** `route`
- **Native surface:** `frontend-design` (first-party marketplace plugin; markers: none)
- **Our component:** `user-interface:design` (skill)
- **Evidence:**
  - upstream SKILL.md (plugins/frontend-design/skills/frontend-design/SKILL.md, installed copy 1.1.1 read 2026-12-02): 'Guidance for distinctive, intentional visual design when building new UI or reshaping an existing one. Helps with aesthetic direction, typography, and making choices that don't read as templated defaults.'
  - plugins/user-interface/skills/design/SKILL.md Step 2: 'A style-imposing tool (frontend-design, design-taste-frontend, ui-ux-pro-max) is offered only as ... "Project first" allows'; Step 4 excludes those ids from routes unless 'Project first' allows one
  - REPORT.md row D54 of the native-surface review: already handled in the skill body; record the row
- **Observation:** upstream-source: anthropics/claude-plugins-official plugins/frontend-design at commit f8c5e7a1dcb71b10cb74586224b5401f3de5db28 (version 1.1.1, the installed copy read 2026-12-02) (2026-12-02)
- **Recheck trigger:** the plugin moves past the pinned commit with changes to skills/frontend-design, is renamed, removed or absorbed into the CLI as a bundled surface, or user-interface:design's 'Project first' rule changes (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section no · Native step no · suggest sentence no

### `playground` → `prototype:explore-directions`

- **Verdict:** `complementary`: Both produce a browser page with switchable controls, which is why the pair needs a recorded boundary: explore-directions varies YOUR PROJECT'S own UI (a local mockup in the app's own look by default, or the real header, data and routes on request) so you can pick a direction and throw the rest away, while a playground explores an arbitrary parameter space and hands back a prompt. Its description now routes the explorer shape to the playground skill via the playgrounds wrapper. Its opt-in review mode stays distinct too: per-screen product decisions from several reviewers on the planning interview's shared page, not a prompt returned to one user.
- **Integration:** `route`
- **Native surface:** `playground` (first-party marketplace plugin; markers: none)
- **Our component:** `prototype:explore-directions` (skill)
- **Evidence:**
  - upstream SKILL.md read at commit ed404106fcd80ba98ecb7c851e531dcb626d13b7: 'especially when the input space is large, visual, or structural and hard to express as plain text'
  - our description: builds throwaway UI variations, a few structurally different layouts (three by default) behind one route, toggled from a floating switcher
  - the baked routing clause carries the marketplace parity token so fleet parity traces it to this row
  - corpus slice: 27-resource verified map (2026-08-31)
- **Observation:** upstream-source: anthropics/claude-plugins-official at commit ed404106fcd80ba98ecb7c851e531dcb626d13b7 (HEAD of main, re-verified by fetch 2026-09-01) (2026-09-01)
- **Recheck trigger:** the upstream repository's default branch moves past the pinned commit with changes under plugins/playground, or the playground plugin is renamed, removed, or absorbed into the CLI as a bundled skill (verified 2026-09-01)
- **Baked:** description phrase yes · Boundary section yes · Native step no · suggest sentence no
- **Budget caveat:** the baked phrase may be dropped from the skill listing under budget pressure. It is the best available routing surface, not a guaranteed one

### `playground` → `visualization:visualize`

- **Verdict:** `complementary`: visualize decides the best visual FORM for conversation content and renders it; the first-party playground skill builds an interactive parameter explorer whose output returns as a prompt. The shapes meet only at 'show me this visually', so visualize's Boundary section routes explorer-shaped requests out (to the playground skill, or the playgrounds wrapper which owns install uplift and cloud delivery) and keeps every static form for itself.
- **Integration:** `route`
- **Native surface:** `playground` (first-party marketplace plugin; markers: none)
- **Our component:** `visualization:visualize` (skill)
- **Evidence:**
  - upstream SKILL.md (plugins/playground/skills/playground/SKILL.md) read at commit ed404106fcd80ba98ecb7c851e531dcb626d13b7: 'interactive controls on one side, a live preview on the other, and a prompt output at the bottom with a copy button'
  - our description: decide the best visual FORM and MEDIUM for what is in the conversation right now, then render it
  - the wrapper plugin `playgrounds` declares the cross-marketplace dependency and carries the install uplift, so the Boundary route has a landing surface in this marketplace
  - corpus slice: 27-resource verified map of the announcement article, plugin source, and implicated docs (2026-08-31)
- **Observation:** upstream-source: anthropics/claude-plugins-official at commit ed404106fcd80ba98ecb7c851e531dcb626d13b7 (HEAD of main, re-verified by fetch 2026-09-01) (2026-09-01)
- **Recheck trigger:** the upstream repository's default branch moves past the pinned commit with changes under plugins/playground, or the playground plugin is renamed, removed, or absorbed into the CLI as a bundled skill (verified 2026-09-01)
- **Baked:** description phrase no · Boundary section yes · Native step no · suggest sentence no

### `skill-creator` → `evals:design`

- **Verdict:** `complementary`: skill-creator writes and runs a skill's legacy evals/evals.json cases with its own viewer; evals:design writes `claude plugin eval` suite cases. evals:design's description routes skill-creator JSON work away, its Phase 2 leaves an existing skill-creator file alone unless asked to convert it, and it points at the upstream page for choosing between the two. Ruled 2026-12-02 by a session acting on owner direction ("go with recommendations", native-surface review).
- **Integration:** `route`
- **Native surface:** `skill-creator` (first-party marketplace plugin; markers: none)
- **Our component:** `evals:design` (skill)
- **Evidence:**
  - upstream SKILL.md (plugins/skill-creator/skills/skill-creator/SKILL.md, read 2026-12-02): 'Create new skills, modify and improve existing skills, and measure skill performance ... run evals to test a skill, benchmark skill performance with variance analysis'; it saves test cases to `evals/evals.json`
  - plugins/evals/skills/design/SKILL.md description: 'Not for theory: /evals:methodology; checks: /evals:validate or skill-creator JSON'; Phase 2: 'Leave an existing skill-creator eval file for the skill as it is unless the consumer asks to convert it' and a pointer for choosing between `claude plugin eval` and skill-creator
  - REPORT.md row D63 of the native-surface review: already routed; record the row
- **Observation:** upstream-source: anthropics/claude-plugins-official plugins/skill-creator at commit 9555ab2ea7f859f614e6302923fc9a4b559c3f99 (the installed copy read 2026-12-02) (2026-12-02)
- **Recheck trigger:** the plugin moves past the pinned commit with changes to its evals.json format or eval runner, is renamed, removed or absorbed into the CLI, or `claude plugin eval` takes over the evals.json format, or evals:design drops its skill-creator route (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section no · Native step no · suggest sentence no

### `skill-creator` → `skill-quality:check`

- **Verdict:** `complementary`: skill-creator writes and runs a skill's legacy evals/evals.json; skill-quality:check validate-evals only checks that file against a bundled schema and sends new suite cases to /evals:design and /evals:validate. It never writes or runs skill-creator cases. Ruled 2026-12-02 by a session acting on owner direction ("go with recommendations", native-surface review).
- **Integration:** `route`
- **Native surface:** `skill-creator` (first-party marketplace plugin; markers: none)
- **Our component:** `skill-quality:check` (skill)
- **Evidence:**
  - upstream SKILL.md (plugins/skill-creator/skills/skill-creator/SKILL.md, read 2026-12-02): 'Create new skills, modify and improve existing skills, and measure skill performance ... run evals to test a skill, benchmark skill performance with variance analysis'; it saves test cases to `evals/evals.json`
  - plugins/skill-quality/skills/check/SKILL.md, Action: validate-evals: 'This action reads only the skill-creator JSON file a skill may still carry'; a skill without one is reported as shipping no skill-creator file, not a failure
  - REPORT.md row D63 of the native-surface review: already routed; record the row
- **Observation:** upstream-source: anthropics/claude-plugins-official plugins/skill-creator at commit 9555ab2ea7f859f614e6302923fc9a4b559c3f99 (the installed copy read 2026-12-02) (2026-12-02)
- **Recheck trigger:** the plugin moves past the pinned commit with changes to its evals.json format or eval runner, is renamed, removed or absorbed into the CLI, or `claude plugin eval` takes over the evals.json format, or skill-quality:check drops validate-evals (verified 2026-12-02)
- **Baked:** description phrase no · Boundary section no · Native step no · suggest sentence no

## Dismissed

Pairs ruled not an overlap by a person or a session acting on the owner's recorded direction, never by an unattended run. `detect` suppresses each one until either side's fingerprint changes, then lists it again flagged "resurfaced: description changed".

| Native surface | Class | Component | Reason | As of | Date |
|---|---|---|---|---|---|
| `Agent` | builtin-tool | `docs-hygiene:write-for-agents` | The Agent tool launches a subagent; ours writes agent-consumed markdown. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `Agent` | builtin-tool | `external-agents:antigravity` | The Agent tool launches a Claude subagent; ours delegates a task to Google's Antigravity CLI as a background job. Different executors, shared words only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `Agent` | builtin-tool | `external-agents:codex` | The Agent tool launches a Claude subagent; ours delegates a task to OpenAI's Codex CLI as a background job. Different executors, shared words only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `Agent` | builtin-tool | `multi-agent:assess` | The Agent tool launches a subagent; ours decides whether a task runs as a workflow, subagents or inline and launches nothing. Complementary, not duplicated. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `Agent` | builtin-tool | `multi-agent:route` | The Agent tool launches a subagent; ours resolves which model and effort each agent role gets and launches nothing. Complementary, not duplicated. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `ArtifactComments` | builtin-tool | `code-tidying:audit-comment-residue` | ArtifactComments reads review comments left on a published Artifact page; ours flags residue in source-code comments. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `ArtifactComments` | builtin-tool | `code-tidying:remove-comments` | ArtifactComments reads review comments left on a published Artifact page; ours edits source-code comments. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `ArtifactData` | builtin-tool | `architecture:map-data` | ArtifactData serves data to a published Artifact page; ours draws an entity-relationship diagram from committed schema declarations. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `Bash` | builtin-tool | `bash-format:setup` | The Bash tool runs shell commands; ours sets up the shell-script formatter hook. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `ClaudeDesign` | builtin-tool | `evals:design` | The ClaudeDesign tool edits claude.ai/design canvas projects; ours designs an LLM evaluation suite. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `ClaudeDesign` | builtin-tool | `planning:design` | The ClaudeDesign tool edits claude.ai/design canvas projects; ours resolves types, contracts, and module boundaries before planning. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `ClaudeDesign` | builtin-tool | `planning:design-handoff` | The ClaudeDesign tool edits claude.ai/design canvas projects (decks, prototypes, mockups); ours gates a finished software design for planning. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `ClaudeDesign` | builtin-tool | `user-interface:design` | ClaudeDesign edits an existing claude.ai/design project; ours designs and builds production UI in code and routes mockups to prototype:explore-directions, whose ClaudeDesign row carries the routing. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `DesignSync` | builtin-tool | `repo-fleet-hygiene:sync` | DesignSync syncs a local component library with a claude.ai/design design-system project; ours syncs repositories across a fleet. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `Explore` | builtin-agent | `prototype:explore-directions` | The Explore agent locates code; ours builds throwaway UI variations. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `GetGoal` | builtin-tool | `performance:goal` | GetGoal reads the active /goal stop check and its last evaluator reason; ours sets a measured performance target with a floor. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `GetGoal` | builtin-tool | `planning:draft-goal-condition` | GetGoal reads a goal already set; ours drafts the condition before anything is set. The pair this skill routes to is the SetGoal row. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `PauseGoal` | builtin-tool | `planning:draft-goal-condition` | PauseGoal pauses a goal already set until the person's next message; ours drafts the condition before anything is set. The pair this skill routes to is the SetGoal row. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `Plan` | builtin-agent | `planning:plan-reviewer (agent)` | The Plan agent drafts an implementation approach; this agent stress-tests a written plan for /planning:plan. The Plan pair is recorded against planning:plan. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation. | 2.1.285 | 2026-09-29 |
| `Plan` | builtin-agent | `testing:plan` | The Plan agent drafts an implementation approach; ours plans tests for a change by regression risk. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `PowerShell` | builtin-tool | `powershell-format:setup` | The PowerShell tool runs PowerShell commands; ours sets up the PowerShell formatter hook. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `REPL` | builtin-tool | `evals:plugin-eval` | REPL runs code in a sandboxed interpreter; ours preflights, prices and reads a claude plugin eval run. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `Read` | builtin-tool | `multi-agent:board-reader (agent)` | The Read tool reads a local file; the agent is a read-only worker its dispatching skill sends, and it uses Read. Tool versus caller, not an overlap. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `Read` | builtin-tool | `multi-agent:drift-reader (agent)` | The Read tool reads a local file; the agent is a read-only worker its dispatching skill sends, and it uses Read. Tool versus caller, not an overlap. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `Read` | builtin-tool | `planning:upload-reader (agent)` | The Read tool reads a local file; the agent is a read-only worker its dispatching skill sends, and it uses Read. Tool versus caller, not an overlap. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `Read` | builtin-tool | `x:read` | The Read tool reads a local file; ours reads an X post through third-party converters. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `ReadNotifications` | builtin-tool | `desktop-notification:setup` | ReadNotifications reads queued external notifications (webhooks, triggers); ours verifies the desktop-notification hook's prerequisites and channels. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `ReportFindings` | builtin-tool | `discovery:report` | ReportFindings renders code-review findings in the host UI when review instructions ask for it; ours is the return contract dispatched agents report in. Shared words only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `ReportFindings` | builtin-tool | `improvement:find` | ReportFindings renders code-review findings in the host UI when review instructions ask for it; ours ranks improvement work across a codebase. Shared words only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `ReportFindings` | builtin-tool | `review:finding-prover (agent)` | ReportFindings renders code-review findings in the host UI; the agent tries to prove or refute one finding for the skill that dispatches it. Shared words only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `SendUserMessage` | builtin-tool | `review:brief-reviewer (agent)` | SendUserMessage (alias Brief) sends the person a message; the agent runs the review brief it is dispatched with. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `SendUserMessage` | builtin-tool | `work-items:morning-brief` | SendUserMessage (alias Brief) sends the user a message; ours prints a repo's morning ops view. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `SetGoal` | builtin-tool | `performance:goal` | SetGoal sets a session /goal stop check; ours sets a measured performance target with a floor before optimization work. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `TaskUpdate` | builtin-tool | `firecrawl:update` | The TaskUpdate tool updates a task-list entry; ours drift-checks the firecrawl wrapper against its upstream. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `TaskUpdate` | builtin-tool | `playbooks:update` | The TaskUpdate tool updates a task-list entry; ours drift-checks and syncs the playbooks plugin's vendored packs. Shared word only, surfaced by a change in scoring weights, not by the built-in plugin lane. Ruled 2026-12-01 on owner direction. | 2.1.333 | 2026-12-01 |
| `TodoWrite` | builtin-tool | `work-items:scan-todos` | TodoWrite updates the session task checklist; ours sweeps source comments for TODO/FIXME markers. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `WaitForMcpServers` | builtin-tool | `discipline:wait-what` | WaitForMcpServers waits for connecting MCP servers; ours re-pitches a message the reader did not follow. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `WebFetch` | builtin-tool | `discovery:docs-fetcher (agent)` | The WebFetch tool fetches a page; the agent is a fetch worker its dispatching skill sends, and it uses the fetch tools. Tool versus caller, not an overlap. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `WebFetch` | builtin-tool | `multi-agent:docs-fetcher (agent)` | The WebFetch tool fetches a page; the agent is a fetch worker its dispatching skill sends, and it uses the fetch tools. Tool versus caller, not an overlap. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `WebFetch` | builtin-tool | `multi-agent:registry-fetcher (agent)` | The WebFetch tool fetches a page; the agent reads benchmark registry pages for the skill that dispatches it, using the fetch tools. Tool versus caller, not an overlap. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `Workflow` | builtin-tool | `session-flow:workflow` | The Workflow tool runs a workflow script; ours routes the next stage of a staged workflow. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `Workflow` | builtin-tool | `songwriting:workflow` | The Workflow tool runs a workflow script; ours routes a songwriting session. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `Write` | builtin-tool | `bugs:write` | The Write tool writes a file; ours drafts a structured bug report. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `Write` | builtin-tool | `docs-hygiene:write-for-agents` | The Write tool writes a file; ours authors agent-consumed markdown. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `Write` | builtin-tool | `docs-hygiene:write-for-humans` | The Write tool writes a file; ours authors human-facing prose. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `agents` | builtin-command | `docs-hygiene:write-for-agents` | /agents now only points to the subagent files (agents docs page, 2026-11-01; registration reads "(removed)"); ours writes agent-consumed markdown. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `agents` | builtin-command | `multi-agent:assess` | /agents now only points to the subagent files (agents docs page, 2026-11-01; registration reads "(removed)"); ours decides whether a task runs as a workflow, subagents or inline. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `agents` | builtin-command | `multi-agent:drift-reader (agent)` | /agents now only points to the subagent files (registration reads "(removed)"); the agent reads guidance for a drift audit. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `agents` | builtin-command | `multi-agent:route` | /agents now only points to the subagent files (agents docs page, 2026-11-01; registration reads "(removed)"); ours resolves the model and effort per agent role. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `artifact-design` | bundled-skill | `planning:design` | Design guidance for Artifact pages versus resolving code design decisions (types, contracts, module boundaries). Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `autofix-pr` | builtin-command | `review:explain-change` | A cloud session that pushes fixes to a PR versus a local HTML explainer of a PR's diff. Shared PR vocabulary only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `batch` | bundled-skill | `code-tidying:batch-simplify` | Parallel worktree agents executing one large change, each opening a PR, versus a simplification sweep over changed files. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `brief` | builtin-command | `ai-briefing:generate` | /brief toggles brief-only output mode; ours builds a sourced AI industry briefing. Shared word only. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation. | 2.1.284 | 2026-09-29 |
| `brief` | builtin-command | `ai-briefing:setup` | /brief toggles brief-only output mode; ours configures an AI industry briefing profile. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `brief` | builtin-command | `review:brief-reviewer (agent)` | /brief toggles brief-only output mode; ours is a read-only reviewer agent that runs the review brief it is dispatched with. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `brief` | builtin-command | `work-items:morning-brief` | /brief toggles brief-only output mode; ours prints a repository's morning operator view. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `bug` | builtin-command | `bugs:setup` | /bug reports a Claude Code bug to Anthropic; ours configures the bugs plugin for a repository. The reporting overlap is recorded against bugs:write. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `cc-plugin-agents-md` | plugin-backed-builtin | `docs-hygiene:write-for-agents` | The built-in agents-md plugin loads AGENTS.md as project instructions; ours writes agent-consumed markdown. Loader versus writer, shared words only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `cc-plugin-diff` | plugin-backed-builtin | `code-tidying:tidy-diff` | The built-in diff mod shows changed files and hunks in a pane beside the transcript; ours tidies a change's lines before commit. Viewer versus editor, shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `cc-plugin-keep-awake` | plugin-backed-builtin | `session-flow:keep-going` | The built-in mod keeps the computer awake while Claude works; ours resumes work after an interruption, rate limit or crash. Shared words only. Ruled 2026-12-02 by a session acting on owner direction ("go with recommendations"). | 2.1.333 | 2026-12-02 |
| `cc-plugin-mermaid` | plugin-backed-builtin | `visualization:visualize` | The built-in mermaid mod draws mermaid fences already in a reply as box-drawing text; ours decides whether a mermaid fence is the right form. It renders what ours emits and changes no routing. Gated, default off. Ruled 2026-12-01 on owner direction. | 2.1.333 | 2026-12-01 |
| `cc-plugin-plugin-authoring` | plugin-backed-builtin | `playbooks:skill-authoring` | The built-in plugin-authoring plugin teaches writing a mod, a plugin of function hooks; ours is the skill-authoring playbook. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `cc-plugin-responsive-mode` | plugin-backed-builtin | `writing:be-concise` | The built-in responsive-mode mod has Claude reply with one sentence before thinking or tools; ours reshapes prose bottom line first. Different jobs, no routing choice. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `cc-plugin-you-should-know` | plugin-backed-builtin | `discovery:blindspot` | The built-in mod's side agent passively raises notes during longer tasks and is not invocable; ours is run before unfamiliar work to coach a sharper prompt. No routing choice exists. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `claude-code-docs` | bundled-skill | `multi-agent:docs-fetcher (agent)` | The bundled skill answers Claude Code questions; the agent fetches upstream pages for a drift audit that dispatches it. The docs pair is recorded against discovery:read-docs. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `claude-code-docs` | bundled-skill | `review:doc-drift-detector (agent)` | Answers questions about Claude Code features versus an agent that finds stale documentation in a repository. Shared word only. Ruled 2026-09-29 by operator direction on the orchestrator's recommendation. | 2.1.284 | 2026-09-29 |
| `code-review` | bundled-skill | `review:security-review` | The bundled skill reviews for correctness bugs; ours is the CI security lane. The security pair is recorded as security-review -\> review:security-review. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `commit-push-pr` | builtin-command | `review:explain-change` | Commits, pushes, and opens a PR versus explaining an existing PR's diff. Shared PR vocabulary only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `commit-push-pr` | builtin-command | `source-control:babysit-prs` | /commit-push-pr opens one PR; ours advances PRs that are already open. The creation pair is recorded against source-control:pull-request. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `config` | builtin-command | `harness-config:audit` | /config opens the preferences UI (theme, model, output style); ours audits settings files for correctness and drift. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `config` | builtin-command | `harness-config:audit-permission-grants` | /config opens the settings UI; ours audits permission grants for portability and auto-mode durability. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `config` | builtin-command | `harness-config:audit-permission-state` | /config opens the preferences UI; ours reports the effective permission rules across scopes. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `config` | builtin-command | `harness-config:draft-auto-mode-rules` | /config opens the preferences UI; ours drafts autoMode classifier rules. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `context` | builtin-command | `architecture:map-context` | /context shows context-window usage; ours charts a C4 system context from configuration. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `context` | builtin-command | `context-budget:setup` | /context shows what fills the context window; ours configures the context-budget plugin. The measurement pair is recorded against context-budget:audit. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `context` | builtin-command | `context-usage:setup` | /context shows what fills the context window; ours configures the context-usage plugin's zone thresholds. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `copy` | builtin-command | `discipline:point-dont-copy` | /copy puts the last response on the clipboard; ours is a pointer-over-copy writing discipline. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `deep-research` | bundled-workflow | `discipline:do-your-research` | The workflow researches a new question on the web; ours verifies the session's own claims against primary sources, in its fan-out tier. The research pair is recorded against discovery:research. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `deep-research` | bundled-workflow | `discovery:research-verifier (agent)` | An agent that grades one research artifact's outcome rows for the discovery skills that dispatch it. The research pair is recorded against discovery:research. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `deep-research` | bundled-workflow | `discovery:researcher (agent)` | The agent sweeps sources for the discovery skills that dispatch it. The research pair is recorded against discovery:research. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `design` | bundled-skill | `evals:design` | The bundled design skill grants or revokes Claude's access to the person's Design projects; ours designs an LLM evaluation suite. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `design` | bundled-skill | `planning:design` | The bundled design skill grants or revokes Claude's access to the person's Design projects; ours resolves types, contracts and module boundaries. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `design` | bundled-skill | `planning:design-handoff` | The bundled design skill grants or revokes Claude's access to the person's Design projects; ours gates a finished code design for planning. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `design` | bundled-skill | `user-interface:design` | The bundled design skill grants or revokes Claude's access to the person's Design projects; ours designs and builds UI in code. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `design-login` | builtin-command | `user-interface:design` | /design-login authorizes design-system access for /design-sync; ours designs and builds UI in code. Shared words only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `design-sync` | bundled-skill | `planning:design` | Uploads a React design system to Claude Design versus resolving types, contracts and module boundaries. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `design-sync` | bundled-skill | `repo-fleet-hygiene:sync` | Uploads a React design system to Claude Design versus fast-forwarding a fleet of repository checkouts. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `design-sync` | bundled-skill | `user-interface:design` | Uploads a React design system's component code to Claude Design; ours designs and builds UI in code and never uploads. Shared words only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `design-sync` | bundled-skill | `visualization:visualize` | Publishes a repository's React design system to claude.ai as a Design System artifact; ours picks and renders a visual form for conversation content and publishes no design system. No overlap. Ruled 2026-12-02 by a session acting on owner direction ("go with recommendations"). | 2.1.333 | 2026-12-02 |
| `desktop` | builtin-command | `desktop-notification:setup` | /desktop moves the session to the Desktop app; ours checks the desktop-notification hook's prerequisites. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `diff` | builtin-command | `code-tidying:tidy-diff` | /diff views uncommitted changes and per-turn diffs; ours tidies a change's lines before commit. Viewer versus editor, shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `explain-usage` | bundled-skill | `education:explain` | Explains where this session's tokens went versus a plain-language explainer of any concept. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `fast` | builtin-command | `performance:go-faster` | /fast toggles fast mode for Opus; ours sweeps the development process for speedups. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `fast` | builtin-command | `performance:go-faster-sweeper (agent)` | /fast toggles fast mode for Opus; the agent sweeps the development process for speedups for the skill that dispatches it. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `goal` | builtin-command | `performance:goal` | /goal sets a session completion condition; ours constructs a measurable performance target. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `install` | builtin-command | `harness-ops:audit-install-state` | /install installs the Claude Code native build; ours audits what is in ~/.claude. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `install-github-app` | builtin-command | `github:audit` | Installs the Claude GitHub App versus a read-only audit of GitHub settings. The setup overlap is recorded against github:advise. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `loop` | bundled-skill | `source-control:babysit-loop` | Not an overlap: ours is the cycle body launched through /loop, and its description already names /loop as the launcher. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `loop` | bundled-skill | `work-items:work-loop` | Not an overlap: ours is the cycle body launched through /loop, and its description already names /loop as the launcher. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `mcp` | builtin-command | `mcp-tools:audit` | /mcp manages server connections and OAuth; ours audits MCP tool definition quality and server instructions size in source. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `mcp` | builtin-command | `mcp-tools:audit-posture` | /mcp manages server connections and OAuth; ours audits configured servers' supply-chain posture without connecting to any. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `memory` | builtin-command | `harness-memory:audit` | /memory opens CLAUDE.md files for editing; ours audits the instruction layer against a checklist. The auto-memory toggle overlap is recorded against harness-memory:stateless. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `memory_read` | builtin-tool | `harness-memory:audit` | memory_read reads a document from a session memory store; ours audits CLAUDE.md, rules, and auto-memory. Different memory. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `output-style` | builtin-command | `animation:learn-style` | Shared word only: /output-style switches Claude Code's response style; learn-style studies an art style for the animation plugin. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `plan` | builtin-command | `planning:plan-reviewer (agent)` | /plan enters plan mode; the agent stress-tests a written plan for /planning:plan. The plan-mode pair is recorded against planning:plan. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `plan` | builtin-command | `testing:plan` | /plan enters plan mode; ours writes a test plan for a change. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `plugin-authoring` | plugin-backed-builtin | `playbooks:skill-authoring` | The built-in plugin-authoring skill teaches writing a mod, a plugin of function hooks; ours is the skill-authoring playbook. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `pr` | bundled-skill | `review:explain-change` | Creates a pull request versus explaining an existing one. Shared PR vocabulary only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `pr` | bundled-skill | `source-control:babysit-prs` | Creates one pull request versus a loop that advances already-open ones. The creation pair is recorded against source-control:pull-request. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `rename` | builtin-command | `docs-hygiene:rename-references` | /rename renames the conversation; ours sweeps stale references after a file or symbol rename. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `rename` | builtin-command | `docs-naming:audit-file-names` | /rename renames the conversation; ours audits a docs tree's file names. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `rename` | builtin-command | `docs-naming:realign-file-names` | /rename renames the conversation; ours applies a file rename plan. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `rename` | builtin-command | `naming:name-it-better` | /rename renames the conversation; ours generates names for code and domain terms. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `request_computer` | builtin-tool | `computer-use:setup` | request_computer is a no-op placeholder that connects nothing here; ours checks the computer-use plugin's prerequisites. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `restart` | builtin-command | `firecrawl:update` | /restart (alias /update) restarts Claude Code and keeps the session; ours drift-checks the firecrawl wrapper against its upstream. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `restart` | builtin-command | `playbooks:update` | /restart (alias /update) restarts Claude Code and keeps the session; ours drift-checks the playbooks plugin's vendored packs. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `resume` | builtin-command | `session-flow:continue-in-background` | /resume reopens a previous conversation; ours launches a new detached session to carry the current work. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `run-skill-generator` | bundled-skill | `prototype:build-generator` | The bundled skill writes a project's run-\<unit\> skill for launching its app; ours builds a throwaway, tunable generator for an artifact prompting cannot hit. Shared words only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `security-review` | plugin-backed-builtin | `review:code-review` | Ours is the CI code-review lane and leaves security to its own lane. The security pair is recorded against review:security-review. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `security-review` | plugin-backed-builtin | `review:code-reviewer (agent)` | The code-reviewer agent leaves security to security-reviewer by its own description. The security pair is recorded against review:security-reviewer. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `session` | builtin-command | `session-flow:audit-sessions` | /session shows the cloud session URL and QR code; ours audits past sessions for waste. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `session` | builtin-command | `session-flow:continue-in-background` | /session shows the cloud session URL and QR code; ours hands the task to a new detached session. Shared words only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `ship-local` | bundled-skill | `work-items:ship` | ship-local commits, pushes, opens and watches one PR; ours routes and runs a spec container's work items. Shared word only. The PR pair is recorded against source-control:pull-request. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `steward` | bundled-skill | `work-items:ship` | steward watches the current branch's open PR until it merges; ours routes and runs a spec container's work items. Shared words only. The PR pair is recorded against source-control:pull-request. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `stop` | builtin-command | `session-flow:clean-stop` | /stop ends a background session; ours sweeps repositories for unpushed work before the machine goes away. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `update-config` | bundled-skill | `firecrawl:update` | Edits Claude Code settings.json versus drift-checking the firecrawl wrapper against its upstream. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `verify` | bundled-skill | `formal-verification:specify` | The bundled verify skill exercises a code change end to end; ours writes and checks formal models. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `verify` | bundled-skill | `performance:verify` | Exercises a code change end to end versus re-deriving a performance measurement in a fresh context. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `verify` | bundled-skill | `verification:setup` | The bundled verify skill exercises a code change end to end before committing; verification:setup reports where the verification plugin's artifacts land. Both are user-only, so no routing exists. Shared words only. Ruled 2026-12-01 on owner direction. | 2.1.333 | 2026-12-01 |
| `web-fetch` | builtin-agent | `discovery:docs-fetcher (agent)` | The web-fetch agent stands in for WebFetch in sessions without it; ours is a fetch worker its dispatching skill sends. Both are workers, not a routing choice. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `web-fetch` | builtin-agent | `multi-agent:docs-fetcher (agent)` | The web-fetch agent stands in for WebFetch in sessions without it; ours is a fetch worker its dispatching skill sends. Both are workers, not a routing choice. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `web-fetch` | builtin-agent | `multi-agent:registry-fetcher (agent)` | The web-fetch agent stands in for WebFetch in sessions without it; ours reads benchmark registry pages for the skill that dispatches it. Both are workers, not a routing choice. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `worker` | builtin-agent | `discipline:script-the-deterministic-work` | The worker agent executes a delegated task; ours is a scripting discipline corrector. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `worker` | builtin-agent | `discovery:sweep-worker (agent)` | The worker agent executes a delegated task; ours runs one stage of the discovery:research-sweep workflow and is dispatched only by it. Shared word only. Ruled 2026-10-02 by operator direction on the orchestrator's recommendation. | 2.1.288 | 2026-10-02 |
| `worker` | builtin-agent | `session-flow:tidy-work` | Name overlap only ('work'): tidy-work is a user-only skill that tidies the gitignored .work memory tiers; the built-in worker agent executes delegated tasks. Different jobs, no routing. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `worker` | builtin-agent | `work-items:work` | The worker agent executes a delegated task; ours picks and executes a tracker item end to end. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `worker` | builtin-agent | `work-items:work-loop` | The worker agent executes a delegated task; ours drains a tracker backlog as a loop. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `workflow-authoring` | bundled-skill | `playbooks:skill-authoring` | Reference for Workflow tool scripts versus SKILL.md authoring guidance. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `workflow-authoring` | bundled-skill | `songwriting:workflow` | Reference for Workflow tool scripts versus a songwriting situation router. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `workflow-subagent` | builtin-agent | `multi-agent:assess` | workflow-subagent is an internal, gated agent that workflow scripts run; ours decides whether a task should be a workflow at all. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `workflow-subagent` | builtin-agent | `multi-agent:drift-reader (agent)` | workflow-subagent is an internal agent that workflow scripts run; ours reads guidance for a drift audit. Shared words only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `workflows` | builtin-command | `session-flow:workflow` | /workflows browses Workflow tool runs; ours navigates staged engineering work. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |
| `workflows` | builtin-command | `songwriting:workflow` | /workflows browses Workflow tool runs; ours routes a songwriting session. Shared word only. Ruled 2026-12-01 by a session acting on owner direction ("Yes fix everything, including bugs"). | 2.1.333 | 2026-12-01 |

<!-- END GENERATED: native-surfaces -->
