# Upstream source: Claude Code releases

What this marketplace decided about its own components in response to Claude Code releases, and
the problem each decision solves. Nothing here restates a changelog item: upstream owns that text at
`https://code.claude.com/docs/en/changelog.md`, and a copy only drifts. A release that produced no
decision leaves no row. The harness facts a skill restates stay in that skill under the
upstream-drift convention; a correction to one of them is recorded in the owning plugin's
CHANGELOG, and this file points at it rather than repeating it.

**Last audited upstream state:** changelog through `2.1.334`. `2.1.327` through `2.1.332` were
read by the release lane release by release, their handoffs in
[#16982](https://github.com/melodic-software/claude-code-plugins/issues/16982),
[#17375](https://github.com/melodic-software/claude-code-plugins/issues/17375),
[#17555](https://github.com/melodic-software/claude-code-plugins/issues/17555) and
[#17713](https://github.com/melodic-software/claude-code-plugins/issues/17713) (`2.1.327` to
`2.1.330`) and in five per-row issues for `2.1.331` and `2.1.332`
([#18599](https://github.com/melodic-software/claude-code-plugins/issues/18599) to
[#18601](https://github.com/melodic-software/claude-code-plugins/issues/18601),
[#18984](https://github.com/melodic-software/claude-code-plugins/issues/18984),
[#18985](https://github.com/melodic-software/claude-code-plugins/issues/18985)); every issue those
runs filed is closed. `2.1.333` and `2.1.334` were read on 2026-12-02 as a batch of 22 lane-filed
issues; [#20288](https://github.com/melodic-software/claude-code-plugins/issues/20288) and
[#20410](https://github.com/melodic-software/claude-code-plugins/issues/20410) stay open as filed
rows. `2.1.326` was not read release by release: it was past the replay cap, so on 2026-11-18 the components were
rechecked against the current docs instead
([#16655](https://github.com/melodic-software/claude-code-plugins/issues/16655)). That recheck
checked every tracked link into the docs against the page and its rendered anchors, checked each
Claude Code environment variable the repository names against the docs, and searched the
repository for the identifiers named by the `2.1.323` through `2.1.326` items that removed,
deprecated or re-defaulted a setting, key or flag. It read against their records only the pages
behind the 2.1.319 and 2.1.321 docs-lag rows, the 296-003 row, the userConfig gotcha, the
`--resume --bg` decline, and the open `2.1.325` handoffs; every other page got the link check
only. `2.1.323` and `2.1.325` were read by the release lane, their handoffs open in
[#15693](https://github.com/melodic-software/claude-code-plugins/issues/15693) and
[#16035](https://github.com/melodic-software/claude-code-plugins/issues/16035); the changelog has
no `2.1.324` block. `2.1.321` and
`2.1.322` were read release by release as raw markdown on 2026-11-11; no `2.1.320` was published.
`2.1.319` was read by the release lane, its handoffs in
[#14033](https://github.com/melodic-software/claude-code-plugins/issues/14033). Releases
`2.1.257` through `2.1.296` were read release by release as raw markdown. Releases `2.1.297` through
`2.1.318` were not: that range was past the replay cap, so on 2026-11-04 the components were
rechecked against the current docs instead
([scope](https://github.com/melodic-software/claude-code-plugins/issues/10456#issuecomment-6632074022),
[#13286](https://github.com/melodic-software/claude-code-plugins/issues/13286)). Every tracked link
into the docs was checked against the page, and the ten pages with over 100 links from this
repository were read against the records that cite them; every other page got the link check only.
Git history of this file records *when*; this line records only *what was read*.
`/harness-ops:changelog status` reads this line; the default range for `diff` and `apply` runs from
it to the newest published release.

- **Pointer**: for what a release after the marker changed, fetch
  <https://code.claude.com/docs/en/changelog> live.
- **As of**: 2026-12-03
- **Recheck trigger:** a new release block appears above the version on the marker line. Nothing
  before `2.1.257` was read release by release; the fleet's coverage of older releases, and of the
  rechecked range, rests on each skill's own verification stamps and the docs-conformance rechecks
  those stamps trigger.

Rows below are the decisions from the `2.1.257` through `2.1.296` read. The recheck added no rows:
its fixes are in the pull requests that
[#13286](https://github.com/melodic-software/claude-code-plugins/issues/13286) lists. The 2026-11-18
recheck added no rows either; it updated the 296-003 docs-lag row, removed the 319-005 docs-lag
row because settings-reference now lists `permissions.denyInsteadOfPrompting`, and routed what it
did not fix in the pull request that moved the marker. A record names
the pull request that first carried the apply, or this file when the apply is on the branch that
introduces the ledger. Pages fetched again on 2026-09-28 for the rows in this file did not move the
marker: later releases were not read as a range.

Rows whose items fall in `2.1.265` through `2.1.296` come from a read of that range; every row is
applied in a merged pull request, nominated, declined, or deferred. A row whose decision starts
with "Deferred" names the issue that tracks it.

## Corrected

| Decision | Items | Owner surface | Record |
|---|---|---|---|
| Model ladder: `fable` resolves to Fable 5.1; gateway sessions still resolve to Fable 5 | 257-001, 257-090, 260-015 | `docs/plugin-philosophy.md`; playbooks boris | [#5154](https://github.com/melodic-software/claude-code-plugins/pull/5154) |
| On Fable 5.1, an effort change keeps the prompt cache | 260-049, 257-005 | `docs/plugin-philosophy.md` | [#5154](https://github.com/melodic-software/claude-code-plugins/pull/5154) |
| Opus 5.5 starts at `medium` unless an explicit choice (`CLAUDE_CODE_EFFORT_LEVEL`, `--effort`, `/effort`) or a saved level sets one; a top-level `effortLevel` in the user settings file does not count for Opus 5.5 and still applies on Opus 5, Fable 5.1 and earlier; `effortLevel` in project, local or managed settings or via `--settings` applies to every model | 257-083 | playbooks boris autonomy | [#5154](https://github.com/melodic-software/claude-code-plugins/pull/5154) |
| Bundled `claude-api`: prompt-audit steps held through the 2.1.282 read; model-migration gained an eval section and refreshed samples in 2.1.260 | 260-050 | audit-instructions criteria | this file |
| 1M-context compact happens shortly before the limit | 260-047 | context-usage README | [#5156](https://github.com/melodic-software/claude-code-plugins/pull/5156) |
| Read/Edit deny covers redirect targets; the reverted 2.1.259 Bash-argument widening stays out | 257-052, 259-007, 260-040 | harness-config `required-permissions.md` | [#5156](https://github.com/melodic-software/claude-code-plugins/pull/5156) |
| Project `defaultMode: "bypassPermissions"` is ignored, like `"auto"` | 257-089 | audit-permission-state C2 | [#5154](https://github.com/melodic-software/claude-code-plugins/pull/5154) |
| Under `allowManagedPermissionRulesOnly`, `--allowedTools` is ignored and `--disallowedTools` plus session deny/ask survive reload | 257-034 | audit-permission-state criteria; `permission-merge.sh` | [#5159](https://github.com/melodic-software/claude-code-plugins/pull/5159) |
| Ask-rule quote is on the auto-mode config page; #42797 is closed; #83766 is open; compound and subshell paths prompt | 257-044 | audit-permission-state criteria | [#5159](https://github.com/melodic-software/claude-code-plugins/pull/5159) |
| `strictPluginOnlyCustomization` is `true` or a per-surface array; `"mcp"` blocks user and project MCP servers | 257-031 | `required-permissions.md`; hook-coverage reading | [#5159](https://github.com/melodic-software/claude-code-plugins/pull/5159) |
| Interactive `!` shell-mode runs outside the sandbox | 260-057, 257-029 | `required-permissions.md` | [#5156](https://github.com/melodic-software/claude-code-plugins/pull/5156) |
| Unparsable managed settings refuse startup; unparsable user settings pause the retention sweep | 259-023 | audit-permission-state; audit-performance | [#5156](https://github.com/melodic-software/claude-code-plugins/pull/5156) |
| Server-managed settings cache at `~/.claude/remote-settings.json`; merge is `managedSourcesBehavior`, with `awsPairs` and `ripgrep` taken whole | 257-085, 261-001, 257-084 | `lib/managed-scope.sh`; audit-permission-state | [#5159](https://github.com/melodic-software/claude-code-plugins/pull/5159) |
| Only `deniedMcpServers` removes a managed connector | 259-035 | context-budget connectors lever | [#5154](https://github.com/melodic-software/claude-code-plugins/pull/5154) |
| `/reload-plugins` runs in `-p` and SDK sessions; an in-context loop is unprobed | 260-003 | lanes `refresh.md` | [#5156](https://github.com/melodic-software/claude-code-plugins/pull/5156) |
| Worktree isolation is four named checks; the `$`-free precompute rule holds for git blocks | 257-054, 259-029 | source-control worktree `SKILL.md` (four checks); `docs/conventions/gather-block/README.md` (composition); skill-authoring precompute | [#5156](https://github.com/melodic-software/claude-code-plugins/pull/5156) |
| `/context` counts with the token-counting API, or a local estimate from 2.1.261 | 261-041, 261-018 | context-budget | [#5156](https://github.com/melodic-software/claude-code-plugins/pull/5156) |
| CLI instruction surfaces include the append-system-prompt file flags | 261-003 | `docs-hygiene:write-for-agents` | [#5154](https://github.com/melodic-software/claude-code-plugins/pull/5154) |
| Permission rules may contain `)`; text after the close is `Malformed Tool(content) rule`; an unusable deny guards the literal path | 260-007, 260-008, 260-046, 260-052 | permission-plane lint C6; permission-rule-check | [#5159](https://github.com/melodic-software/claude-code-plugins/pull/5159) |
| Auto mode prompts once before a read outside the working directories; Read, Grep, Glob, and LSP can be fenced | 257-007 | `required-permissions.md` | [#5156](https://github.com/melodic-software/claude-code-plugins/pull/5156) |
| Task-tool steps branch on whether the task tools are present, with the skill's checklist file as the fallback | 268-016 | code-tidying batch-simplify | [#6751](https://github.com/melodic-software/claude-code-plugins/pull/6751) |
| Handoff and workflow branch on task-tool presence instead of mandating a live `TaskList` call | 268-016 | session-flow handoff, workflow | [#6752](https://github.com/melodic-software/claude-code-plugins/pull/6752) |
| The pull-request monitor finds and stops its watch by the task id it got when arming, not through `TaskList` | 268-016 | source-control pull-request `monitor.md` | [#6753](https://github.com/melodic-software/claude-code-plugins/pull/6753) |
| Monitor watches pass `timeout_ms` and re-arm on expiry; no watch is described as session-persistent | 271-015 | source-control pull-request, babysit-prs | [#6753](https://github.com/melodic-software/claude-code-plugins/pull/6753) |
| The `--bare` lever names every bucket bare mode drops, not only memory files | 286-012 | context-budget `levers.json` | [#6778](https://github.com/melodic-software/claude-code-plugins/pull/6778) |
| The auto-compact window has a per-model settings surface that outranks the top-level key | 288-014, 288-066 | context-usage `reader-contract.md` | [#6777](https://github.com/melodic-software/claude-code-plugins/pull/6777) |
| Nested CLAUDE.md and path-scoped rules load on Read, Write, or Edit in scope | 288-061 | docs-hygiene `agent-doc-surfaces.md` | [#6770](https://github.com/melodic-software/claude-code-plugins/pull/6770) |
| Path-scoped rules load on Read, Write, or Edit of a matching file | 288-061 | harness-memory audit `official-guidance.md` | [#6754](https://github.com/melodic-software/claude-code-plugins/pull/6754) |
| The rendered instruction index says surfaces load on Read, Write, or Edit | 288-061 | instruction-placement `render-index.sh`; root `AGENTS.md` | [#6780](https://github.com/melodic-software/claude-code-plugins/pull/6780), tracked in [#6199](https://github.com/melodic-software/claude-code-plugins/issues/6199) |
| The standards contract says rules fire on a matching Read, Write, or Edit | 288-061 | `docs/contracts/standards/README.md` and its synced copies | [#6775](https://github.com/melodic-software/claude-code-plugins/pull/6775) |
| The per-project wipe is `claude purge`; the old name is the pre-2.1.288 form | 288-012 | harness-memory stateless; harness-ops install-state, performance, and skill-visibility audits | [#6754](https://github.com/melodic-software/claude-code-plugins/pull/6754), [#6762](https://github.com/melodic-software/claude-code-plugins/pull/6762) |
| The nested AGENTS.md check adds the @-mention trigger; the Bash-read case stays open | 290-132 | harness-memory `nested-agents-check.sh` | [#6754](https://github.com/melodic-software/claude-code-plugins/pull/6754) |
| The plugin-eval sandbox preflight exempts macOS `~/.docker/bin` links; the refusal text is a pointer record | 293-033 | evals plugin-eval | [#6765](https://github.com/melodic-software/claude-code-plugins/pull/6765) |
| The validator's no-grant tool list mirrors the plugin-evals page | 277-019 | evals validate `validate-cases.py` | [#6765](https://github.com/melodic-software/claude-code-plugins/pull/6765) |
| `claude logs` and `attach` take a session name; the id form stays as the fallback for older CLIs | 290-008 | fleet reach | [#6767](https://github.com/melodic-software/claude-code-plugins/pull/6767) |
| The automation-gaps boundary leaves hook enumeration to the native `/hooks` menu and points at the hooks docs for what it shows | 286-018 | harness-config audit-automation-gaps | [#6858](https://github.com/melodic-software/claude-code-plugins/pull/6858) |
| The C6-colonStar lint message says a mid-pattern `:*` matches with a literal colon, not nothing; a 2.1.296 probe confirmed the lint's premise, so it fires on the same rules | 282-036 | harness-config audit-permission-state | [#6858](https://github.com/melodic-software/claude-code-plugins/pull/6858) |
| The sandbox escape-surface table scopes `excludedCommands` and the ignored settings to repository project and local entries under an admin-required sandbox | 282-014 | harness-config `required-permissions.md` | [#6858](https://github.com/melodic-software/claude-code-plugins/pull/6858) |
| OTEL enable, exporter, endpoint, and content keys move to user settings or the shell; structure-only keys stay committed | 273-009, 282-003, 282-015 | harness-ops observability operator setup | [#6762](https://github.com/melodic-software/claude-code-plugins/pull/6762) |
| A per-call Agent `effort` reaches a named agent, as a per-call `model` already did | 292-003 | multi-agent route | [#6763](https://github.com/melodic-software/claude-code-plugins/pull/6763) |
| The Agent-tool fallback passes the verifier's effort | 292-003 | knowledge docpage-digest | [#6771](https://github.com/melodic-software/claude-code-plugins/pull/6771) |
| The plan-reviewer pin rationale no longer says the Agent tool lacks a per-call effort | 292-003 | planning `plan-reviewer.md` | [#6772](https://github.com/melodic-software/claude-code-plugins/pull/6772) |
| A bare agent fan-out can set effort per call; it no longer has to move to a workflow for that lever | 292-003 | songwriting object-writing | [#6773](https://github.com/melodic-software/claude-code-plugins/pull/6773) |
| Effort tiers: the Agent tool sets effort per call, and the `haiku` alias's effort support depends on the provider | 292-003, 293-002 | `docs/plugin-philosophy.md` | [#6775](https://github.com/melodic-software/claude-code-plugins/pull/6775) |
| The auto-mode start default is not described as plan-scoped; its exceptions point at permission-modes | 284-017, 285-019, 285-020 | `docs/contracts/permission-rule-hygiene/README.md` | [#6775](https://github.com/melodic-software/claude-code-plugins/pull/6775) |
| C4 warns past the skill's own length floor instead of failing, and a length record points at both sources; the README states no limit | 295-020, 296-013 | mcp-tools audit C4; README | [#6779](https://github.com/melodic-software/claude-code-plugins/pull/6779) |
| Injected precompute commands need a matching `allowed-tools` entry; a shell fallback cannot rescue a permission abort | 271-013 | playbooks skill-authoring `precompute-context.md` | [#6764](https://github.com/melodic-software/claude-code-plugins/pull/6764) |
| The `/code-review` boundary follows the code-review page's effort text | 290-030 | review quality-gate code mode | [#6766](https://github.com/melodic-software/claude-code-plugins/pull/6766) |
| The artifact script-host list follows the artifacts page; the inline-everything policy is unchanged | 281-025 | visualization `decision-matrix.md` | [#6769](https://github.com/melodic-software/claude-code-plugins/pull/6769) |
| Deferred until a fetched page states the price relation: the observer default's cheapest-tier wording | 293-002 | session-flow `observer_analysis_model` | [#6759](https://github.com/melodic-software/claude-code-plugins/issues/6759) |
| A self-paced `/loop` ends when a finished iteration made no reschedule, unless `CLAUDE_CODE_LOOP_KEEPALIVE=1`; a fixed-interval loop stops only when Claude cancels it | 319-115 | session-flow `reference/save-point.md` loop-aware re-arm | [#14040](https://github.com/melodic-software/claude-code-plugins/pull/14040) |
| With the Bash sandbox on, nested `.claude/skills` load only from the start folder or after `/cd`; they stay audited as live grants | 319-114 | harness-config audit-permission-grants `reference/criteria.md` | [#14040](https://github.com/melodic-software/claude-code-plugins/pull/14040) |
| The cloud-session note also points at `/permissions`, which now says where the session's rules live | 319-072 | harness-config audit-permission-state `scripts/permission-state.sh` | [#14040](https://github.com/melodic-software/claude-code-plugins/pull/14040) |
| Model ladder: `fable` resolves to Fable 5.2; gateway sessions still resolve to Fable 5. Supersedes the 257-001 row ([model-config, Model aliases](https://code.claude.com/docs/en/model-config#model-aliases), as of 2026-11-11) | 321-001, 321-096 | this file | this file |
| Nested `.claude/skills` folders inside `~/.claude/plugins` no longer load; the detector counts them as non-loadable | 321-098 | harness-config audit-permission-grants `scripts/permission-rule-check.sh`, `reference/criteria.md` | [#15413](https://github.com/melodic-software/claude-code-plugins/pull/15413) |
| Fast mode also covers Fable 5.2; the fast-tier note points at the fast mode page instead of naming Opus | 321-001, 322-001 | `docs/contracts/loop-lane/README.md` | [#15422](https://github.com/melodic-software/claude-code-plugins/pull/15422) |
| The Sonnet 5.5 chapter's fast mode pointer still holds after Fable 5.2 fast mode; only its as-of date moved | 321-001 | playbooks model-adaptation `sonnet-5-5.md` | [#15414](https://github.com/melodic-software/claude-code-plugins/pull/15414) |
| The Read-deny scope reads `cp` and `mv` coverage, and the sandbox's read-only command escape, from the 2.1.321 release by client version; a spelling or file the sources do not name is reported uncovered, and the file a `cp` or `mv` reads stays unverified. The mods item 321-094 in the same handoff is out of scope by the owner decision below | 321-004, 321-005, 321-006, 321-111 | harness-config `required-permissions.md` | [#17793](https://github.com/melodic-software/claude-code-plugins/pull/17793) |
| After removing its own worktree, the session runs later commands with `git -C` or an absolute path and re-issues a command that failed because its directory is gone | 325-010 | source-control worktree `context/cleanup.md` Step 4b | [#17591](https://github.com/melodic-software/claude-code-plugins/pull/17591) |
| The sandbox auto-allow remedy names `sandbox.autoAllowBashIfSandboxed: true`, in the highest-ranked managed source under managed settings, and stays flag-only. [settings-reference, `sandbox.autoAllowBashIfSandboxed`](https://code.claude.com/docs/en/settings-reference#sandbox-autoallowbashifsandboxed) states the new default, so the docs-lag pair for these items is settled | 325-096, 325-097 | performance go-faster `reference/catalog/harness.md` | [#17591](https://github.com/melodic-software/claude-code-plugins/pull/17591) |
| A remote-marketplace plugin counts as the organization's once managed settings enable it, declare its marketplace and list it in `prependPlugins` or `appendPlugins`. [mods admin, Install your organization's mods](https://code.claude.com/docs/en/plugins/mods/admin#install-your-organizations-mods) states it, so the docs-lag pair is settled | 325-104 | `docs/adr/0052-adopt-claude-code-mods.md` | [#17591](https://github.com/melodic-software/claude-code-plugins/pull/17591) |
| The `CLAUDE_CODE_MAX_CONTEXT_TOKENS` rule assumes a recognized model ID; a gateway alias is pinned with `--context-window`, and the window arithmetic is unchanged. [model-config, Which IDs `CLAUDE_CODE_MAX_CONTEXT_TOKENS` applies to](https://code.claude.com/docs/en/model-config#which-ids-claude_code_max_context_tokens-applies-to) states the `claude-` case, so the docs-lag pair is settled | 325-111 | harness-ops audit-skill-visibility `SKILL.md`, `scripts/audit_skill_visibility.py` | [#17591](https://github.com/melodic-software/claude-code-plugins/pull/17591) |
| The `sandbox.failIfUnavailable` startup exit holds for local sessions; Anthropic-hosted sessions start anyway | 325-117 | autonomy setup `context/windows-surfaces.md` | [#17591](https://github.com/melodic-software/claude-code-plugins/pull/17591) |
| Probe record 8 says sandboxed Bash follows the normal permission flow unless `sandbox.autoAllowBashIfSandboxed` is true; the two auto-mode sandbox cases set it, and a default-mode pair measures the default. A 2.1.329 live run passed all four | 325-096, 325-097 | harness-ops behavior-probes `records.md` record 8, `cases/sandbox/` | [#17615](https://github.com/melodic-software/claude-code-plugins/pull/17615) |
| The work-item rollup counts turns as `user_prompt` events less those marked `delivery.mode` `mid_turn`, which the live store showed reusing the running turn's `prompt.id` | 325-060 | harness-ops observability `otel/item-rollup.sql`, `scripts/item-rollup.sh`, `SKILL.md` | [#17615](https://github.com/melodic-software/claude-code-plugins/pull/17615) |
| The judge-calibration opus rater passes its allow rules as one `--allowedTools` value, each anchored with `//` so it matches the case repository; the single-slash rules anchored at the working directory and matched nothing | 333-175 | testing audit `evals/judge-calibration/raters.sh`, `metrics.test.sh` | [#20742](https://github.com/melodic-software/claude-code-plugins/pull/20742) |
| The eval harness passes its tool list to `--allowedTools` as one comma-separated value | 333-175 | developer-experience `evals/sources/harness/run-cell.sh` | [#20751](https://github.com/melodic-software/claude-code-plugins/pull/20751) |
| Experiment E2's two arms pass `--allowedTools` as one value; the same tools are granted, so the recorded 2.1.278 baselines stay comparable | 333-175 | `docs/upstream/claude-code-mods/experiments.md` | [#20753](https://github.com/melodic-software/claude-code-plugins/pull/20753) |
| Test D's result that a manifest `default` is not delivered through substitution is scoped to the 2.1.212 build it measured; how an unset key with no `default` renders on 2.1.334 is not re-measured, so skill prose keeps its absent-behavior fallback | 334-104 | `docs/extensibility-contract-smoke-tests.md` | [#20753](https://github.com/melodic-software/claude-code-plugins/pull/20753) |
| A 400000-token window on a 1M-class model caps the window at 40% of the full window and compaction runs a little before that cap; the contract points at the default thresholds, since that window is the `auto` default on many current 1M models. The recheck of the dated `/autocompact` observation that 334-003 fired stays open in [#20410](https://github.com/melodic-software/claude-code-plugins/issues/20410) | 334-130 | context-usage `reference/reader-contract.md` | [#20747](https://github.com/melodic-software/claude-code-plugins/pull/20747) |
| Boris tip 64 and its Quick Reference row point at the default auto-compact thresholds before suggesting `CLAUDE_CODE_AUTO_COMPACT_WINDOW` | 334-130 | playbooks boris `reference/autonomy.md`, `SKILL.md` | [#20745](https://github.com/melodic-software/claude-code-plugins/pull/20745) |
| The headless stay-attached source row is re-verified on 2026-12-02: 333-174 fired its trigger, and [headless, Background tasks at exit](https://code.claude.com/docs/en/headless#background-tasks-at-exit) still describes the same `-p` wait | 333-174 | evals plugin-eval `SKILL.md` Sources | [#20756](https://github.com/melodic-software/claude-code-plugins/pull/20756) |
| The suspect-2 table gains a 2.1.333 row for idle CPU, memory growth, freezes and input lag fixed in that release; below 2.1.333, the orphan and Windows sections count leftover shells, background sessions and hook spawn cost as a version suspect, each pointing at the release entry | 333-052, 333-072, 333-075, 333-081, 333-082, 333-084, 333-085, 333-088, 333-089, 333-090, 333-091, 333-142, 333-143, 333-144, 333-155, 333-156, 333-159, 333-167, 333-168 | harness-ops audit-performance `reference/known-performance-issues.md` | [#20754](https://github.com/melodic-software/claude-code-plugins/pull/20754) |

## Nominated

The store verdict is human-written. No row was written to `docs/native-surfaces/records.json`,
except the 333-001 re-verification below, which rewrites an existing row.

| Candidate | Items | Component | Record |
|---|---|---|---|
| Stale sandbox mask files: `/doctor` warns about the 0-byte placeholders a killed session leaves on Linux and WSL2; the mask path is undocumented, so `audit-install-state` grows no pattern for it and the store verdict decides whether the audit routes that check to doctor ([sandboxing, Troubleshooting](https://code.claude.com/docs/en/sandboxing)) | 257-006 | `audit-install-state`, routed through `audit-native-overlap` | nominated, pending human verdict, [#5156](https://github.com/melodic-software/claude-code-plugins/pull/5156) |
| Native critical-path detection for recursive deletes: the guard is proposed to keep, re-rationalized as a hard deny in every permission mode, the outside-allowed-roots class, and CLIs older than 2.1.292 ([permission-modes](https://code.claude.com/docs/en/permission-modes)) | 283-065, 292-023 | guardrails `block-root-delete-target.sh` | nominated, pending human verdict, this file |
| Native `onFailure` blocking: the hook-failure audit is proposed to keep, its purpose scoped to rows without `"block"` and to the events the field does not affect ([hooks, Block the action when a hook fails](https://code.claude.com/docs/en/hooks#block-the-action-when-a-hook-fails)) | 295-002 | harness-ops `hook-failure-audit.sh` | nominated, pending human verdict, this file |
| Agent-view supervisor restarts: the OS-owned lane schedule is proposed to keep, with the "Lane crash" cell re-rationalized for background sessions ([agent-view, The supervisor process](https://code.claude.com/docs/en/agent-view#the-supervisor-process)) | 290-032, 290-050, 290-051, 292-031, 292-032 | harness-ops lanes `restart-consumer.md` | nominated, pending human verdict, this file |
| Bundled `/code-review` following a REVIEW.md committed in the reviewed repository, at the root and in folders above a change: quality-gate `code` mode is kept (complementary, wrap). It is re-rationalized on what native lacks: the organization's REVIEW.md and subscribed standards layers, the loosened-check criterion, and report-only verification of every finding. The owner's ruling (Q11/H1, 2026-11-30) that the native pass runs first stands; the store row's evidence and recheck trigger are rewritten ([code-review-local, What the review reads and edits](https://code.claude.com/docs/en/code-review-local#what-the-review-reads-and-edits)) | 333-001, 334-007 | review quality-gate `context/code.md`, `SKILL.md`; `docs/native-surfaces/records.json` | verdict keep, re-confirmed in the store 2026-12-02, [#20762](https://github.com/melodic-software/claude-code-plugins/pull/20762) |

## Adopted

| Decision | Items | Component | Record |
|---|---|---|---|
| `--permission-prompts none` on lane launch, babysit, and autonomy dispatch; documented for print mode and unattended runs; a 2026-10-28 host run on 2.1.312 without the flag saw a `--bg --permission-mode auto` session take one classifier denial as a tool error and continue ([#8444](https://github.com/melodic-software/claude-code-plugins/issues/8444)); denial with the flag under `--bg` is still unverified | 259-002 | harness-ops lanes; source-control babysit; autonomy | [#5156](https://github.com/melodic-software/claude-code-plugins/pull/5156) |
| The same flag on the running-retro observer, keeping `dontAsk` | 259-002 | session-flow observer | [#5161](https://github.com/melodic-software/claude-code-plugins/pull/5161) |
| The same flag on `hop_chain.py`, keeping `bypassPermissions` | 259-002 | session-flow harness | [#5239](https://github.com/melodic-software/claude-code-plugins/pull/5239) |
| `claude plugin validate --json` for per-file errors and warnings, gated on >= 2.1.259 | 259-004 | `scripts/validate-plugins.sh`; plugin-quality auditor | [#5161](https://github.com/melodic-software/claude-code-plugins/pull/5161) |
| Skill frontmatter `model:` is turn-scoped and safe under auto mode | 259-015, 259-010 | skill-quality; skill-authoring; `docs/plugin-philosophy.md` | [#5161](https://github.com/melodic-software/claude-code-plugins/pull/5161) |
| `/status` and `claude doctor` carry policy load, helper refresh, and which credential is in use | 257-074, 260-013, 260-012, 261-001 | audit-permission-state completeness note; audit-pass doctor handoff | this file |
| `managedMcpServers` is attributed when present; no `claude mcp list` label is invented | 259-001 | mcp-tools audit-posture | [#5161](https://github.com/melodic-software/claude-code-plugins/pull/5161) |
| `bashOutputMaxChars` is a documented lever and is not raised by default. `taskOutputMaxChars` was recorded removed in 2.1.277 | 261-002, 257-002 | harness-config audit checklist | [#5156](https://github.com/melodic-software/claude-code-plugins/pull/5156) |
| Prompt-cache miss cause routes to `/usage` and `prompt_cache.last_miss_cause` | 260-002 | observability read-routing; context-usage reader | [#5156](https://github.com/melodic-software/claude-code-plugins/pull/5156) |
| A `disable-web-fetch` lever; a 2.1.296 probe showed the variable removes WebFetch from the tool list, and its size depends on whether WebFetch is deferred | 285-002 | context-budget `levers.json` | [#6778](https://github.com/melodic-software/claude-code-plugins/pull/6778) |
| The WebFetch truncation hook matches the read-on note (captured by a 2.1.296 probe) and points at the note's offset, with `/discovery:read-docs` as the other route | 290-047 | discovery `webfetch-truncation.mjs` | [#6776](https://github.com/melodic-software/claude-code-plugins/pull/6776) |
| `omitClaudeMd: true` on the gated fetch and web-only stage agents | 271-006 | discovery docs-fetcher, sweep-worker; multi-agent docs-fetcher, drift-checker | [#6776](https://github.com/melodic-software/claude-code-plugins/pull/6776), [#6763](https://github.com/melodic-software/claude-code-plugins/pull/6763) |
| The role map's resolved effort applies to bare Agent dispatches | 292-003 | multi-agent route | [#6763](https://github.com/melodic-software/claude-code-plugins/pull/6763) |
| The scripted install uses `plugin install --marketplace`, keeping the two-step form for older CLIs | 292-002, 275-006 | dometrain setup | [#6768](https://github.com/melodic-software/claude-code-plugins/pull/6768) |
| The plugin-eval preflight reads `git --version` | 283-022 | evals plugin-eval | [#6765](https://github.com/melodic-software/claude-code-plugins/pull/6765) |
| Category H reads `deniedModels` and `availableModelsMatch` and warns when either sits outside managed settings | 283-003, 283-004 | harness-config audit | [#6858](https://github.com/melodic-software/claude-code-plugins/pull/6858) |
| The permission merge reports a `!` carve-out as its own record scoped to its settings file; a bare `!` is a known gap | 269-030 | harness-config audit-permission-state `permission-merge.sh` | [#6858](https://github.com/melodic-software/claude-code-plugins/pull/6858) |
| The observability setup sets `OTEL_METRICS_INCLUDE_REPOSITORY` so the repository columns fill | 269-005 | harness-ops observability | [#6762](https://github.com/melodic-software/claude-code-plugins/pull/6762) |
| A `run_in_background` wait passes an explicit `timeout` and re-arms on the stop notice | 285-014, 288-010 | implementation `implementer.md`; source-control pull-request `monitor.md` | [#6774](https://github.com/melodic-software/claude-code-plugins/pull/6774), [#6753](https://github.com/melodic-software/claude-code-plugins/pull/6753) |
| C19 recognizes a per-tool `anthropic/alwaysLoad: false`, and the audit grades against MCP specification 2026-07-28 | 285-013, 292-011 | mcp-tools audit | [#6779](https://github.com/melodic-software/claude-code-plugins/pull/6779) |
| The posture inventory marks `"type": "sdk"` entries as skipped by the client | 274-018 | mcp-tools audit-posture `inventory.sh` | [#6779](https://github.com/melodic-software/claude-code-plugins/pull/6779) |
| The validate report surfaces `gatingHooks` entries without a `.catch` | 290-006 | `scripts/validate-plugins.sh`; `scripts/plugin-validate-report.mjs` | [#6775](https://github.com/melodic-software/claude-code-plugins/pull/6775) |
| The local development loop loads a folder of plugins with one `--plugin-dir` | 265-003 | `docs/migration-playbook.md` | [#6775](https://github.com/melodic-software/claude-code-plugins/pull/6775) |
| Deferred, too large for one session: a Haiku 5.5 model-adaptation chapter | 293-002 | playbooks fable-5 | [#4348](https://github.com/melodic-software/claude-code-plugins/issues/4348) |
| The named security guard rows set `onFailure: "block"`, and the hook-budget contract names every other row and why it does not | 295-002 | `docs/contracts/hook-budget/README.md`; discovery, disk-hygiene, guardrails, and multi-agent blocking hooks | [#9982](https://github.com/melodic-software/claude-code-plugins/issues/9982), [#6755](https://github.com/melodic-software/claude-code-plugins/issues/6755) |
| Deferred until a docs page or a probe says whether workflow subagents honor it: treating the overloaded-retry delay ceiling as a 529 mitigation. The advisory already names it and links [errors, Tune retry behavior](https://code.claude.com/docs/en/errors#tune-retry-behavior); as of 2026-10-25 neither that section, [env-vars](https://code.claude.com/docs/en/env-vars) nor [sub-agents, API errors in subagents](https://code.claude.com/docs/en/sub-agents#api-errors-in-subagents) says; recheck when one does or #6756 records a probe | 296-005 | guardrails `workflow-resilience-check.sh` | [#6756](https://github.com/melodic-software/claude-code-plugins/issues/6756) |
| Deferred pending a capture of real `--json` results: replacing sync-run's text scraping | 268-007 | harness-ops plugins `sync-run.sh` | [#6757](https://github.com/melodic-software/claude-code-plugins/issues/6757) |
| Deferred pending probe: attributing subagent Write and Edit rule loads through InstructionsLoaded | 288-069 | instruction-placement `verified-mechanics.md` | [#6758](https://github.com/melodic-software/claude-code-plugins/issues/6758) |
| Deferred until the snapshot survey re-runs: closing the plugin `bin/` PATH gap on Windows | 284-040 | `docs/contracts/permission-rule-hygiene/README.md` | [#6760](https://github.com/melodic-software/claude-code-plugins/issues/6760) |
| Deferred until the settings file written and sensitive-option handling are confirmed: `claude plugin configure` as the headless reconfiguration route | 285-004 | `docs/contracts/plugin-reconfiguration/README.md` | [#6761](https://github.com/melodic-software/claude-code-plugins/issues/6761) |
| Deferred until [monitoring-usage, Events](https://code.claude.com/docs/en/monitoring-usage#events) documents `plugin_event`: naming the mod route to the collector in the contract's opening paragraph. The sink stays the one producer route, since the shell-hook producers cannot use the mod route | 333-009 | `docs/contracts/hook-telemetry/README.md` | [#20282](https://github.com/melodic-software/claude-code-plugins/issues/20282) |
| Deferred pending probes P1 and P2: reading whose turn it is from `isByPerson`, with the hand-kept `PERSON_ORIGINS` list as the fallback for older clients; session-flow's copy of the list takes the same change. P1: load a mod with `--plugin-dir` in an interactive 2.1.334 session and read the per-build declarations it writes (`claude-code/index.d.ts`) for the field's place. P2: in a 2.1.334 Desktop session with the mod loaded, press a notice's Handoff button and log the origin at `prompt.submit` | 333-011 | context-usage and rate-limits `hooks/register.tsx` | [#20283](https://github.com/melodic-software/claude-code-plugins/issues/20283), [#20284](https://github.com/melodic-software/claude-code-plugins/issues/20284) |
| Deferred pending probe P1: replacing the hand-rolled compare-and-set in `appendTo`'s fallback with `ifVersion`. The P1 declarations settle where the option goes, its value for a missing file, and whether a mismatch rejects | 333-030 | session-flow `hooks/register.tsx` | [#20285](https://github.com/melodic-software/claude-code-plugins/issues/20285) |
| Deferred pending probes P1 and P3: awaiting the picker through `wait` on `$.ui.open` in place of button callbacks. P3: whether a `command.run` hook that awaits a waited pane runs into a hook time limit, and what Escape resolves to | 333-044 | plugin-profiles `hooks/register.tsx` | [#20286](https://github.com/melodic-software/claude-code-plugins/issues/20286) |
| Deferred pending probe P4: masking the new text-bearing render sites (rows a mod names, components drawn through `$.ui.render`, the `Ask` site). P4: read the P1 declarations for each site's name and props, then add each text key to the mask list with a test that renders a seeded secret through that site | 333-016, 333-018, 333-024 | display-redaction `hooks/register.tsx` | [#20287](https://github.com/melodic-software/claude-code-plugins/issues/20287) |
| Deferred pending probe P5: 334-046 fired the recheck trigger of the serial plugin-sweep gotcha, whose decision stands either way because a machine can run an older CLI. P5: re-run the lost-registry-write probe on 2.1.334 (scratch `CLAUDE_CONFIG_DIR`, 12-plugin local marketplace), including `uninstall -s project` at N=8, and record the result in the gotcha | 334-046 | harness-ops plugins `context/gotchas.md` | [#20409](https://github.com/melodic-software/claude-code-plugins/issues/20409) |

## Declined

| Capability | Items | Reason | Record |
|---|---|---|---|
| `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` in lanes | 257-004 | Lanes keep every agent definition's own `model:` pin. The reopen condition was met on 2026-09-29, when the env-vars and sub-agents pages began documenting FORCE and its `inherit` interaction. The owner kept it declined on 2026-10-01 ([opus-5-5-task-cost.md](opus-5-5-task-cost.md)). When checking what FORCE overrides and what the single-model variable leaves alone, fetch [sub-agents: Run every subagent on one model](https://code.claude.com/docs/en/sub-agents#run-every-subagent-on-one-model) live | [#5156](https://github.com/melodic-software/claude-code-plugins/pull/5156) |
| `/advisor` text form as a headless lane default | 260-004 | Declined while no doc page stated it. The reopen condition is met, and the owner has not re-decided. When checking whether the text form runs in `-p` mode, fetch [advisor: Use the `/advisor` command](https://code.claude.com/docs/en/advisor#use-the-/advisor-command) live | [#5156](https://github.com/melodic-software/claude-code-plugins/pull/5156) |
| `claude --resume <id> --bg` for `lanes restart` | 257-087 | Absent from cli-reference. Reopen when cli-reference documents it, or a probe settles prompt and name handling | [#5156](https://github.com/melodic-software/claude-code-plugins/pull/5156) |
| `omitClaudeMd` on testing `green-runner` | 271-006 | The agent holds an ungated Bash shell, and the field also drops the user CLAUDE.md where operators keep shell safety rules; the context saving does not outweigh that. Reopen if the workflow gates its Bash the way the docs-fetchers are gated | this file |
| OSC 7501 or `$.ui.notify` in place of desktop-notification | 295-003, 295-013 | Neither is a routable native replacement for a permission or idle alert today; the plugin stays. Reopen when the mods reference lists `$.ui.notify` or terminal-config names a Windows notification path | [#6228](https://github.com/melodic-software/claude-code-plugins/issues/6228) |
| `permissions.denyInsteadOfPrompting` in lanes | 319-005 | Lane sessions carry no hook `ask` or `permissions.ask` rule and run in auto or dontAsk mode, where a denied call already returns to the session as a tool error (`AGENTS.md`, "Unattended lanes", and the [loop-lane convention, "Permission modes"](../contracts/loop-lane/README.md#permission-modes)), so the setting adds no cover a lane lacks. Reopen when a lane shows a permission prompt waiting on no one | [#14033](https://github.com/melodic-software/claude-code-plugins/issues/14033) |
| `plugin_event` records from context-usage | 333-009 | Proposed, unverified: the mod already emits through the hook-telemetry sink. Reopen when a consumer reads mod records from OTel, such as an observability `plugin_event` view | [#20283](https://github.com/melodic-software/claude-code-plugins/issues/20283) |
| `consent` on `$.prompt.submit` | 333-011 | Proposed, unverified: neither context-usage nor rate-limits calls `$.prompt.submit`. Reopen if one starts submitting prompts | [#20283](https://github.com/melodic-software/claude-code-plugins/issues/20283), [#20284](https://github.com/melodic-software/claude-code-plugins/issues/20284) |
| `ifVersion` file writes in context-usage and rate-limits | 333-030 | Proposed, unverified: context-usage writes one snapshot file per session through a temp file and `rename`, so there is no race to close; rate-limits' shared file is written under an exclusive lock, which a compare-and-set write would duplicate. Reopen if a lost or torn snapshot or a lost `rate_limits` key is observed, or the lock is removed | [#20283](https://github.com/melodic-software/claude-code-plugins/issues/20283), [#20284](https://github.com/melodic-software/claude-code-plugins/issues/20284) |
| `$.fs.remove`, `rename` and `copy` in place of the node helpers | 333-031 | Proposed, unverified: node stays a prerequisite in context-usage, rate-limits and session-flow, so no dependency or process class goes away. Reopen if a plugin drops node | [#20283](https://github.com/melodic-software/claude-code-plugins/issues/20283), [#20284](https://github.com/melodic-software/claude-code-plugins/issues/20284), [#20285](https://github.com/melodic-software/claude-code-plugins/issues/20285) |
| `$.session.messages({ id })` for the session-flow observer | 333-023 | Proposed, unverified: the observer needs attachment and system rows from the whole transcript; the documented `messages()` shape leaves them out, and the item reads only since the last compaction. Reopen if `transcriptPath` stops being exposed, or the P1 declarations show `messages({ id })` returns those rows | [#20285](https://github.com/melodic-software/claude-code-plugins/issues/20285) |
| `$.store` compare-and-set in session-flow | 333-032 | Proposed, unverified: a lost update to the shared `seen` or `codified` list costs one repeated finding notice, and later turns dedupe it; peer records are one key per session. Reopen if a duplicate notice or a lost `paused` flag is traced to concurrent writes | [#20285](https://github.com/melodic-software/claude-code-plugins/issues/20285) |
| `promptCache` in context-usage | 333-036 | Proposed, unverified: nothing in the plugin reads cache state, and no zone, notice or `status` field would act on it. Reopen when someone asks for a cache-expiry cue | [#20283](https://github.com/melodic-software/claude-code-plugins/issues/20283) |
| The `engine` loaded-plugins `$.state` value in plugin-profiles | 333-042 | Proposed, unverified: only the "stays loaded" wording would use it, and that line already names the plugins from the CLI preview. Reopen if that line names a plugin that is not loaded, or misses one that is | [#20286](https://github.com/melodic-software/claude-code-plugins/issues/20286) |
| `tool_use_id` in the `AskUserQuestion` render props for display-redaction | 333-024 | Proposed, unverified: masking needs no id; no reopen condition | [#20287](https://github.com/melodic-software/claude-code-plugins/issues/20287) |
| Launch-folder keying of project and local installs after a shell `cd` | 334-046 | No gotcha depends on it: the CLI-from-shell keying and the session-start write path are separate paths the item does not name (unverified). Reopen if `fleet-state.sh` shows an unexplained `projectPath` naming a `cd` target | [#20409](https://github.com/melodic-software/claude-code-plugins/issues/20409) |

Not in scope for the `2.1.321` through `2.1.322` read, by owner decision on 2026-11-11: the mods items
321-094, 321-095 and 321-108. No change to `audit-mod-posture`, the lanes or ADR 0052. Reopen when
the owner scopes a mods-posture review.

Not in scope for the `2.1.333` through `2.1.334` read, applying that 2026-11-11 owner decision to
the same kind of item: the `claude plugin validate` mods-posture items 333-007, 333-010, 333-165 and
333-171. No change to `audit-mod-posture`; the same reopen condition holds
([#20288](https://github.com/melodic-software/claude-code-plugins/issues/20288)).

No change for 280-030: a 2.1.296 probe showed PreToolUse and PostToolUse hooks receive a Write sent with alias keys as the normalized `file_path` and `content`, so guards keyed on `.tool_input.file_path` see those writes.

Gotcha, fixed upstream in 2.1.334 (334-104, [#20408](https://github.com/melodic-software/claude-code-plugins/issues/20408)): a 2.1.312 probe ([#9886](https://github.com/melodic-software/claude-code-plugins/issues/9886), 2026-10-28) showed that an unset `userConfig` key with a manifest `default` reached skill content as its literal `${user_config.KEY}` token, while a saved boolean `true` substituted as `true`; 334-104 makes skills and agents use the option's declared default. How an unset key with no `default` renders on 2.1.334 is not re-measured. [plugins manifest reference, Reference a saved value](https://code.claude.com/docs/en/plugins/manifest-reference#reference-a-saved-value) still says nothing about unset keys, as of 2026-12-02; recheck when it does. A skill that reads a `${user_config.KEY}` token keeps applying the key's own default when the token arrives unexpanded, as the planning interview does for its default-`true` `shared_session_open_browser`: that covers Claude Code before 2.1.334.

## Probes

| Question | Result | Claude Code | Owner surface | Record |
|---|---|---|---|---|
| Does a single-prompt `-p` run clamp or reject a Monitor `timeout_ms` above its cap? | Clamped to the run's cap, not rejected; the run stays up to deliver the deadline notice. No guidance change: the same arming call and re-arm rule hold in `-p` | 2.1.312 | source-control pull-request `monitor.md` §3.0.1 | [#6877](https://github.com/melodic-software/claude-code-plugins/issues/6877) |
| Does headless `claude -p "/context"` keep only each list's 10 largest rows (319-104)? | No: a run listed 43 custom-agent rows; the release scopes the cap to the terminal. No change to context-budget `reference/engine.md`. The Skills table was not printed in that run, so its row count is unverified | 2.1.319 | context-budget audit `reference/engine.md` | [#14033](https://github.com/melodic-software/claude-code-plugins/issues/14033) |
| Is the inventory extraction broken, as the 2.1.325 release lane's native-drift note said? | Not settled. Not on a host: `inventory.py --self-check` reports `degraded`, not `broken` (the build differs from the last validated one; the bundled-skills and built-in-plugins lanes are floors). The lane's note carried no CLI version and no advisory, so its own extraction read nothing; that cause is open, and the same drift key recurs on 2.1.329, where a host run also finds the built-in tools lane `broken` (a canary tool absent). Both go with [#17555](https://github.com/melodic-software/claude-code-plugins/issues/17555) | 2.1.328, 2.1.329 | harness-ops inventory `scripts/inventory.py`; changelog `scripts/native_drift.py` | [#17615](https://github.com/melodic-software/claude-code-plugins/pull/17615) |

## Docs lag

The read also found upstream pages whose text contradicted the changelog. Those pages are not
component work. They stay input to `/harness-ops:known-issues`, and any correction above that cites
one of them cites the changelog as the newer statement.

The `2.1.265` through `2.1.296` read recorded the topics below. Each row names only the topic, the
release, and the page; the release notes and the page hold their own text. The last two rows are
not changelog-versus-page pairs: a disagreement between two docs pages, and a page missing from the
docs index.

| Topic | Items | Release | Page |
|---|---|---|---|
| Default length kept for MCP tool descriptions and server instructions | 296-013 | [2.1.296](https://code.claude.com/docs/en/changelog#2-1-296) | [mcp, Tool search for MCP server authors](https://code.claude.com/docs/en/mcp#tool-search-for-mcp-server-authors); [env-vars](https://code.claude.com/docs/en/env-vars) |
| Length kept for descriptions loaded through tool search | 295-020 | [2.1.295](https://code.claude.com/docs/en/changelog#2-1-295) | [mcp](https://code.claude.com/docs/en/mcp) |
| `onFailure` on plugin `hooks.json` rows and on older clients | 295-002 | [2.1.295](https://code.claude.com/docs/en/changelog#2-1-295) | [hooks, Block the action when a hook fails](https://code.claude.com/docs/en/hooks#block-the-action-when-a-hook-fails) |
| `$.ui.notify` in the mods API | 295-013 | [2.1.295](https://code.claude.com/docs/en/changelog#2-1-295) | [mods reference, API methods](https://code.claude.com/docs/en/plugins/mods/reference#mods-api-methods) |
| Terminals that implement OSC 7501 | 295-003 | [2.1.295](https://code.claude.com/docs/en/changelog#2-1-295) | [terminal-config, See session status in your terminal](https://code.claude.com/docs/en/terminal-config#see-session-status-in-your-terminal) |
| `CLAUDE_CODE_WORKFLOW_SUBAGENT_MODEL` | 296-004 | [2.1.296](https://code.claude.com/docs/en/changelog#2-1-296) | [env-vars](https://code.claude.com/docs/en/env-vars); [workflows](https://code.claude.com/docs/en/workflows) |
| `autoCompactWindow` in subagent frontmatter and `--agents` | 296-003 | [2.1.296](https://code.claude.com/docs/en/changelog#2-1-296) | [sub-agents, Supported frontmatter fields](https://code.claude.com/docs/en/sub-agents#supported-frontmatter-fields); as of 2026-11-18 its frontmatter table lists `autoCompactWindow`, and the page names it for no `--agents` JSON; recheck when it names it there or the anchor stops resolving |
| WebFetch read-on notice and `offset` input | 290-047 | [2.1.290](https://code.claude.com/docs/en/changelog#2-1-290) | [tools-reference, WebFetch tool behavior](https://code.claude.com/docs/en/tools-reference#webfetch-tool-behavior) |
| What attaches a subdirectory AGENTS.md | 290-132 | [2.1.290](https://code.claude.com/docs/en/changelog#2-1-290) | [memory, AGENTS.md](https://code.claude.com/docs/en/memory#agents-md) |
| `/code-review` effort coverage per model | 290-030 | [2.1.290](https://code.claude.com/docs/en/changelog#2-1-290) | [code-review](https://code.claude.com/docs/en/code-review) |
| A pending `/loop` wakeup across a supervisor restart | 292-032 | [2.1.292](https://code.claude.com/docs/en/changelog#2-1-292) | [agent-view, The supervisor process](https://code.claude.com/docs/en/agent-view#the-supervisor-process) |
| Monitor `persistent` and `timeout_ms` | 271-015 | [2.1.271](https://code.claude.com/docs/en/changelog#2-1-271) | [tools-reference, Monitor tool](https://code.claude.com/docs/en/tools-reference#monitor-tool) |
| TaskOutput tool status | 277-019 | [2.1.277](https://code.claude.com/docs/en/changelog#2-1-277) | [tools-reference](https://code.claude.com/docs/en/tools-reference) |
| Mid-pattern `:*` Bash rules loaded from settings files | 282-036 | [2.1.282](https://code.claude.com/docs/en/changelog#2-1-282) | [permissions, Wildcard patterns](https://code.claude.com/docs/en/permissions#wildcard-patterns) |
| What `--bare` and `CLAUDE_CODE_SIMPLE` skip | 286-012 | [2.1.286](https://code.claude.com/docs/en/changelog#2-1-286) | [cli-reference](https://code.claude.com/docs/en/cli-reference); [env-vars](https://code.claude.com/docs/en/env-vars) |
| Release that made auto the start default | 284-017 | [2.1.284](https://code.claude.com/docs/en/changelog#2-1-284) | [permission-modes, Which mode a session starts in](https://code.claude.com/docs/en/permission-modes#which-mode-a-session-starts-in) |
| Repository settings ignored under an admin-required sandbox | 282-014 | [2.1.282](https://code.claude.com/docs/en/changelog#2-1-282) | [sandboxing, Repository settings under an admin-required sandbox](https://code.claude.com/docs/en/sandboxing#repository-settings-under-an-admin-required-sandbox) |
| A bare `!` permission rule | 269-030 | [2.1.269](https://code.claude.com/docs/en/changelog#2-1-269) | [permissions, Read and Edit](https://code.claude.com/docs/en/permissions#read-and-edit) |
| What `CLAUDE_CODE_DISABLE_WEB_FETCH` does to the tool definition | 285-002 | [2.1.285](https://code.claude.com/docs/en/changelog#2-1-285) | [env-vars](https://code.claude.com/docs/en/env-vars) |
| The file `claude plugin configure` writes and its sensitive-option handling | 285-004 | [2.1.285](https://code.claude.com/docs/en/changelog#2-1-285) | [plugins CLI reference, plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure) |
| `--json` result fields for plugin install and update | 268-007 | [2.1.268](https://code.claude.com/docs/en/changelog#2-1-268) | [plugins CLI reference, plugin JSON result](https://code.claude.com/docs/en/plugins/cli-reference#plugin-json-result) |
| Plugins added or removed under a `--plugin-dir` folder while running | 265-003 | [2.1.265](https://code.claude.com/docs/en/changelog#2-1-265) | [plugins CLI reference, Flags that load a plugin for one session](https://code.claude.com/docs/en/plugins/cli-reference#flags-that-load-a-plugin-for-one-session) |
| The old `claude project purge` name | 288-012 | [2.1.288](https://code.claude.com/docs/en/changelog#2-1-288) | [claude-directory, Clear local data](https://code.claude.com/docs/en/claude-directory#clear-local-data) |
| `tool_decision` for unanswered asks, and `blocked_on_user` | 288-039, 288-040 | [2.1.288](https://code.claude.com/docs/en/changelog#2-1-288) | [monitoring-usage, Tool decision event](https://code.claude.com/docs/en/monitoring-usage#tool-decision-event) |
| InstructionsLoaded input fields for subagent-triggered loads | 288-069 | [2.1.288](https://code.claude.com/docs/en/changelog#2-1-288) | [hooks, InstructionsLoaded input](https://code.claude.com/docs/en/hooks#instructionsloaded-input) |
| One agent id across plugin hook events | 289-002 | [2.1.289](https://code.claude.com/docs/en/changelog#2-1-289) | [mods reference](https://code.claude.com/docs/en/plugins/mods/reference) |
| The plugin-eval credential-store refusal | 293-033 | [2.1.293](https://code.claude.com/docs/en/changelog#2-1-293) | [plugin-evals](https://code.claude.com/docs/en/plugin-evals) |
| Agent hooks on PermissionRequest | 280-023 | [2.1.280](https://code.claude.com/docs/en/changelog#2-1-280) | [hooks, Prompt-based hooks](https://code.claude.com/docs/en/hooks#prompt-based-hooks) |
| Write tool alias input keys | 280-030 | [2.1.280](https://code.claude.com/docs/en/changelog#2-1-280) | [hooks, PreToolUse input](https://code.claude.com/docs/en/hooks#pretooluse-input) |
| Sources whose `type: "sdk"` MCP entries are skipped | 274-018 | [2.1.274](https://code.claude.com/docs/en/changelog#2-1-274) | [mcp](https://code.claude.com/docs/en/mcp) |
| MCP server instructions in `/context` | 283-048 | [2.1.283](https://code.claude.com/docs/en/changelog#2-1-283) | [costs](https://code.claude.com/docs/en/costs) |
| The pinned-effort exception | 267-020 | [2.1.267](https://code.claude.com/docs/en/changelog#2-1-267) | [model-config, Set the effort level](https://code.claude.com/docs/en/model-config#set-the-effort-level) |
| Version floor of the task-tool default set and `CLAUDE_CODE_ENABLE_TODO_TOOLS` | 268-016 | [2.1.268](https://code.claude.com/docs/en/changelog#2-1-268) | [env-vars](https://code.claude.com/docs/en/env-vars); [tools-reference, Task tool availability](https://code.claude.com/docs/en/tools-reference#task-tool-availability) |
| The auto-mode classifier billing page in the docs index | 278-001 | [2.1.278](https://code.claude.com/docs/en/changelog#2-1-278) | [auto-mode-classifier-billing](https://code.claude.com/docs/en/auto-mode-classifier-billing) |

The `2.1.319` read, on 2026-11-07, recorded the topics below. Each page was fetched that day and did
not yet state the release's behavior; recheck a row when its page does.

| Topic | Items | Release | Page |
|---|---|---|---|
| `/permissions` in cloud sessions | 319-072 | [2.1.319](https://code.claude.com/docs/en/changelog#2-1-319) | [claude-code-on-the-web, Manage context](https://code.claude.com/docs/en/claude-code-on-the-web#manage-context); recheck when it names `/permissions` |
| Nested skill loading under the Bash sandbox | 319-114 | [2.1.319](https://code.claude.com/docs/en/changelog#2-1-319) | [skills, Discovery from parent and nested directories](https://code.claude.com/docs/en/skills#discovery-from-parent-and-nested-directories); recheck when it states the sandbox condition |
| Self-paced `/loop` end and `CLAUDE_CODE_LOOP_KEEPALIVE` | 319-115 | [2.1.319](https://code.claude.com/docs/en/changelog#2-1-319) | [scheduled-tasks, Stop a loop](https://code.claude.com/docs/en/scheduled-tasks#stop-a-loop); [env-vars](https://code.claude.com/docs/en/env-vars); recheck when the section drops its fallback-wakeup sentence |
| `/context` row cap at the terminal | 319-104 | [2.1.319](https://code.claude.com/docs/en/changelog#2-1-319) | [commands, All commands](https://code.claude.com/docs/en/commands#all-commands); recheck when the `/context` row states the cap |

The `2.1.321` through `2.1.322` read, on 2026-11-11, recorded the topic below. The page was fetched that day
and did not yet state the release's behavior; recheck the row when it does.

| Topic | Items | Release | Page |
|---|---|---|---|
| Nested `.claude/skills` inside `~/.claude/plugins` | 321-098 | [2.1.321](https://code.claude.com/docs/en/changelog#2-1-321) | [skills, Discovery from parent and nested directories](https://code.claude.com/docs/en/skills#discovery-from-parent-and-nested-directories); recheck when it states the plugins-directory exception |

The rest of the `2.1.321` docs-lag handoffs in
[#14843](https://github.com/melodic-software/claude-code-plugins/issues/14843) were recorded on
2026-11-21. Each page was fetched that day and did not yet state the release's behavior; recheck a
row when its page does. The `best` row runs the other way: the page states the alias move and the
`2.1.321` changelog block does not. The mods admin handoff (321-095) is out of scope by the
2026-11-11 owner decision above.

| Topic | Items | Release | Page |
|---|---|---|---|
| Deny rules and protected-file prompts on the file a `cp` or `mv` into a directory writes, and on a `cp` or `mv` spelled by a path | 321-006, 321-111 | [2.1.321](https://code.claude.com/docs/en/changelog#2-1-321) | [permissions, Read and Edit](https://code.claude.com/docs/en/permissions#read-and-edit); recheck when its list of recognized file commands names `cp` or `mv` |
| Long background commands shortened in notifications and TaskStop results | 321-112 | [2.1.321](https://code.claude.com/docs/en/changelog#2-1-321) | [tools-reference, Background commands](https://code.claude.com/docs/en/tools-reference#background-commands); recheck when it states the shortening |
| Options and secrets kept from a managed `extraKnownMarketplaces` take-over until `claude plugin restore-set-aside` | 321-116 | [2.1.321](https://code.claude.com/docs/en/changelog#2-1-321) | [claude-directory, Cleaned up automatically](https://code.claude.com/docs/en/claude-directory#cleaned-up-automatically); it lists `plugins/data/.set-aside/` for the set-aside data, and names neither the kept options and secrets nor `claude plugin restore-set-aside`; recheck when it does |
| `best` resolving to the same model as `opus` | 321-001 | [2.1.321](https://code.claude.com/docs/en/changelog#2-1-321) | [model-config, Version history](https://code.claude.com/docs/en/model-config#version-history) states it; recheck when a changelog entry lists the alias move |

The `2.1.325` read, on 2026-11-20, recorded the topics below. Each page was fetched that day and did
not yet state the release's behavior; recheck a row when its page does. The `failIfUnavailable` row
is a disagreement between two docs pages: the settings reference already states the exception.

| Topic | Items | Release | Page |
|---|---|---|---|
| A shell command after its working directory was deleted | 325-010 | [2.1.325](https://code.claude.com/docs/en/changelog#2-1-325) | [tools-reference, Bash tool behavior](https://code.claude.com/docs/en/tools-reference#bash-tool-behavior); recheck when it states what a command does once its working directory is deleted |
| `user_prompt` events for messages sent mid-turn (`delivery.mode`) | 325-060 | [2.1.325](https://code.claude.com/docs/en/changelog#2-1-325) | [monitoring-usage, User prompt event](https://code.claude.com/docs/en/monitoring-usage#user-prompt-event); recheck when it names `delivery.mode` |
| Nested `.claude/skills` inside `--plugin-dir` plugins | 325-106 | [2.1.325](https://code.claude.com/docs/en/changelog#2-1-325) | [skills, Discovery from parent and nested directories](https://code.claude.com/docs/en/skills#discovery-from-parent-and-nested-directories); recheck when it states the `--plugin-dir` exception |
| Hosted sessions starting despite `sandbox.failIfUnavailable` | 325-117 | [2.1.325](https://code.claude.com/docs/en/changelog#2-1-325) | [sandboxing, Enforce sandboxing with managed settings](https://code.claude.com/docs/en/sandboxing#enforce-sandboxing-with-managed-settings); [settings-reference, `sandbox.failIfUnavailable`](https://code.claude.com/docs/en/settings-reference#sandbox-failifunavailable) states it; recheck when the sandboxing page names the hosted exception |

The `2.1.333` through `2.1.334` read, on 2026-12-02, recorded the topics below. Each page was
fetched that day and did not yet state the release's behavior; recheck a row when its page does.
The mods and monitoring-usage pages fetched that day name no release newer than `2.1.332`. The last
three rows are pages that still state the behavior the release changed.

| Topic | Items | Release | Page |
|---|---|---|---|
| `claude_code.plugin_event` records sent by a mod | 333-009 | [2.1.333](https://code.claude.com/docs/en/changelog#2-1-333) | [monitoring-usage, Events](https://code.claude.com/docs/en/monitoring-usage#events); recheck when it names `plugin_event` |
| Mods API additions: `consent` and `isByPerson`, `$.session.messages({ id })`, `ifVersion` on files and on `$.store`, `$.fs.remove`, `rename` and `copy`, `promptCache`, the `engine` `$.state` value, and `wait` on `$.ui.open` | 333-011, 333-023, 333-030, 333-031, 333-032, 333-036, 333-042, 333-044 | [2.1.333](https://code.claude.com/docs/en/changelog#2-1-333) | [mods reference, Mods API calls](https://code.claude.com/docs/en/plugins/mods/reference#mods-api-calls); [mods api, Reach files, processes, and the network](https://code.claude.com/docs/en/plugins/mods/api#reach-files-processes-and-the-network), whose `$.fs` list names only `read`, `write`, `exists`, `stat` and `list`; recheck when they name these |
| Render sites for rows a mod names, `$.ui.render` components, and the `Ask` site | 333-016, 333-018, 333-024 | [2.1.333](https://code.claude.com/docs/en/changelog#2-1-333) | [mods reference, Render sites](https://code.claude.com/docs/en/plugins/mods/reference#render-sites); recheck when its table lists them |
| Local `/code-review` following the repository's root and folder REVIEW.md | 333-001, 334-007 | [2.1.333](https://code.claude.com/docs/en/changelog#2-1-333); [2.1.334](https://code.claude.com/docs/en/changelog#2-1-334) | [code-review-local, What the review reads and edits](https://code.claude.com/docs/en/code-review-local#what-the-review-reads-and-edits) still says the review does not read REVIEW.md; recheck when it states the change |
| SDK sessions ending background commands, monitors and wakeups once the host is gone, and stream-json `keep_alive` lines | 333-174 | [2.1.333](https://code.claude.com/docs/en/changelog#2-1-333) | [headless, Background tasks at exit](https://code.claude.com/docs/en/headless#background-tasks-at-exit) still describes only the idle wait and its cap; recheck when it states the host-gone end |
| `--allowedTools` and `--tools` lists given as several values | 333-175 | [2.1.333](https://code.claude.com/docs/en/changelog#2-1-333) | [cli-reference, CLI flags](https://code.claude.com/docs/en/cli-reference#cli-flags) still shows the several-values form as the `--allowedTools` example; recheck when it shows one value |
