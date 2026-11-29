# Routing eval: retrieval cases

The retrieval role's cases for the paired model-routing eval
([#6901](https://github.com/melodic-software/claude-code-plugins/issues/6901)), with the arm
configuration each setup needs. The paid runs belong to the run slice
([#10022](https://github.com/melodic-software/claude-code-plugins/issues/10022)).

## The cases

The six baseline `rt-*` cases ask codebase-retrieval questions (locate code, trace callers, or where
something happens). `fixtures/snapshot.sh`, called by each baseline case's `scaffold.sh`, extracts
`plugins/multi-agent` and `plugins/evals` as they stood at commit
`af668bcb5c5380bb867be64f4d2cec96ce911bd3` into the run's workspace with `git archive`, so every
arm searches the same files. Run those cases from a clone that holds that commit; in one that does
not, such as a shallow clone, the scaffold exits non-zero and the run scores 0.

The three `rt-hard-*` cases ([#17732](https://github.com/melodic-software/claude-code-plugins/issues/17732))
test harder retrieval synthesis: weighing conflicting sources, tracking a fact that changed across
versions, and checking a primary source against misleading secondary summaries. Each `rt-hard-*`
case's `scaffold.sh` writes synthetic offline fixture documents directly into the workspace, with no
network access and no git history dependency.

The three `rt-hard2-*` cases follow because both arms scored 1.00 on the `rt-hard-*` set
([result](https://github.com/melodic-software/claude-code-plugins/issues/17732#issuecomment-7252041109)):
there each authoritative file labels itself. In the `rt-hard2-*` cases no file names the answer.
The answer comes from chaining five or more files, merging layered configuration into a complete
set scored all-or-nothing, or applying a documented effective-time rule across about 6,000
near-identical log lines, with a decoy at every step. Their prefix keeps them outside the
`rt-hard-*` glob, so the recorded decision rule below still selects the set it was written for.

Every grader is a deterministic `regex` over the final reply, and each has must-pass and must-fail
answers under `samples/`. No case has an `llm` or `baseline` grader, so no judge model scores a run
and no grader needs calibration. Each answer key was read off the snapshot's or fixture's files.

| Case | Kind | Answer |
| --- | --- | --- |
| `rt-haiku-note-site` | Where it happens | `plugins/multi-agent/scripts/resolve-roles.sh`, `role_json` |
| `rt-resolver-callers` | Trace callers | `route.sh`, `setup.sh` and `list-pointers.sh` under `plugins/multi-agent/skills/` |
| `rt-call-matches-callers` | Trace callers | `grade_tool_used`, `grade_tool_order` |
| `rt-python-only-syntax` | Locate code | `validate-cases.py` in the evals plugin's validate skill, `python_only_tokens` |
| `rt-fetch-host-gate` | Where it happens | `plugins/multi-agent/hooks/drift-checker-fetch-gate.mjs`, `decide`, `FETCH_HOSTS` |
| `rt-frontier-guard` | Where it happens | `plugins/multi-agent/scripts/resolve-roles.sh`, `role_json`, fallback `opus` |
| `rt-hard-conflicting-sources` | Conflicting sources | `docs/contracts/webhook-delivery.md`, `90`, `decorrelated` |
| `rt-hard-version-changed-fact` | Version-changed fact | `zstd`, `--codec`, `3.0.0` |
| `rt-hard-primary-source-claim` | Primary-source claim | `denied`, `ERR_EXPORT_SCOPE_REQUIRED`, `src/authz/export_gate.py` |
| `rt-hard2-multi-hop-escalation` | Multi-hop chain | `job-417`, `osprey`, `7` |
| `rt-hard2-exhaustive-flag-merge` | Exhaustive set | `8`; `ai_summaries`, `audit_stream`, `bulk_export`, `dark_mode`, `graph_search`, `prorated_upgrades`, `sso_saml`, `tax_engine_v2` |
| `rt-hard2-effective-time-needle` | Needle at length | `k-orc-0420`, `2025-06-29`, `k-orc-0302` |

Check the cases before a paid run with
`/evals:validate plugins/multi-agent/evals/routing/retrieval`.

## Pre-run decision rule (hard retrieval)

Fixed before the paid run ([decision comment](https://github.com/melodic-software/claude-code-plugins/issues/17732#issuecomment-7086389928)):

- **Arms:** `sonnet-medium` vs `opus-medium`.
- **Cases measured:** the three `rt-hard-*` cases only (run with `--case 'rt-hard-*'`, since the
  six baseline `rt-*` cases already scored near 1.00 across arms in `#10022`):

```bash
claude plugin eval plugins/multi-agent --case 'rt-hard-*' --scaffold --ablation none --model <model>
```

- **Threshold:** change the `retrieval` role default in `plugins/multi-agent/reference/defaults.yaml`
  only if `opus-medium` beats `sonnet-medium` by at least `0.25` pass rate across the three
  `rt-hard-*` cases; otherwise keep `sonnet`.
- **Recording:** record the measured outcome in `defaults.yaml`'s `retrieval` basis; any default
  change lands in a separate follow-up pull request.

## Arms

Each arm runs the same command from the repository root, with `CLAUDE_CODE_EFFORT_LEVEL` set to the
arm's level in the shell's environment. Arms differ only in the model and the effort level:

```bash
claude plugin eval plugins/multi-agent --case 'rt-*' --scaffold --ablation none --model <model>
```

- `--scaffold` runs `scaffold.sh`; without it the workspace stays empty.
- `--ablation none` runs one arm per case: the comparison is between models, not with and without
  the plugin.
- `--model` sets the agent's model and overrides any case `model`. No case sets one.
- `CLAUDE_CODE_EFFORT_LEVEL` sets the effort level and takes precedence over `--effort`, `/effort`
  and the settings keys, though a `maxEffortLevel` cap still applies. A run inherits only an allowlist of the shell's environment. The `env`
  row says that list includes most `CLAUDE_CODE_*` configuration, but it does not name the
  variables. Confirm that the level reaches the run before comparing arms.

| Arm | `--model` | `CLAUDE_CODE_EFFORT_LEVEL` | Advisor |
| --- | --- | --- | --- |
| `haiku-high` | `claude-haiku-5-5` | `high` | none |
| `haiku-xhigh` | `claude-haiku-5-5` | `xhigh` | none |
| `haiku-opus-advisor` | `claude-haiku-5-5` | `high` | `claude-opus-5-5`, with Anthropic's Haiku coding prompt |
| `sonnet-low` | `claude-sonnet-5-5` | `low` | none |
| `sonnet-medium` | `claude-sonnet-5-5` | `medium` | none |
| `sonnet-high` | `claude-sonnet-5-5` | `high` | none |
| `opus-low` | `claude-opus-5-5` | `low` | none |
| `opus-medium` | `claude-opus-5-5` | `medium` | none |

The advisor arm uses `high` because the
[routing rubric](../../../reference/routing-rubric.md#the-rule) runs a Haiku role at `high`. Its
system prompt is the advisor tool page's
[alternative system prompt for Haiku on coding workloads](https://platform.claude.com/docs/en/agents-and-tools/tool-use/advisor-tool#alternative-system-prompt-for-haiku-on-coding-workloads).
The page measured that prompt on Haiku 4.5, not Haiku 5.5. It reports that a close variant lowered
accuracy on a browse-comprehension benchmark, and it suggests its default blocks when a workload
mixes coding with substantial lookup or retrieval, which these cases are. Record the prompt the arm
ran with.

`claude plugin eval` does not run this arm as written. It has no advisor option, and a run loads
none of your user settings. No documented environment variable sets an advisor, and
`append_system_prompt` is a per-case field, so it cannot differ by arm. The run slice decides how
to run this arm.

## Sources

Read 2026-10-25. Recheck when `claude plugin eval` gains an advisor or effort option, or when any
of these sections changes:

- [Plugin evals](https://code.claude.com/docs/en/plugin-evals): command options, `prompt.md` and
  `case.yaml` fields, and how runs are isolated.
- [Adjust effort level](https://code.claude.com/docs/en/model-config#adjust-effort-level) and the
  `CLAUDE_CODE_EFFORT_LEVEL` row of [environment variables](https://code.claude.com/docs/en/env-vars).
- [Enable the advisor](https://code.claude.com/docs/en/advisor#enable-the-advisor) and
  [choose an advisor model](https://code.claude.com/docs/en/advisor#choose-an-advisor-model).
- The advisor tool page's
  [model compatibility](https://platform.claude.com/docs/en/agents-and-tools/tool-use/advisor-tool#model-compatibility)
  table, for the model IDs.
