---
description: "Hand the task to a fresh detached background agent (claude --bg or --cloud) that continues it now from a save-point. Use when the user is going AFK and explicitly asks to 'continue in the background'. Launches only on that request, never self-elected."
argument-hint: "[--unattended] [--cloud] [file|prompt] [topic] [purpose...]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: session
  summary: Delegate the task to a fresh background agent now
---

# Continue in background

**Arguments.** `[--unattended] [--cloud] [file|prompt] [topic] [purpose...]` (e.g., `/continue-in-background`, `/continue-in-background prompt`, `/continue-in-background --cloud prompt fix-flaky-test`).

## Context. Gather first

Take `session-id`, `branch`, `status`, and `recent-commits` at `-5` per [`${CLAUDE_PLUGIN_ROOT}/reference/gather.md`](${CLAUDE_PLUGIN_ROOT}/reference/gather.md). **This block only colors the save-point; never carry its shrug or non-`-uall` `git status` output into Delivery step 1's dirty-tree gate.**

## Purpose & hard gate

Same save-point engine as `/session-flow:handoff`, but launches a fresh detached background agent seeded with the `/goal` payload instead of asking for `/clear`-and-paste.

**Hard gate: launch only on explicit user intent.** Launch only when the user explicitly requested background delegation (invoked this skill by name or asked in words like "continue this in the background"). Never self-elected: going AFK, heavy context, or a model-invoked description match is not authorization. Without explicit intent, produce the save-point, emit the rails prompt with `/clear`-then-paste, state that no agent was launched because background delegation was not explicitly requested, and stop.

## Arguments

`$ARGUMENTS` tokens (all optional): consume `--unattended` first anywhere in arguments (governs offers under Boundary; bare word in purpose = purpose text), then leading `--cloud` (cloud delivery), then `file` | `prompt` only as first remaining token (else auto-detect), then kebab `topic` slug (inferred when omitted; fallback `resume`), then optional trailing natural-language purpose (emphasis-only tailoring per engine doc; parsed in place, never pre-computed). Sanitize `topic` to `[a-z0-9-]` only before embedding in filenames or `--name`; never embed purpose text in the launch command.

## Produce the save-point

Walk [`${CLAUDE_PLUGIN_ROOT}/reference/save-point.md`](${CLAUDE_PLUGIN_ROOT}/reference/save-point.md) top to bottom (do not restate or improvise). On the full path, `save_point.py validate <file>` must exit 0 before launch (unfinished `<!-- FILL` slots fail and cannot launch).

When carrying content from an earlier handoff, read it by section name via `save_point.py read <file> --section "<name>"` (follows archived sections). When asked about a topic rather than a section, also read `Observations` that way or open each `- Moved:` archive file before saying the handoff lacks it.

Hand this session's worktree claims to the successor as `handoff` does: on the full path, confirm the Environment entry and first `Remaining actions, in order` item by name with `save_point.py read <file> --section "<name>"` (never by position; [`structure.md`](${CLAUDE_PLUGIN_ROOT}/reference/structure.md)); on prompt-only, place it in the first remaining-work bullet. Successor runs handover before `check-enter`. `--cloud` skips handover (no local worktree).

## Completion condition gate

The launched session starts only with a checkable `/goal` completion condition:

1. **Applying goal** (fresh goal, checkable "done when ..." in this invocation with no confirm round, or active `/goal`): arm the save-point's goal region. If a `/goal` is active here, advise `/goal clear` in this session. If the engine doc's check flags the condition as conversation-bound or already met, do not launch it as-is: redraft via case 2 or take case 3 (still advising `/goal clear` for the active goal).
2. **No goal applies**: draft one with `/planning:draft-goal-condition` (if enabled) (else draft inline and note `planning` would check the lever and limit), write the save-point with it as a fresh goal, ask the user to confirm the launch, and launch only on yes (no answer -> no launch).
3. **No checkable condition** (lever routes away or draft fails counter): write save-point without a goal region, do not launch, explain a background run needs a completion condition and how to rerun with one, and fall back to `/clear`-then-paste.

