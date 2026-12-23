# implementation

A Claude Code plugin for the **implementation stage** of a disciplined dev
workflow: execute an approved plan with incremental validation, inline or via
orchestrated worker subagents, abandoning a broken approach early instead of
pushing it to PR review. Two user-invocable skills and an internal return-contract skill, one
concern: turning approved plans into verified code.

| Skill | What it does |
|---|---|
| `/implementation:implement` | Inline execution discipline. Mode detection (feature/fix/refactor/replace/config), TDD-by-default cadence, build+test after each logical block, green-checkpoint commits, divergence detection routing back to planning, scope-fence drift detection, phase-boundary records with the continuation routed through `/session-flow:workflow`. |
| `/implementation:implement-dispatch` | Orchestrated execution variant. Composes scope-fenced worker briefs, dispatches subagents, verifies returns against direct evidence, builds main-side, and handles divergence in autonomous runs via a conservative-option deviations log. Existing test files are read-only to workers outside a test-authoring phase, and an opt-in holdout step has the phase-verifier run acceptance tests the workers never see. |

Three plugin agents are the dispatch surface `implement-dispatch` routes through; their `model`
frontmatter structurally binds the capability tier, so workers never silently inherit a fast
orchestrator root's model:

| Agent | What it does |
|---|---|
| `implementation:implementer` | Scope-fenced worker dispatched per phase; executes exactly one brief in its assigned or self-provisioned worktree, leaving staging, committing, and pushing to the orchestrator when the brief declares commit authority `orchestrator`. Frontmatter binds the strong tier's current alias; it takes every unrouted or complex phase. |
| `implementation:scoped-implementer` | The same worker contract, copied inline and kept identical by `scripts/agent-contract-sync.test.sh`, for a phase the plan's routing table marks `sonnet`: a closed scope fence, binary acceptance criteria, no open design decision, no cross-module contract change. Frontmatter binds `sonnet` at `effort: medium`, and `implement-dispatch` passes `model: sonnet` explicitly. |
| `implementation:phase-verifier` | Fresh-context acceptance verifier. At `verification: standard` it is dispatched once at completion over the run's diff, post-phase source commits included, and at phase boundaries where per-phase verification is on, with the orchestrator's rationale withheld; its tool cage bars Edit/Write and agent spawning (Bash and PowerShell remain for inspection; to narrow Bash, see Narrowing the phase-verifier's Bash), and it is bound never weaker than the implementer it checks. |

## Companion stages (separate plugins)

Build/test/lint, testing, and outcome verification were split out of this plugin into
three companion plugins. This plugin invokes them when installed and degrades
gracefully when absent, no hard dependencies:

- **`toolchain`**. `/toolchain:check` runs after each logical block and at completion;
  when the plugin is absent this skill runs the project's own build/test command.
- **`testing`**. `/testing:plan`, `/testing:write`, `/testing:fix-failing` for coverage,
  authoring, and failure diagnosis.
- **`verification`**. `/verification:confirm` for outcome verification at the pre-PR
  handoff; when absent, the run says outcome verification did not run.

## Works in any repo

- **Document placement, via the artifact protocol.** Plan progress marks, the
  autonomous-run `DEVIATIONS.md` log, and status summaries land per the plugin's lifecycle
  artifact protocol (`reference/artifact-protocol.md`): in the self-ignoring
  `<memory_dir>/<slug>/` (default `.work/<slug>/`), never committed; handoff notes go under
  `<memory_dir>/handoffs/` (default `.work/handoffs/`), also self-ignored and never committed.
  Durable plan content is pasted into the pull request body or the linked issue.
- **Reads your conventions, assumes none.** Testing structure, commit conventions,
  branch policy, and project invariants come from your own `CLAUDE.md` and rules.
- **Cross-plugin refs degrade gracefully.** Companion plugins (`toolchain`, `testing`,
  `verification`, `tdd`, `planning`, `discovery`, `session-flow`, `source-control`) and
  external marketplace skills are invoked when installed and substituted with inline
  guidance when absent; no step blocks on a missing plugin.
- **Self-contained.** All execution-mode context ships inside the plugin and is referenced
  via `${CLAUDE_PLUGIN_ROOT}`; state and artifacts go to your project's own tree per the
  artifact protocol above.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install implementation@melodic-software
```

## Migrating from an earlier `implementation`

If you had `implementation` installed before the `0.6.0` split, `build`, `lint`, `setup`,
`test-plan`, `test-write`, `test-e2e`, `test-diagnose`, `verify-changes`, and `verify-improvement`
no longer live here. Those nine skills moved into the new `toolchain`, `testing`, and `verification`
plugins. Install the plugins you relied on:

```shell
/plugin install toolchain@melodic-software      # check (was build), lint, setup
/plugin install testing@melodic-software        # test-plan, test-write, test-e2e, test-diagnose
/plugin install verification@melodic-software   # verify-changes, verify-improvement
```

`/implementation:implement` and `/implementation:implement-dispatch` still run without them.
Build/test falls back to the project's own command and outcome verification is reported as not
run, but installing the companion plugins restores the full former surface.

## Configuration

Artifact placement is fixed by the artifact protocol (see above), so nothing needs configuring.

`implement_dispatch_wave_cap` sets how many worker rows
`/implementation:implement-dispatch` runs at once. Unset, the skill keeps its internal 3–5
wave default. The cap bounds all worker rows in flight in a wave, whichever plan phases and worktrees
they come from; phases the approved plan marks independent share a wave by default. Rows that
share a worktree under the default worker authority are further serialized to one at a time,
whatever the cap allows. A `--wave-cap` argument from a chaining caller, such as `/work-items:work`
threading its own `work_dispatch_concurrency_cap`, takes precedence for that invocation. The
Options reference lists the key.

`native_suggestions` (`off` or `on`, default `off`) sets whether
`/implementation:implement-dispatch` offers `/batch`, a Claude Code command only you can run. A
repository's `native_suggestions` in `docs/conventions/implementation.yaml` beats the option. A run
called with `--unattended` never offers it and, with the value `on`, writes
`Withheld suggestion (unattended): /batch` instead; with `off` it writes neither.

Testing cadence is project policy. TDD remains the fallback when the consuming project's
`CLAUDE.md` or rules do not declare another cadence. To opt out, add an explicit project
instruction, for example:

```markdown
## Testing

Use tests-after for implementation work; do not use test-first TDD.
```

`/implementation:implement` follows that project instruction in every execution mode.

### Narrowing the phase-verifier's Bash

`implementation:phase-verifier` keeps `Bash` for diffs, greps, and read-only checks, so its
read-only contract is enforced by its prompt, not by its tool list. The only instrument that keeps
`Bash` while blocking specific commands is a Bash deny rule in `permissions.deny`. A
`disallowedTools` entry with a specifier removes the whole tool, and a plugin agent's own `hooks`
and `permissionMode` frontmatter are ignored. A deny rule applies to the whole session, the main
conversation and every subagent, so deny only commands no one in the session should run. For
example, in the project's `.claude/settings.json`:

```json
{
  "permissions": {
    "deny": ["Bash(git push *)", "Bash(git reset --hard *)"]
  }
}
```

A Bash rule matches the command text, not the program: `Bash(git push *)` does not stop
`git -C . push`, and `Bash(rm *)` does not stop `bash -c 'rm ...'`. Treat it as a guard against
the usual invocation, not a security boundary; use sandboxing for enforcement that does not depend
on command text.

The verifier also holds `PowerShell`, which a Bash rule does not cover. Deny the same commands as
`PowerShell(...)` rules (for example `"PowerShell(git push *)"`) where the PowerShell tool is
available.

Basis: the Claude Code sub-agents page ("Control subagent capabilities": `disallowedTools`
specifiers and Bash deny rules; "Choose the subagent scope": fields ignored for plugin
subagents) and the permissions page ("What a Bash rule doesn't match"), at
<https://code.claude.com/docs/en/sub-agents> and
<https://code.claude.com/docs/en/permissions>.

### Option details

**`implement_dispatch_wave_cap`.** The cap is the size of one dispatch wave. Give a whole number of
rows; a fractional value is floored since a row is discrete. The cap bounds all worker rows in
flight in a wave, whichever plan phases and worktrees they come from. Rows that share a worktree under the default
worker authority are further serialized to one at a time, whatever the cap allows. A chaining
caller that passes `--wave-cap` is, for example, `/work-items:work` threading its
`work_dispatch_concurrency_cap`. This key declares no default, so an unset value stays
distinguishable from a configured one.

**`verify_mechanical_phases`.** Each phase passes the build/test gate. At `verification: light`,
the default, no verifier runs. At `standard` one fresh-context verifier checks the whole run at
completion; a plan line `Verify: per-phase` (on a phase or the whole plan) or `verification: strict`
adds a verifier at a phase's boundary. `true`
sends every phase, mechanical ones included, to the verifier at its boundary. A repository sets it
for everyone with `verify_mechanical_phases: true` in `docs/conventions/implementation.yaml`
(schema: `schemas/implementation.schema.json`). `true` in either layer wins, so neither layer can
switch off the other's `true`. Resolution and the root rule:
[`reference/config.md`](reference/config.md).

**`integration_posture`.** `day-one` and `minimal` apply to features, fixes and config changes; a
refactor never changes behavior under any value. A repository's
`docs/conventions/implementation.yaml` `integration_posture` key overrides this option.

**`refactor_compat`.** `same-wave` never deletes a shape that external consumers (a public API, a
published package) depend on. A repository's `docs/conventions/implementation.yaml`
`refactor_compat` key overrides this option.

**`competing_attempts` and `competing_attempt_count`.** They act only on a phase `/planning:plan`
marks `multi-shape`; every other phase gets one attempt. Attempts count against the dispatch wave
cap. A repository's `docs/conventions/implementation.yaml` keys of the same names override these
options. Resolution and the root rule: [`reference/config.md`](reference/config.md).

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `implement_dispatch_wave_cap` | number, *min 1* | *(none)* | Maximum worker rows /implementation:implement-dispatch runs at once in one wave, counting rows from every plan phase in it. Leave unset to keep the internal 3-5 wave default. A fractional value is floored. A --wave-cap argument from a chaining caller takes precedence for that invocation. |
| `verify_mechanical_phases` | boolean | `false` | When on, implement and implement-dispatch check every phase, mechanical ones included, with a fresh-context verifier. Off (default): the verification level decides (standard: one at completion; light, the default: none). True here or in a repository's docs/conventions/implementation.yaml wins. |
| `drain_cadence` | string | `"on-arrival"` | When /implementation:implement-dispatch reads worker returns. on-arrival (default): each return as it comes in. batched: held until the orchestrator step in progress finishes, for long multi-wave runs. A repository's docs/conventions/implementation.yaml drain_cadence key overrides this value. |
| `code_writing` | string | `"inline"` | Who writes the code in /implementation:implement. inline (default): this session edits, unless the plan routes phases to workers. dispatch: implement-dispatch workers write every plan phase. A repository's docs/conventions/implementation.yaml code_writing key overrides it. |
| `per_unit_check` | string | `"pilot"` | How /implementation:implement checks a change applied at three or more sites. pilot (default): apply it to a few units, check them, then apply the rest with one check at the end. every: check after each unit. A repository's docs/conventions/implementation.yaml per_unit_check key overrides it. |
| `integration_posture` | string | `"by-kind"` | How far /implementation:implement reshapes surrounding code without an approved plan. by-kind (default): a feature redesigns the code it lands in as if built in from the start, a fix or config change stays minimal, a refactor keeps the plan's scope. day-one: all redesign. minimal: all stay minimal. |
| `refactor_compat` | string | `"same-wave"` | What an /implementation:implement refactor does with the old shape. same-wave (default): update all call sites and remove it in that same change, unless code outside the repository relies on it. deprecate: keep an adapter with a removal condition. A repository's implementation.yaml overrides it. |
| `competing_attempts` | string | `"suggest"` | What /implementation:implement-dispatch does with a plan phase marked multi-shape. suggest (default): offer several attempts with a cost line. auto: run them without asking. off: one attempt, as for any phase. A repository's docs/conventions/implementation.yaml key overrides it. |
| `competing_attempt_count` | number, *min 2, max 5* | `3` | How many attempts /implementation:implement-dispatch runs for a multi-shape phase when competing attempts run: a whole number from 2 to 5, default 3. A repository's docs/conventions/implementation.yaml key overrides it. |
| `native_suggestions` | string | `"off"` | Whether skills suggest Claude Code commands only you can run, such as /batch. off (default) hides them; on shows them in attended runs. A repository's native_suggestions in implementation.yaml beats this option. |

### How to set these

Set the options above for `implementation@<marketplace>`, replacing `<marketplace>` with the
marketplace you installed this plugin from:

- **In a session or headless:** [`/plugin` in a session](https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session) or
  [`claude plugin configure`](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure). The configure command is the preferred
  headless route in the [plugin-reconfiguration convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/plugin-reconfiguration/README.md), which records its limits.
- **By hand:** under [`pluginConfigs`](https://code.claude.com/docs/en/settings-reference#pluginconfigs) in your **user** settings.

Do **not** uninstall the plugin to reconfigure it: see [What an uninstall deletes and keeps](https://code.claude.com/docs/en/plugins/cli-reference#what-an-uninstall-deletes-and-keeps).
For a Claude Code release without `plugin configure`, see [Plugin install](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install).

### Upstream documentation

- [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration)
- [Plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
- [Plugin install options](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install)
- [Plugins and skills settings](https://code.claude.com/docs/en/settings-reference#plugins-and-skills)
- [Settings files and who they affect](https://code.claude.com/docs/en/settings#settings-files-and-who-they-affect)
- [Manage installed plugins](https://code.claude.com/docs/en/plugins/install#manage-installed-plugins)

<!-- END GENERATED: plugin options -->

## License

MIT (SPDX-License-Identifier: MIT).
