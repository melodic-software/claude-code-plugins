# Permission Rule Hygiene Convention

A marketplace-wide convention for writing Claude Code permission grants that actually take effect.
Specifically, grants for the auto-mode-gated action classes (arbitrary code execution) that a skill,
command, or plugin wants to run without a prompt.

The principle: **the operative allow-rule for a guarded code-execution helper must be a narrow,
machine-independent, bare-command rule that the operator adds to user-global settings. Never an
interpreter-wildcard grant, never a hardcoded machine path, and never a self-granted rule a skill or
plugin ships expecting it to work.** The three anti-patterns below each break that in a different way;
the [correct pattern](#the-correct-pattern) fixes all three at once.

Enforced by `/harness-config:audit-permission-grants`, which scans skill/command/agent frontmatter
`allowed-tools` and `settings.json` / `settings.local.json` `permissions.allow` and flags each
anti-pattern (checks P1/P2/P3).

## Why this convention exists

Interpreter- or runner-led frontmatter grants (shapes like `Bash(bash <script>:*)`,
`Bash(bash <dir>/*)`, and `Bash(npx:*)`) are not the portable bare-name pattern, and their broad
forms (a globbed script target, a package runner) are exactly what auto mode drops.
When a grant is dropped the failure is silent: it parses, looks correct, and does nothing the moment
the session enters auto mode, so the action falls through to the classifier and can be denied even when
the operator intended to pre-approve it.

## Write every rule for the auto-mode case

Read every "under auto mode" clause below as the **default** condition, not as a conditional one. We
assume any session that loads a rule may have started in auto mode without its operator choosing
it, and this repository's local lanes launch with `--permission-mode auto` (the
[loop-lane convention, "Permission modes"](../../docs/contracts/loop-lane/README.md#permission-modes)), so every rule
in this convention is written for the auto-mode case. Which mode a
particular session starts in is not something the convention tracks.

- **Pointer**: when you need to know which mode a given session starts in, fetch
  [permission modes: which mode a session starts in](https://code.claude.com/docs/en/permission-modes#which-mode-a-session-starts-in)
  live.
- **Source conflict**: the [changelog](https://code.claude.com/docs/en/changelog) (v2.1.284 entry)
  and that section disagree on the release in which the start mode changed.

Two consequences for this convention, and one non-consequence:

- **A dropped rule is the expected outcome, not the edge case.** A session that **starts** in auto
  mode starts with the broad grant already suspended, so the silent-failure mode described above
  is that session's *first* run, not a later one. Sessions that start in another mode keep the
  anti-patterns latent, but a session that starts in auto mode is enough to make writing for the
  auto-mode case the only safe authoring posture; it is not a claim that every session is in auto
  mode.
- **"Run it outside auto mode" is a downgrade, not a remedy.** It asks an operator to leave the mode
  the session started in. It is the fallback for the one case with no better answer (an `Agent` allow rule, which has no bare-command-on-PATH analog to re-scope to), never the
  first-resort fix. Re-scoping to the [correct pattern](#the-correct-pattern) is.
- **Nothing about *which* rules get dropped changes**, and a repository still cannot grant itself
  auto mode: we never ship a repository settings file that tries to, and treat the mode as arriving
  with the session, not from the repository (for where a start mode can come from, fetch the
  which-mode section in the pointer above live).

Write rules for the auto-mode case in every session: a rule that is correct under auto mode is
correct under Manual too, and the reverse does not hold.

## Anti-pattern 1: interpreter-wildcard / blanket allow rules (dropped in auto mode)

On entering [auto mode](https://code.claude.com/docs/en/permission-modes#eliminate-prompts-with-auto-mode),
Claude Code **drops broad allow rules that grant arbitrary code execution**. Per the official decision
order:

> On entering auto mode, broad allow rules that grant arbitrary code execution are dropped,
> including: Blanket `Bash(*)` or `PowerShell(*)`; Wildcarded interpreters like `Bash(python*)`; A
> wrapper followed only by a wildcard, like `Bash(timeout *)`; Shell rules that start with a
> wildcard, like `Bash(* --version)`; Some wildcarded paths, like `Bash($HOME/bin/*)` or
> `PowerShell(C:\tools\x.exe *)`; Package-manager run commands; `Agent` allow rules; `Monitor`
> allow rules, because Claude Code runs Monitor commands through the shell. Narrow rules like
> `Bash(npm test)` stay in effect. Claude Code restores the dropped rules when you leave auto mode.
>
> [permission-modes](https://code.claude.com/docs/en/permission-modes#how-auto-mode-evaluates-actions)
> ("How the classifier evaluates actions"; re-fetched 2026-11-21. The `Monitor` category was
> added upstream in v2.1.236, which before then left Monitor allow rules in effect in auto mode;
> recheck when that dropped-rules list changes)

[Changelog 2.1.327](https://code.claude.com/docs/en/changelog) widens the package-manager class:
auto mode now ignores "more allow rules that run any package, like `Bash(pnpm dlx *)`, and path or
version forms of ones it already ignored (`/usr/bin/npm run:*`)". The page does not say so yet.

[Changelog 2.1.340](https://code.claude.com/docs/en/changelog) adds a runtime safety-check override
for MCP browser and simulator actions: auto mode blocks browser and simulator actions from MCP
servers (such as Playwright clicks) when its safety check flags them, even if an allow rule covers
them. [permission-modes](https://code.claude.com/docs/en/permission-modes#how-auto-mode-evaluates-actions)
does not state this yet (as of 2026-12-16; recheck when that section documents MCP browser and
simulator safety overrides). Because this override is a runtime safety check rather than a static
dropped-rule syntax class, it sits outside the static P1 table below; do not assume a matching MCP
allow rule guarantees an unblocked browser or simulator call under auto mode.

Each class's place in the P1 detectors of `/harness-config:audit-permission-grants`:

| Class | P1 scope |
| --- | --- |
| Blanket, wildcarded interpreter, package-manager run (path and version forms included) | In scope |
| Wrapper followed only by a wildcard | In scope, for the wrappers the [process-wrappers](https://code.claude.com/docs/en/permissions#process-wrappers) section strips from Bash rules |
| Shell rule that starts with a wildcard | In scope |
| Wildcarded path | In scope for the two forms the page names: a rule that starts with `$HOME`, and a Windows backslash program other than a `.\` path (2.1.327 restored those). The page's "some" names no other form, so P1 leaves the rest out |
| `Agent` | In scope (its own scan) |
| `Monitor` | Out of scope: `/harness-config:audit-permission-state` reports it in its auto-mode entry diff |

The [auto-mode configuration reference](https://code.claude.com/docs/en/auto-mode-config#route-all-shell-commands-through-the-classifier)
restates it and adds that `autoMode.classifyAllShell: true` suspends even the narrow shell allow rules.

So a frontmatter grant such as `allowed-tools: ['Bash(python "*helper.py":*)']`, or any
`Bash(python*)` / `Bash(node*)` / `Bash(bash *)` / `Bash(*.py:*)` / `Bash(sh -c*)` / package-manager
runner (`npx`, `uvx`, `pipx run`, `pnpm dlx`, …), silently grants nothing under auto mode. The action
then depends entirely on the classifier. Empirically, a guarded merge helper granted this way was
denied even when invoked bare.

A **bare package-manager wildcard** such as `Bash(npm:*)`, `Bash(npm *)`, `Bash(pnpm:*)`, or
`Bash(yarn:*)` is the same anti-pattern: it reads like a scoped grant but permits arbitrary execution (`npm exec`,
`npm run <anything>`, lifecycle scripts), so it is interpreter/runner-led rather than the bare-name
pattern and is flagged. The doc's dropped-category wording enumerates "package-manager run commands";
this bare form is broader than that category rather than narrower, so it is treated as the same
authoring anti-pattern with the same fix. A **fixed** package-manager subcommand (`Bash(npm test)`,
`Bash(npm run build)`) carries no wildcard, carries over into auto mode, and is not flagged.

`Agent` allow rules (both bare `Agent` and scoped `Agent(...)`) are dropped the same way, and are
flagged too, but unlike a shell helper they have no bare-command-on-PATH analog to re-scope to.
Remove or re-scope the rule, or run the sub-agent action outside auto mode.

### House position: no inline-dependency runners

Scripts shipped in plugins are not launched through PEP 723 inline-dependency runners or `uvx`. The
reason is the one above: an allow rule written for a package runner is dropped in auto mode, so it
grants nothing. Development scripts under this repository's `scripts/` are not shipped in a plugin
and are outside this position; the ruff wrapper in
[`scripts/run-ruff.sh`](https://github.com/melodic-software/claude-code-plugins/blob/main/scripts/run-ruff.sh)
may run its pin through `uvx`.

## Anti-pattern 2: hardcoded absolute machine/user paths

Bash permission rules match the command string **literally**. Per
[permissions](https://code.claude.com/docs/en/permissions#wildcard-patterns), a Bash rule is a glob
over the literal command. There is no `~`, `$HOME`, or environment-variable expansion (the `~/` and
`//` home/absolute anchors documented under
[Read and Edit](https://code.claude.com/docs/en/permissions#read-and-edit) are gitignore-style path
anchors for the file tools, not shell-command expansion). A rule like
`Bash(/c/Users/<name>/.agents/skills/merge/x.sh:*)`:

- breaks on any other machine or username, and after the skill migrates into a plugin (the install
  path changes), and
- leaks a username into version control.

Four substitutions *are* expanded in `allowed-tools`, and two of them only inside a plugin. Per
[skills](https://code.claude.com/docs/en/skills#available-string-substitutions) (fetched
2026-10-07; recheck when that section changes which tokens it substitutes in `allowed-tools`): *"Claude Code substitutes `${CLAUDE_SKILL_DIR}` and `${CLAUDE_PROJECT_DIR}` in two
places: the skill's markdown content, and Bash rules in the `allowed-tools` frontmatter. In a plugin
skill, Claude Code substitutes `${CLAUDE_PLUGIN_ROOT}` and `${CLAUDE_PLUGIN_DATA}` in the same two
places."* The `${CLAUDE_PROJECT_DIR}` substitution requires Claude Code v2.1.196 or later; below that
floor the rule stays a literal string and never matches.

**The plugin-scoped pair carries a boundary.** The same page's
variable table states `${CLAUDE_PLUGIN_ROOT}` is *"Substituted only in plugin skills."* So in a
personal or project skill, in an agent or command, and in any settings file's `permissions.allow`
array, both tokens stay literal and the grant is inert. No page documents `${CLAUDE_*}` expansion in
a settings allow rule at all.

The substitution carries a version floor of **v2.1.0**, recorded upstream as *"Fixed
`${CLAUDE_PLUGIN_ROOT}` not being substituted in plugin `allowed-tools` frontmatter, which caused
tools to incorrectly require approval"*. Above that floor, treat a grant naming it from inside a
plugin skill as correct rather than as a defect.

`${CLAUDE_SKILL_DIR}` remains the right token for a rule matching a skill's **own** bundled script,
and pairing it with the same token in the skill body is the documented way to run that script without
a prompt. `${CLAUDE_PLUGIN_ROOT}` is the one that can name a script shared between a plugin's skills,
which `${CLAUDE_SKILL_DIR}` cannot express. `${CLAUDE_PROJECT_DIR}` anchors to the consuming project
rather than to a portable command, so it is not the right tool for a shared code-execution helper.

**None of this changes anti-pattern 1.** Substitution decides whether a rule *resolves*, never
whether auto mode *keeps* it. Auto mode still drops broad and interpreter-shaped rules however the
path was written. The docs establish that the token
resolves; they do not establish that the resolved rule matches at runtime on every host, so do not
ship a grant on docs alone.

## Anti-pattern 3: assuming a skill or plugin can self-grant

Three official constraints mean the operative allow-rule cannot be shipped by the skill or plugin:

- **Skill `allowed-tools` is turn-scoped and (per anti-pattern 1) ineffective for auto-mode-gated
  action classes.** Auto mode drops the broad/interpreter shapes, and the classifier can still block
  a shell command the field lists.
  - **Pointer**: for how long the grant lasts and what it leaves unrestricted, fetch
    [skills: pre-approve tools for a skill](https://code.claude.com/docs/en/skills#pre-approve-tools-for-a-skill)
    live.
- **A plugin cannot ship permission rules.** A plugin's `settings.json` takes effect for no key
  but `agent`, and that key is deprecated:
  [2.1.323](https://code.claude.com/docs/en/changelog#2-1-323) removed `subagentStatusLine` and
  deprecated a plugin's `agent`. Before that release the `settings` section of the
  [manifest reference, archived 2026-10-30](https://web.archive.org/web/20261030112732/https://code.claude.com/docs/en/plugins/manifest-reference.md)
  read "Only `agent` and `subagentStatusLine` take effect"; the live page has since dropped the
  section. A `permissions` block placed there is inert.
- **An agent editing its own settings to self-grant is blocked.** `defaultMode: "auto"` and
  `defaultMode: "bypassPermissions"` are ignored from project and local settings, so a repository
  cannot grant itself auto mode or bypass permissions. `acceptEdits`, `plan`, and `dontAsk` still
  apply there. `.claude/` writes are a protected path routed to the classifier. Re-read 2026-09-28
  on [permission-modes](https://code.claude.com/docs/en/permission-modes) ("honor every value except
  `auto` and `bypassPermissions`"). `bypassPermissions` joined the ignored set in Claude Code 2.1.257.
  Recheck when that sentence drops either value.

So the operative rule must be added **by the operator** to user-global
`~/.claude/settings.json`.

## The correct pattern

Expose the guarded helper as a **stable bare command on the Bash tool's PATH**, then allow that bare
name narrowly:

1. **Put the helper on PATH under a stable bare name.**
   - Pre-plugin: a small PATH shim in a directory already on your PATH (e.g. `~/.local/bin`, if it is
     on your PATH) that delegates through `$HOME` to the skill's self-locating wrapper.
   - Post-migration: the plugin's `bin/` directory. Files in `bin/` "are on the `PATH` of the Bash
     tool's shell while the plugin is enabled, so Claude can run them as bare commands", per
     [Executables](https://code.claude.com/docs/en/plugins/components#executables).
   - Wrappers self-locate their real directory (e.g. `readlink -f`) so they work via direct, shim, or
     symlink invocation.
2. **Allow the bare name, narrowly.** `Bash(babysit_merge.sh:*)` is a narrow rule that carries over
   into auto mode exactly like `Bash(npm test)`, is machine/username-independent, and is identical
   before and after plugin migration.
3. **State the operator-setup boundary.** The skill/plugin documents an "Operator setup" note telling
   the operator to add the bare-name rule once to `~/.claude/settings.json`, and never relies on
   interpreter-wildcard `allowed-tools` for auto-mode-gated actions.

## Known gap: step 1's plugin `bin/` delivery is unreliable, not absent

The plugin `bin/` half of step 1 is documented, and it *does* get delivered, but only in some
sessions, so a helper whose only permission story is bin/-on-PATH has no allow rule it can **depend**
on. Delivery rides the per-session shell snapshot's final `export PATH=` line; when that line does
not land, every enabled plugin's `bin/` goes with it, and a bare name that resolved last session is
gone this one. A local snapshot survey found the line present-with-plugin-bins in some sessions and
missing in others on the same machine, including sessions carrying the surveyed plugin's own `bin/`
(full corpus and per-day breakdown on
[#843](https://github.com/melodic-software/claude-code-plugins/issues/843); upstream mechanism and
root cause in [anthropics/claude-code#68066](https://github.com/anthropics/claude-code/issues/68066),
a macOS/zsh report whose own log shows healthy and degraded sessions minutes apart). Behavior on
macOS and Linux is unverified at scale. Probe there rather than reading this as platform-specific.

**Re-survey on Claude Code 2.1.309 (Windows 11, Git Bash, 2026-10-24): not reproduced.** 8 of 8
fresh sessions loading a throwaway plugin with one `bin/` executable resolved its bare name and
carried that `bin/` on `PATH` ([#6760](https://github.com/melodic-software/claude-code-plugins/issues/6760)).
At the July corpus's healthy rate, 8 of 8 would come up about once in 10,000 runs. This is evidence that
the 2.1.284 PATH change closed the gap on this platform, not proof of the upstream mechanism. The
plugin was loaded with `--plugin-dir`; marketplace-installed delivery, the case originally measured,
could not be re-probed because no installed plugin ships a `bin/`. A
session's shell snapshot no longer outlives the session, so the #843 corpus sweep can no longer be
repeated: re-survey with fresh sessions instead. The guidance below stands: the bundled-path
form works whether or not the gap recurs. `external-agents` is the one plugin here that ships a
`bin/`, added after that re-survey, so re-probing marketplace-installed delivery is due.
**Recheck:** another plugin here adds a `bin/`, or a report of a bare plugin command missing from
`PATH`.

**Per-session absence is what makes the bare name unusable, not permanent non-delivery.** A
permission rule cannot depend on a `bin/` command that is on `PATH` in some sessions and missing
in others. A degraded session
measured on Windows 11 / Git Bash, Claude Code **v2.1.219**, with the owning plugin installed at user
scope and reported `enabled` by `claude plugin list`, looks like this:

```console
$ which source-control-babysit-merge ; echo $?
which: no source-control-babysit-merge in (...)
1
$ echo "$PATH" | tr ':' '\n' | grep -i plugins
                          # no plugin directory of any kind is on PATH
```

When it degrades, it degrades **harness-wide, not as a packaging defect in one plugin**: a second,
unrelated installed plugin that also ships a `bin/` is equally absent from `PATH` in the same
session. The files themselves are fine: committed `100755`, present in the install cache, correct
shebangs. The feature also is not version-gated away: it predates the measured harness.

Two consequences for anyone writing a guarded helper today:

- **Invoke it by its bundled path**, the same form the sibling `scripts/` use. That is deterministic
  and works now. Resolve `${CLAUDE_PLUGIN_ROOT}` in skill or agent content, where it is substituted.
  It is *not* exported to the Bash tool's own environment, so a raw shell expansion yields an
  empty string ([Where each variable resolves](https://code.claude.com/docs/en/plugins/manifest-reference#where-each-variable-resolves)).
- **Do not assume the operator can pre-approve the helper.** A rule for a `bash <path> …` command
  names `bash`, which makes it interpreter-led, i.e. anti-pattern 1; this convention does not count
  on Claude Code stripping `bash` before matching. When checking which wrappers it strips, fetch
  [permissions: process wrappers](https://code.claude.com/docs/en/permissions#process-wrappers)
  live. The documented drop categories clearly reach the
  wildcarded-target form (`Bash(bash <path>*)`); whether they reach a fixed-path form
  (`Bash(bash <fixed-path>:*)`) is not stated, so that shape is an anti-pattern on convention grounds
  rather than a confirmed drop. What happens to an uncovered call is then the **permission mode's**
  decision, not the allow rule's: a prompting mode issues a per-call prompt, while
  [auto mode](https://code.claude.com/docs/en/permission-modes#eliminate-prompts-with-auto-mode)
  routes it to the classifier, which may approve or deny without prompting. Design for both. Never
  document a prompt the operator will wait for in a session that will never issue one.

Until the gap closes upstream, treat step 1's plugin-`bin/` bullet as the intended end state rather
than a capability to build on, on this platform. Two substitutes look attractive and are not:

- A **`~/.local/bin` shim**: a static shim pins a version-numbered install path that changes on every
  plugin update.
- **`env.PATH` in user settings**, which does reach the Bash tool's shell (read what `env` covers at
  [settings reference: `env`](https://code.claude.com/docs/en/settings-reference#env), as of
  2026-11-04; recheck when that entry stops covering subprocesses): it carries the same
  version-pinned-path rot, and overriding `PATH` wholesale in settings is its own hazard.

A third substitute fails too: a rule anchored on the wrapper's own name behind a leading wildcard,
shaped `Bash(*<wrapper-name> *)`. Bash rules accept a wildcard in any position, but auto mode drops
shell rules that start with a wildcard (anti-pattern 1), so the rule grants nothing there. It also
fails to match the bundled-path form as written: that form quotes the path, so the character after
the wrapper name is a closing quote, not a space. And a rule anchored on a bare wrapper name matches
that name at *any* path, including an unvetted copy.

## Probed behaviors

These are observations, not upstream statements: each was measured by a case of
`/harness-ops:behavior-probes` (case ids below; the outcome tables are in that skill's
`records.md`). As of 2026-10-08, Claude Code 2.1.295, Linux (WSL2). Recheck trigger for each: the
case fails, or `/harness-ops:changelog apply` lists it for a release range.

- **A narrow allow rule is the operative grant in auto mode**, per
  [auto-mode-config](https://code.claude.com/docs/en/auto-mode-config#route-all-shell-commands-through-the-classifier).
  In our run, `Bash(git push --force origin main)` let that exact command run where the classifier
  denied it without the rule. The rule matched only the literal string: a `git -C <dir> push …`
  rewrite of the same push missed it and went to the classifier. This is the correct pattern's
  premise, so write the rule for the exact command operators are told to run. (For MCP browser and simulator actions, see the runtime safety-check
  override noted under Anti-pattern 1.) Pointer: `auto-mode/narrow-allow-rule-passes-classifier`, paired with
  `auto-mode/classifier-denies-file-sourced-force-push`.
- **A PreToolUse hook `allow` can also skip the classifier**, as it did in our run, so a plugin hook
  can pre-approve a call where a plugin cannot ship an allow rule (anti-pattern 3). Auto mode
  ignores the `allow` of a hook that a skill, command or subagent declares, so never declare such a
  hook there: [permissions: hook approvals in auto mode](https://code.claude.com/docs/en/permissions#hook-approvals-in-auto-mode).
  It is a hook, with the hook's own review and failure modes, not a permission rule. Pointer:
  `hooks/pretooluse-allow-skips-classifier`.
- **An ask rule did not prompt under `claude -p`** in our runs of October 2026. With no prompt host it
  became a denial (`decision_reason_type: "rule"`), in the main agent and in a foreground subagent.
  Never document a prompt for a headless or lane session. Pointer: `auto-mode/ask-rule-denies-in-print-mode`,
  `auto-mode/subagent-ask-rule-denies`.
- **`autoMode` rules in project settings are not applied; from `--settings` they are.** A repository
  cannot steer the classifier through its own `.claude/settings.json`. A custom `soft_deny` list
  without `"$defaults"` still kept the default rules, and a custom rule's denial carried a default
  category label, not the rule's text. Still include `"$defaults"` in every list you set:
  [auto-mode-config: override the block and allow rules](https://code.claude.com/docs/en/auto-mode-config#override-the-block-and-allow-rules).
  Pointer: `auto-mode/project-automode-rule-ignored`,
  `auto-mode/flag-automode-rule-denies`, `auto-mode/soft-deny-without-defaults-keeps-defaults`.

## Sources

- Auto-mode drop behavior and decision order: [permission-modes](https://code.claude.com/docs/en/permission-modes#eliminate-prompts-with-auto-mode)
- `classifyAllShell`, narrow-rule carryover: [auto-mode-config](https://code.claude.com/docs/en/auto-mode-config#route-all-shell-commands-through-the-classifier)
- Literal matching, wildcard / `:*` semantics: [permissions](https://code.claude.com/docs/en/permissions#permission-rule-syntax)
- Process-wrapper and leading env-assignment stripping, and how allow rules differ from deny and ask
  rules past an assignment: [permissions](https://code.claude.com/docs/en/permissions#process-wrappers),
  as of 2026-10-07; recheck when that section's env-assignment paragraph changes
- `allowed-tools` scope and `${CLAUDE_PROJECT_DIR}` substitution: [skills](https://code.claude.com/docs/en/skills)
- Plugin `bin/` on PATH and the `agent`-only `settings.json` (`subagentStatusLine` removed in 2.1.323): [Executables](https://code.claude.com/docs/en/plugins/components#executables), [`settings`, archived 2026-10-30](https://web.archive.org/web/20261030112732/https://code.claude.com/docs/en/plugins/manifest-reference.md), [changelog 2.1.323](https://code.claude.com/docs/en/changelog#2-1-323)

## Named readers

- `docs/upstream/claude-code.md`, `plugins/discovery/reference/parent-contract-verification.md`
- `plugins/harness-config/{README.md,skills/audit-permission-grants/}`, `plugins/source-control/skills/babysit-prs/reference/safety-unattended.md`, `plugins/work-items/reference/permission-preflight.md`
