# Friction classes

The classify agent assigns every event key in `friction.json` one class. `class_hint` is the
script's guess from the event kind alone; the agent reads the evidence session before it agrees.

| Class | Meaning | Typical event keys | Usual cause | Route |
|---|---|---|---|---|
| A | The person wanted to be in the loop, and the agent acted without them | `interrupt`, `correction`, `agent-ask/correction` | An instruction that let the agent decide a design or policy point | An instruction change, proposed through `/corrections:codify` when the `corrections` plugin is enabled, else written into the brief as the line to add |
| B | The work was meant to be autonomous, and the agent stalled, asked, handed the person a step, or stopped | `handoff/*`, `user-command`, a `rule` denial with no prompt host | A gate the lane cannot pass, or agent behavior that treats the person as the message bus | Remove the gate, script the step once, or add a standing instruction to proceed |
| C | The agent asked a question with an obvious recommended answer | `agent-ask/approve`, `approve-reply`, an `AskUserQuestion` answered with its recommended options | Instructions that ask before acting on reversible, authorized work | An instruction to proceed on the recommendation for reversible, authorized work, and to batch the rest |
| D | A tool, permission or classifier block the person had to work around | `denied/*`, `prompt-approved` | A missing allow rule, an ask rule, a command shape that defeats prefix rules, a hook, or a classifier category | `friction.py cause` hint: allowlist (`/fewer-permission-prompts`), classifier entry (`/harness-config:draft-auto-mode-rules`), command shape, hook alternative, or keep |
| E | Anything else: pace, scope drift, no clear close-out | perf signals, `agent-ask/other` | Serial work, deferred scope pulled forward, no stated stop | A process change in the plan |

## Keep or remove

Not every block is friction to remove. Keep a block that protects the person from something they
did not decide: credential exploration, creating unsafe agents, an unreviewed production apply,
self-modification the person has not approved. For those, lower the cost instead: one batched
approval and one reviewed script per change set. Recommend removal only for a block whose every
occurrence the person approved or worked around.

## Event keys

A key is `kind[/cause][/hook][/reason][/reply]`:

- `denied/classifier/<category>`: the auto-mode classifier's bracketed category, or `unexplained`.
- `denied/hook/<plugin or label>/<first line>`: a PreToolUse hook block.
- `denied/rule/<reason type or code>`: a permission rule denial, keyed by the decision's
  `reasonCode` (such as `bashMiss:no-rule-match`) when it has no reason type; for one with no
  prompt host, see the ask-rule entry in [the skill's Gotchas](../SKILL.md#gotchas).
- `denied/observer`: the session-flow observer refused the call (its tool error opens with the
  observer's flag line); judge each on whether the flag held, not as a permission rule.
- `denied/user-rejected`: the person declined at a prompt. The collector keys a `user-rejected`
  denial whose decision source is `config` as `denied/rule`, or `denied/hook` for a `hook:` reason
  code, never as the person declining. No docs page covers these transcript fields; the records
  the rule rests on are replayed from the audit-sessions test fixture
  `fixtures/friction/user-rejected-kinds.jsonl`.
- `denied/cancelled`: the person sent a message or pressed Esc while the call was in flight
  (`toolDenialKind: cancelled`); `friction.py cause` hints `person-interrupted`. Check whether the
  agent was heading somewhere the person did not want: class A or E. The event stays counted.
- `prompt-approved`: the person approved a permission prompt. The collector does not count a
  decision with `reasonType: rule` as one, whatever its `user_*` source. When `reasonCode` is
  present, `friction.py cause` classifies the prompt by who asked (falling back to rule and shape
  heuristics for older records without `reasonCode`):
  - `hook-ask` (`hook*`, carrying the asking hook name in `hook` and the `cause` group key): route
    to a hook change that lowers cost (message or canonical alternative) or keep — never an allow
    rule.
  - `safety-check` (`safetyCheck`): route to command shape or keep.
  - `outside-working-dirs` (`workingDir`): route to `additionalDirectories` or command shape.
  - `classifier-ask` (`classifier*`): route to a classifier entry
    (`/harness-config:draft-auto-mode-rules`).
  - `ask-rule` (`rule*` or matching ask rule): review the ask rule.
- `agent-ask/<reply>`, `handoff/<reply>`: what the person replied: `approve`, `correction`,
  `rejected` or `other`. A hand-off is read from the agent's whole last message, including a
  `Needs you` or `Decision needed` section; `handoff/rejected` means the reply's first line asked
  the agent to do the step itself ("do it for me"), so the step was the agent's to run.
- `user-command`, `correction`, `approve-reply`, `interrupt`.
- `subagent-stop`: an interrupt marker in a subagent or Workflow agent transcript; it maps to no
  class, since the person's own stop is the main side's `interrupt`.

Every event carries `side` (`main` or `sub`), `agent` (the subagent type), `no_prompt_host` (a
headless session), `shape` and `flags` (for a shell call: `cd-prefix`, `env-prefix`, `compound`,
`redirect`, `heredoc`, `substitution`, `multiline`; for a file: `claude-config`, `outside-cwd`).
The collector reads Workflow agents' transcripts (`subagents/workflows/wf_*/agent-*.jsonl`) too:
their events carry side `sub`, `agent` null, and `workflow`, the `wf_*` directory name, so `sub`
counts and rows include them.
A `denied` or `prompt-approved` event also carries `tool_use_id`. The collector keeps one such event
per call and kind in a session and counts the repeated result records it skipped in
`duplicates_dropped`; `mine` reports their total.
