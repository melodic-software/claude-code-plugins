---
description: "Resolve model/effort routing by agent role in a run (defaults/override config, single-agent/fan-out JSON; fan-out stays off frontier models unless config opts in); `vendors` picks Claude/Codex/Gemini model/effort by work type, defaults first. Use when 'model routing', 'which model for subagents', 'what effort for workers', or `args.roles` workflow."
argument-hint: "<<role>|all|vendors <task>> [workload] [session=<alias>]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: session
  summary: Resolve model and effort per agent role for a multi-agent run
allowed-tools: ["Bash(${CLAUDE_SKILL_DIR}/scripts/route.sh:*)", "Bash(${CLAUDE_SKILL_DIR}/scripts/fetch-boards:*)", "Bash(${CLAUDE_SKILL_DIR}/scripts/vendor-decide:*)", "Bash(${CLAUDE_SKILL_DIR}/scripts/vendor-state:*)", "Bash(external-agents models:*)", "Bash(${CLAUDE_SKILL_DIR}/scripts/delegate:*)", "Bash(command -v external-agents)"]
shell: bash
hooks:
  PreToolUse:
    # Denies a main-thread Read under any fetch-boards --out directory (raw
    # page files, .parsed.json sidecars, records files); fetch-boards marks
    # that directory. A board-reader subagent's Read passes.
    - matcher: "Read"
      hooks:
        - type: command
          command: node
          args: ["${CLAUDE_PLUGIN_ROOT}/hooks/route-read-gate.mjs"]
---

# Route

Keys, layers and the fan-out guard are defined in
[`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md);
read it when a note or a user question concerns a key, a layer or the guard.

## Arguments

- `<<role>|all>`: one of `orchestrator`, `worker`, `verifier`, `retrieval`, or
  `all` for the whole map.
- `[workload]`: optional, the second bare argument; applies the role's
  `workloads.<w>` keys. The bundled layer declares `code`, `research` and
  `mechanical`; a config layer may declare more (`workloads.<w>: true`).
- `session=<alias>`: the session model's alias. When the caller did not pass
  one, fill it from your own model ID: the alias (`best`, `opus`, `sonnet`,
  `fable`). `haiku` is forbidden (`${CLAUDE_PLUGIN_ROOT}/reference/routing-rubric.md`) and fails
  closed. When you cannot tell, omit it; the resolver then treats the session as
  frontier, so fan-out stages name `fanout.model`.

## Vendors

When the first argument is `vendors`, the rest is the task to place: read
[`${CLAUDE_SKILL_DIR}/context/vendors.md`](context/vendors.md) now and follow it in place of the
rest of this file, except where it names a section here. No other argument reads it. In that file
`<plugin-root>` is `${CLAUDE_PLUGIN_ROOT}`, `<skill-dir>` is `${CLAUDE_SKILL_DIR}`, and
`<role_map_file>` is `${user_config.role_map_file}`.

## Run

```bash
${CLAUDE_SKILL_DIR}/scripts/route.sh $ARGUMENTS --user-file '${user_config.role_map_file}'
```

Append `session=<alias>` when `$ARGUMENTS` carries none and you know your model
family. Keep `--user-file` exactly as written: it names the user layer's file,
and the resolver reads an empty or unsubstituted value as no user layer.

## Output

The JSON exactly as printed, in one fenced `json` block. Below it, one line per
role in this form:

```text
<role>: single <model|inherit: omit the model option> @ <effort>; fanout <model|inherit: omit the model option> @ <effort> (basis: model <basis>, fanout model <basis>, effort <basis>)
```

Write `inherit: omit the model option` wherever a variant's `omit_model` is
true, so a caller copying the line passes no model and the agent runs on the
session model. Each `<basis>` is the role's `basis` entry as printed:
`upstream` (an upstream statement sets it), `judgment` (no upstream statement
does; the reason is in `defaults.yaml`), `config` (a consumer layer set it) or
`unrecorded`; the fanout model's basis is the guard's when `guarded` is true.
After the per-role lines, write this line as is:

```text
Effort above maxEffortLevel runs at the cap; see reference/config.md "Hard cap".
```

Then list every entry of `notes` (a skipped layer, a rejected value, an ignored
key) as written. Any `haiku` value in a layer is rejected fail-closed per
[`${CLAUDE_PLUGIN_ROOT}/reference/routing-rubric.md`](${CLAUDE_PLUGIN_ROOT}/reference/routing-rubric.md).
Exit 2 means an unknown role, workload, forbidden session model (`haiku`), or
argument: relay the valid roles or declared workloads from the error and stop.

A caller launching a workflow passes the JSON's `roles` object as
`args.roles`, unchanged. A caller spawning a subagent through the Agent tool
with no named type applies one variant to that call: it passes the variant's
model as `model`, or omits `model` when `omit_model` is true, and always
passes its effort as `effort`.

- **Pointer**: when a routed Agent dispatch runs at a different level than
  the one passed, or you need the values the call accepts, fetch
  [sub-agents: choose an effort level](https://code.claude.com/docs/en/sub-agents#choose-an-effort-level),
  [sub-agents: choose a model](https://code.claude.com/docs/en/sub-agents#choose-a-model)
  and [model config: set the effort level](https://code.claude.com/docs/en/model-config#set-the-effort-level)
  live.

## What this skill does not do

- Write any configuration layer. That is `/multi-agent:setup apply`.
- Route a named agent. An agent dispatched by its own type, such as
  `implementation:implementer`, `implementation:scoped-implementer` or
  `implementation:phase-verifier`, owns its tier through its own frontmatter
  and its dispatcher's rules. The map governs generic `agent()` calls and
  Agent dispatches without a named type.
- Choose between a workflow and subagents. That is `/multi-agent:assess`.
- Check the defaults against upstream. That is `/multi-agent:audit-defaults`.

## Next

/multi-agent:audit-defaults
Rechecks a default that looks wrong for the current models.

## Related

- Deciding workflow vs subagent vs single context: /multi-agent:assess.
- Writing user, team, or local role-map overrides: /multi-agent:setup.
- Delegating to Codex after vendors lookup: /external-agents:codex.
- Delegating to Antigravity after vendors lookup: /external-agents:antigravity.

## Gotchas

- Only aliases are accepted. A full model id in a layer is rejected and the
  layer below supplies the key. Why aliases: [Model aliases](https://code.claude.com/docs/en/model-config#model-aliases).
- `fanout` and `single` differ only under a frontier or unknown session. Under
  an Opus session both say `inherit`, and `opus` would name the same model.
- The map never routes a named agent (`agentType`, or an Agent dispatch by
  subagent type), so the fan-out guard does not reach it on its own. Its
  dispatcher may pass `model` or `effort` on the call; for which source wins
  over the definition's pins, see the pointer record under Output. Keeping a
  named agent such as `scoped-implementer` off a frontier session model is
  that dispatcher's rule to keep.
- The route output never reflects `maxEffortLevel`; the cap applies at run
  time.
- The bundled defaults set only the `mechanical` workload, which runs the
  worker on `sonnet`; `code` keeps the role's model, and any other workload key
  comes from a config layer. A caller that wants the session model for
  mechanical work sets `roles.worker.workloads.mechanical.model: inherit`.
- Team and personal override layers resolve against the repository root of the working
  directory. Inside a second worktree, run from that worktree.