**Launch payload** = `/goal`, a space, then verbatim emitted text (never retyped):

- **Full path**: between-rails text of the `Type /goal` region from `save_point.py emit <file>` (ends with `Read @`).
- **Prompt-only**: goal region's between-rails text, blank line, then resume region's. Count chars after `/goal` and its space with `wc -m <prompt-file>` minus 6 (never estimate); if over the engine doc's limit, do not launch and name `file` as the fix.

Pointer: [reference/goal-probe.md](reference/goal-probe.md) and [goal: run non-interactively](https://code.claude.com/docs/en/goal#run-non-interactively).

## Delivery: background-agent launch

**Output order: position panel, then rails prompt, then launch report.** The panel is screen-only: **the launched agent receives only the `/goal` payload, never any panel line.**

1. **Dirty-tree gate.** Run `git rev-parse --is-inside-work-tree` in the consuming project. Never route by exit status alone:
   - Prints `true` -> run `git status --porcelain -uall` (needed so untracked dirs do not collapse), ignoring save-point files and `archive/` under the handoff location. Read effective `worktree.bgIsolation` (below) first. Unless it is `none`, other uncommitted changes -> **do not launch**: name the dirty files, fall back to `/clear`-then-paste, and note the user can commit/stash and re-run. Exception: linked git worktrees launch anyway (isolation skipped per [how file edits are isolated](https://code.claude.com/docs/en/agent-view#how-file-edits-are-isolated)).
   - Fails *specifically* because this is not a git repository AND no `WorktreeCreate` hook is configured ([hooks: WorktreeCreate](https://code.claude.com/docs/en/hooks#worktreecreate)) -> launch in place and state both in the report.
   - **Anything else** (other git errors, dubious ownership, missing `git`, `false` in bare repo/`.git`, or unverified `WorktreeCreate` absence) -> state unknown, **do not launch**, report command output, and fall back to `/clear`-then-paste.

   **`worktree.bgIsolation`:** Read with `jq`, first match wins: managed settings + `managed-settings.d` drop-ins (apply managed merge order from pointers), `.claude/settings.local.json`, `.claude/settings.json`, `~/.claude/settings.json`. `--settings` CLI values and unreachable managed settings cannot be read from files: always note files-only coverage in launch reports. When `none`, uncommitted changes are visible in place: launch and warn that the background session edits this checkout in place alongside the user (holds in linked worktrees too). Any other value or parse failure leaves the gate unchanged. `--cloud` ignores this setting. Pointers: [agent-view](https://code.claude.com/docs/en/agent-view#how-file-edits-are-isolated), [settings precedence](https://code.claude.com/docs/en/settings#settings-precedence), [managed policy locations](https://code.claude.com/docs/en/managed-settings#where-each-mechanism-stores-the-policy), [combining managed sources](https://code.claude.com/docs/en/managed-settings#how-claude-code-combines-managed-sources), [drop-ins](https://code.claude.com/docs/en/managed-settings#split-a-file-based-policy-across-teams).

2. **Launch** from consuming project root. Write payload to a temp file via Write tool (never inline/heredoc: prompt is untrusted text; note `ps` arg visibility makes redaction mandatory):

   ```bash
   cd "${CLAUDE_PROJECT_DIR}" && CLAUDE_CODE_FORCE_SESSION_PERSISTENCE=1 claude --bg --name "continue-<topic>" --permission-mode auto --append-system-prompt-file "${CLAUDE_PLUGIN_ROOT}/reference/unattended-appended-prompt.md" "$(cat "<prompt-file>")" && rm -f "<prompt-file>"
   ```

   `--append-system-prompt-file` gives the unattended run its autonomy text ([`unattended-appended-prompt.md`](${CLAUDE_PLUGIN_ROOT}/reference/unattended-appended-prompt.md)); keep it on every launch, since the text is fixed at the session's first request. Insert `--effort "<level>"` before the prompt argument when required below. Invoke `/plugin-profiles:profile launch --json` (if enabled) (pass user's profile name if given, plus `--unattended` when unattended), replace `claude` with its `argv` words, report the profile and any `prerequisitesMissing` (refusal = launch failure, step 4; merge any mirrored `--settings` via `--with <value>`, never a second flag). Always set `CLAUDE_CODE_FORCE_SESSION_PERSISTENCE=1` so the nested session appears in `claude agents` ([CLI flags](https://code.claude.com/docs/en/cli-reference#cli-flags), [env-vars](https://code.claude.com/docs/en/env-vars#variables)) and always pass `--permission-mode auto`.

   **Auto-mode denial statement** (include in launch report): auto mode may deny an action, the session keeps going past a denial, and any denial appears in the session's transcript and `claude logs <id>`, reaching the final hand-off only when the resumed task reports it (never promise it in the final hand-off; fallback behavior after repeated denials is unverified). Since Claude Code `2.1.339`, auto mode also asks instead of refusing in more cases when its safety check cannot run, so a `--bg` session may wait on a prompt with nobody to answer. Pointer: [reference/denial-probe.md](reference/denial-probe.md), [when auto mode falls back](https://code.claude.com/docs/en/permission-modes#when-auto-mode-falls-back), [permission mode, model, and effort](https://code.claude.com/docs/en/agent-view#permission-mode-model-and-effort), and [changelog 2.1.339](https://code.claude.com/docs/en/changelog#2-1-339) (As of: probe 2026-10-28 CC 2.1.312, docs 2026-10-29, changelog 2.1.339 2026-12-20; Recheck if release notes or docs change background denial/fallback behavior).

3. **Verify & report:** Report command output, agent name, `claude agents` hint, mirrored/uninherited flags, and the auto-mode denial statement. Confirm visibility with `claude agents --json --all` matching the printed short `id`, and report the full `sessionId` (`claude --bg` ignores `--session-id`); if absent, tell the user `"confirm it appears in claude agents"`. Replaces `/clear`-then-paste.
4. **Launch failure**: non-zero exit -> report error, fall back to `/clear`-then-paste (save-point intact).
5. **Stop:** Never monitor, poll, babysit, or start new work. When invoked by another skill, return the full `sessionId` (or state none found).

## Delivery variants

- **Desktop session:** If this session has a tool that starts another session (Claude desktop Code tab) and `--cloud` was not given, follow [`${CLAUDE_PLUGIN_ROOT}/reference/sibling-session-delivery.md`](${CLAUDE_PLUGIN_ROOT}/reference/sibling-session-delivery.md) "Background continuation" (fallback to steps 1–5 on refusal/failure; pointer: [work across sessions](https://code.claude.com/docs/en/desktop#work-across-sessions)).
- **`--cloud`:** Only when the user asked for a cloud session and passed `--cloud`: read [reference/cloud-delivery.md](reference/cloud-delivery.md).

## What the launched session inherits (and does not)

New session, not a fork ([settings and provider](https://code.claude.com/docs/en/agent-view#settings-and-provider), [permission mode, model, and effort](https://code.claude.com/docs/en/agent-view#permission-mode-model-and-effort)):

- **CLI flags not inherited:** mirror any needed `--mcp-config`, `--settings`, `--add-dir`, `--plugin-dir` onto the launch command and note them in the report.
- **Model & effort not inherited:** pass explicit `--model` / `--effort` when needed. For resumed verify or any unattended task, read [choose an effort level](https://code.claude.com/docs/en/model-config#choose-an-effort-level) ([set the effort level](https://code.claude.com/docs/en/model-config#set-the-effort-level)), pick the matching level (lowercase letters only; code/verify floor is **never below `medium`** per "Effort floor" in the marketplace repository's `docs/plugin-philosophy.md`; skip non-effort rows), pass `--effort "<level>"`, and quote the matched use. If the page is unreadable, say so, omit `--effort`, and state it starts at default.
- **Permission mode** is always set to `auto` at launch; **directory settings** load normally.

## Post-launch enforcement checklist

Tick in the response (alongside the engine doc's save-point items):

- [ ] Explicit user intent verified (absent -> save-point + `/clear`-then-paste, no launch)
- [ ] Position panel emitted ahead of rails prompt (or units-unresolved line) and excluded from `/goal` payload; purpose applied per engine doc and never embedded in launch command
- [ ] Worktree claims handed over before `check-enter` (or none held)
- [ ] Dirty-tree gate run (not on a successful desktop start): `git rev-parse --is-inside-work-tree`, `-uall` when `true`, `worktree.bgIsolation` checked files-only; non-clean / unknown -> no launch + `/clear`-then-paste
- [ ] Completion condition settled (active goal -> `/goal clear` advised; drafted -> confirmed; none -> no launch)
- [ ] Launch executed (not on a successful desktop start): `claude --bg --name ... --permission-mode auto`, validated/counted payload, `--effort` for verify/unattended, denial statement + full `sessionId` from `claude agents --json --all`, or desktop/`--cloud` variant rules, else fallback to `/clear`-then-paste
- [ ] **Execution stops here**: no monitoring, babysitting, or new work items

## Boundary, native Claude Code surfaces

- **`/subtask`, `/fork`, `/background` (built-in commands)**: move work off this terminal without writing a save-point; this skill never runs them ([native-surfaces § verification record](reference/native-surfaces.md#native-background-surfaces-verification-record)).
- **This skill (marketplace plugin)**: writes a durable redacted save-point, gates on dirty tree, and launches a fresh `claude --bg` session seeded only with `/goal`.

**Native suggestions.** Resolve `native_suggestions` by walking these layers from highest to lowest and stopping at the first one that is set:

1. The team `docs/conventions/session-flow.yaml` value.
2. `${user_config.native_suggestions}` (a literal unexpanded token means unset).
3. None set: `on`.

If the layer you stop at holds a value other than `on` or `off`, name it and resolve `on`; never fall through to a lower layer. When the result is `off`, skip the offers below and write nothing in their place, not even a note that it was skipped or why.

**Routing.** At the start of the run, offer them to the person, each instead of or alongside this skill. If /background is available in your session (gate basis: gated, per **Availability is never assumed** below; records in [native-surfaces § verification record](reference/native-surfaces.md#native-background-surfaces-verification-record)) and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)), you can run it to detach this session as it is. If /fork is available in your session (gate basis: gated, per the same paragraph and records) and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)), you can run it to copy this session into a background session. If /subtask is available in your session (gate basis: gated, per the same paragraph and records) and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)), you can run it for a side task whose result should come back here. Prefer this skill when the continuation should start clean from a durable save-point. When the caller passes `--unattended`, the run makes no offer and writes `Withheld suggestion (unattended): /background`, `Withheld suggestion (unattended): /fork` and `Withheld suggestion (unattended): /subtask` in the output; without that flag it asks.

**Mutation gate.** Writes save-point and launches one session only on explicit request; never runs a native command on the person's behalf.
**Availability is never assumed.** All three are gated; read live records in [native-surfaces § verification record](reference/native-surfaces.md#native-background-surfaces-verification-record).

## Related

- Manual /clear-and-paste save-point instead: /session-flow:handoff.
- Draft a checkable completion condition: /planning:draft-goal-condition.
- Run this session alone while AFK: /session-flow:step-away.

## What this skill does not do

- **Does not launch without explicit user intent or a checkable completion condition.**
- **Does not commit, stash, monitor the launched agent, continue the task here, or restate the save-point engine.**
