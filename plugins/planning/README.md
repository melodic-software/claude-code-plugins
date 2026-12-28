# planning

A Claude Code plugin for the **pre-implementation planning pipeline**, covering everything
between a rough idea and approved, executable work. Ten pipeline skills covering
charting a too-big, foggy effort as a map of decision items, divergence, product intent, the
engineering contract (including hand-off of a decision another person holds), contract
validation, goal authoring, design exploration, the design→plan gate, adversarial review,
and the implementation plan itself, plus a re-runnable `setup` action that settles
where the consuming repo's standards live and the repository layer of the plugin's settings.

| Skill | Stage | What it does |
|---|---|---|
| `/planning:wayfind` | Chart | Charts a too-big-AND-foggy effort as a shared map of decision items on the work-item tracker, then works its frontier one decision at a time, routing each to the right skill until the fog clears and the map closes to `/planning:prd`, `/work-items:decompose` or `/work-items:work`. An escalation from an interview that outgrew one session, never the first step. |
| `/planning:brainstorm` | Diverge | Turns a rough problem into codebase-grounded candidate approaches ordered cheapest→most ambitious; the user reacts, then work routes onward scoped. |
| `/planning:prd` | Product intent | Produces a Product Requirements Document (problem, users, success metrics) in three tiers (one-pager, consumer-feature, B2B-internal) with a synthesize path and a review mode. Acceptance-criteria capture asks once about missing unwanted-behavior and state-driven cases (skipped and reported unexamined on the `synthesize` path). |
| `/planning:interview` | Engineering Brief | Locks the task's Brief (goal, constraints, acceptance criteria, named assumptions) into PLAN.md, synthesizing when intent is clear, interviewing relentlessly in rounds of ready questions when it isn't. Acceptance-criteria capture asks once about missing unwanted-behavior and state-driven cases, and emits EARS-tagged criteria when the team's convention selects that format. The `surface` option can render rounds on a local page the session watches. The `document` surface turns a decision another person holds into a Markdown document they fill in async: it asks the user only about the send (recipient, what's needed back), writes the document to the topic's memory slice under each question's register id, and leaves delivery out-of-band. The `product` action interviews a product idea against product principles and ends in a verdict. |
| `/planning:audit-answers` | Contract validation | Independent adversarial validation of a completed `/planning:interview`'s answers, over any filled ledger, hand-answered or auto-accepted. Fresh-context validators re-examine each answer with its rationale withheld and return one verdict per answer: `confirmed`, `challenged`, or `reclassified`. Only the challenged and reclassified answers, plus every user-reserved decision, return as real human questions. Open branches are accept-filled first, holding the never-auto floor. |
| `/planning:draft-goal-condition` | Goal authoring | Crafts a paste-ready `/goal` completion condition from a stated intent. It reads the current official `/goal` docs live for the condition shape and character limit (nothing hardcoded), drafts a transcript-demonstrable condition, and proves it fits the limit with a deterministic character counter instead of model guesswork, with a branch that builds a checkable condition for goals no metric can measure; a lever-fit gate routes interval-shaped, cloud/sessionless, orchestration-only, and multi-window / multi-ticket work elsewhere. Standalone. |
| `/planning:design` | Design space | Explores types, contracts, module boundaries, and package topology through collaborative discussion rounds, producing capability-matrix / type-inventory / design-threads / topology artifacts; its `handoff` action delegates to `/planning:design-handoff`. Its `data`, `integration`, and `system` artifacts are typed: each carries a `scope` + `dialect` label and a fenced block in the dialect the `diagram_dialect` convention key resolves to (mermaid `erDiagram` or DBML for data; mermaid `sequenceDiagram` plus an OpenAPI 3.1 sketch for integration; a LikeC4 or C4-PlantUML container view for system, and no C4 view at all when that key is unset). `library` and `module` emit no typed artifact. |
| `/planning:design-handoff` | Design→plan gate | Gates a finished design for `/planning:plan`. The gate is a binary check that every `design-threads.md` thread is RESOLVED, directional, or TAGGED-DEFERRED. Then it packages the plan-ready summary and resume prompt, or FAILs and routes back to `/planning:design`. On PASS and FAIL alike it also emits an advisory six-dimension coverage table (what, how, where, who, when, why) that never contributes to the verdict; uncovered dimensions ride along in the handoff summary and the resume prompt. |
| `/planning:devils-advocate` | Adversarial review | Stress-tests plans via assumption extraction, evidence checks, failure scenarios, and operational-gotcha sweeps. Every finding evidence-backed, never generic warnings. An `incumbent` mode turns the same lens on the status quo: an Alternatives Sweep that stress-tests keeping an incumbent tool/approach against alternatives (native > official > vetted ladder, coupling priced, KEEP / MIGRATE / RESEARCH verdict), exploring the incumbent first-hand, in a fresh sub-agent when the session already formed a view of it. |
| `/planning:plan` | Implementation plan | Produces a structured plan (goal, approach, test strategy, blast radius, parallelism analysis, tagged unilateral decisions) with at most one review under `auto` at standard verification. `plan-reviewer` covers MEDIUM or triggered LOW plans unless `plan-panel` synthesized them. `/planning:devils-advocate` covers HIGH/CRITICAL plans or explicit stress-test requests. `strict` or `both` selects both reviews. The user approves the plan in PLAN.md. |
| `/planning:setup` | Configuration | `check` inspects the standards index and settings read-only; `apply` interviews the consumer, bootstraps the standards index and writes `docs/conventions/planning.yaml` (idempotent; re-run to reconfigure). |

The pipeline composes end-to-end. `wayfind` charts the undecided questions upstream when an effort
is too big to hold at once, then `brainstorm → interview → design →
design-handoff → plan`, the interview calling `prd` when product intent is unsettled, with `devils-advocate` attacking the plan before
approval, while `/domain-driven-design:ubiquitous-language curate` is invoked whenever
those workflows resolve vocabulary, when the `domain-driven-design` plugin is
enabled; without it, resolved terms are recorded in the design artifacts
themselves. Every skill also works standalone.

## Workflows

- **`/planning:plan-panel`** (`workflows/plan-panel.js`). A multi-angle plan
  panel that `/planning:plan` launches, opt-in, for a hard or wide plan:
  one planner per angle (MVP-first, risk-first, reuse-first and
  testability-first by default), independent judges that score every draft on
  goal fit, blast radius, test strategy and reversibility by default, and one synthesizer
  that builds the plan from the winner and grafts runner-up ideas. Its `args`
  carry `task` (required; without it the run dispatches nothing), `context`,
  `angles`, `rubric` (the `plan_panel_rubric` key), `judges` (default 3), `roles` and `maxConcurrent` (default 4).
  `roles` is the map `/multi-agent:route all` prints. Without it, built-in fallbacks run planners
  and judges on `opus` at `medium` effort, and the
  synthesizer inherits the session model at `medium`. It returns the plan, the
  scores, each judge's pick and whether they split, the grafted and left-behind ideas, the dissent and every draft; the synthesized plan goes
  through the skill's reviewer and approval gate. When the Workflow tool is
  absent, `/planning:plan` formulates the single plan as before.

## Agents

- **`planning:panel-worker`** (`agents/panel-worker.md`). Runs each plan-panel stage with
  Read, Grep and Glob only, on the model the workflow passes or the session's.
- **`planning:plan-reviewer`** (`agents/plan-reviewer.md`). Stress-tests a draft plan for
  `/planning:plan` Step 3 in a fresh context, with Read, Grep, Glob and Bash, and returns a
  findings table only.
- **`planning:upload-reader`** (`agents/upload-reader.md`). Reads one file a guest uploaded to a
  shared interview session, with Read only, and returns a short summary that lists any
  instruction inside the file as a finding.

## Hook

- **Own-folder gate** (`hooks/own-folder-gate.mjs`, `PreToolUse` on `Bash|Glob|Grep`). Denies a
  call aimed at this plugin's own folder (a path under it in a Bash command, or a Glob or Grep
  `path` or absolute pattern under it) and tells the agent to open the file the skill names with
  Read. A Bash call that runs one of the plugin's scripts through `bash`, `sh`, `node` or
  `python3`, or runs the script directly, still runs; one under `evals/` or `tests/` does not.
  Read, and every call outside the folder, pass. A session whose working directory contains the
  plugin's source, or sits inside it, passes too, unless the plugin is an installed copy under
  `plugins/cache`, so a session developing this plugin with `--plugin-dir` is not gated. The
  `own_folder_gate_enabled` option turns it off. It guards eval validity, not security: a path
  reached through a glob, a variable other than `CLAUDE_PLUGIN_ROOT` or `HOME`, or command
  substitution, or a command fed to an interpreter through a heredoc, is not matched. From a working directory inside the folder, only a `cd` or `pushd`
  out of it passes.
- **Pre-filter and cost.** The hook row is shell-form `bash`: before it starts `node`, a filter made
  only of shell builtins (no fork) reads the payload and exits when it names none of `planning`,
  `CLAUDE_PLUGIN_ROOT`, the plugin's root path, `.claude/plugins`, or a path through a `plugins/`
  folder. So an ordinary Bash, Glob or Grep call costs k = 1 process, that `bash`, measured 1 with
  strace on WSL2 Ubuntu (`.performance/ratchets.json`), and only a call the filter lets through also
  starts `node` on `own-folder-gate.mjs`, which decides. A wildcard that hides the `plugins` segment
  itself (`~/.claude/p*/...`) is missed by the filter, so that call is not denied. No wall-clock
  figure in S has been taken.
- **Tested in.** Unit and process tests on Linux; Windows path forms are tested through
  `path.win32`, and a live Windows session has not been verified.
- An installed mod can stop this hook from running, and can approve a call it blocked.
  - **Pointer**: when checking where settings hooks run relative to mods, or whether a mod can
    overrule a hook's verdict, fetch
    [Where settings hooks run in the order](https://code.claude.com/docs/en/plugins/mods/events#where-settings-hooks-run-in-the-order)
    and [Approve or refuse a tool call before the user is asked](https://code.claude.com/docs/en/plugins/mods/events#approve-or-refuse-a-tool-call-before-the-user-is-asked)
    live.

## Works in any repo

- **Reads your conventions, assumes none.** Project rules, naming conventions,
  review checklists, domain-vocabulary files, and commit policy come from your own
  project's `CLAUDE.md` and rules; where none exist, the skills apply standard
  engineering defaults.
- **Graceful degrade.** Adjacent capabilities are invoked when enabled:
  codebase exploration and external research (`discovery`), test-design guidance
  (`tdd`), prototyping (`prototype`), decision recording (`architecture`), and
  session handoff (`session-flow`).
  Missing plugins get inline guidance; no step blocks.
- **Self-contained assets.** Templates and reference files ship inside the plugin;
  planning artifacts never land in plugin-internal paths (see [Configuration](#configuration)).

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install planning@melodic-software
```

## Configuration

Where artifacts land is set by the plugin's lifecycle artifact protocol
(`reference/artifact-protocol.md`): every working artifact (`PRD.md`, `PLAN.md`,
`design/`, checklists, baselines, scratch) goes to the self-ignoring
`<memory_dir>/<topic-slug>/` (default `.work/`) and is never committed. Durable
content is published to the pull request body and the linked issue. Run
`/planning:setup check` to inspect the standards index read-only, or
`/planning:setup apply` to bootstrap it.

The **format acceptance criteria are written in** is a separate, optional team-shared
choice. `/planning:interview` and `/planning:prd` read
`acceptance_criteria_format` from `<home>/authoring-formats/README.md`, where
`<home>` is the convention home bound by the pointer line in your root instruction
file. `ears` tags every emitted criterion with one of five bracketed patterns
(`ubiquitous`, `event-driven`, `state-driven`, `unwanted-behavior`,
`optional-feature`); `free-text` is the default and emits prose criteria untagged,
exactly as before. Every failure to resolve degrades to `free-text` with the cause
named, whether that is no pointer line, no such document, no such key, or an
unrecognized value, so a repo that declares nothing sees no change in output.

### Option details

**`surface`.** A value other than `terminal` or `page` falls back to `terminal`.

**Live prototypes.** Shared interviews use a new Quick Tunnel for each approved prototype by
default. For a stable address or Server-Sent Events, [configure a dedicated sandbox](shared/live-transport.md#dedicated-sandbox)
on a separate site and named tunnel. One prototype can use that hostname at a time.

**`plan_store`.** A repository sets it for everyone with `plan_store: local` or `plan_store: tracker`
in `docs/conventions/planning.yaml` (schema: `schemas/planning.schema.json`), which wins over this
option. Any other value resolves `local`. `tracker` needs the work-items plugin and a claimed item.

**`plan_reader`.** How much of an approved plan reaches the work item and the pull request paste:
`step-by-step` (default) the whole plan, `standard` the design plus a phase outline, `guardrails`
the design alone, each reduced copy also keeping the Brief. A reduced depth publishes a derived file and
leaves PLAN.md whole. `--reader <depth>` on `/planning:plan` overrides it for one run, and the plan
records the depth it published at so a later close-out keeps it. A repository sets it for everyone
with the `plan_reader` key in `docs/conventions/planning.yaml`, which wins over this option. A value
outside the three, `--reader` included, is named and that layer is dropped: a valid higher layer
still wins, otherwise the plan publishes `step-by-step`, never a lower layer's value.
`/planning:setup apply plan_reader=<value>` writes the repository file.

**`phase_order`.** Decides the order of a plan's phases after the build technique is chosen.
`composed` removes dead code the change touches first (a bug fix skips this), then builds the
integration slice, then the riskiest remaining unknown, then scaffold, then the remaining features.
`subtraction-first` runs dead-code removal, then scaffold, then features. `riskiest-first` puts the
step whose failure would invalidate the most later work first. A repository sets it for everyone
with the `phase_order` key in `docs/conventions/planning.yaml`, which wins over this option. A value
outside the three is named and that layer is dropped; with no valid layer left the plan uses
`composed`. `/planning:setup apply phase_order=<value>` writes the repository file. All keys and
layers: [`reference/config.md`](reference/config.md).

**`scaffold_stubs`.** Off by default. When on, `/planning:design` lists each new file the design
needs with the signatures it will declare, and `/planning:plan` turns that list into one stub phase
right after the dead-code removal step (first when there is none). Stub bodies use the language's
ordinary not-implemented form, and a stub phase that leaves the build or tests red declares it with
a `**Planned breakage:**` line. A repository sets it for everyone with `scaffold_stubs: true` or
`scaffold_stubs: false` (bare booleans; a quoted `"true"` is invalid and that layer is dropped) in
`docs/conventions/planning.yaml`, which wins over this option.
`/planning:setup apply scaffold_stubs=true` writes it.

**`native_suggestions`.** `auto` (default), `on` or `off`: whether `/planning:draft-goal-condition`
and `/planning:plan` suggest `/goal` and `/plan`, Claude Code commands only you can run. `auto`
suggests `/goal`, the command the drafted condition is for, and not `/plan`. The `planning.yaml` key
takes `on` or `off`; leave it out for `auto`. A repository's
`native_suggestions` in `<home>/planning.yaml` beats this option; a personal
`<home>/planning.local.yaml` beats that ([`reference/config.md`](reference/config.md)
"Convention-home keys"). A run called with `--unattended` never suggests one and writes
`Withheld suggestion (unattended): /<name>` instead: `/planning:plan` at any value,
`/planning:draft-goal-condition` at any value but `off`. An invalid value is named and that layer
dropped: a valid higher layer still wins, otherwise `on`, never a lower layer's value.

**`use_emoji_question_markers`.** The anchors are on by default. On the page surface they sit on
the question title and the Recommendation heading; the terminal line they lead is
`My recommendation:`. `Q<N>` numbering stays the functional handle, and persisted artifacts (ledger,
register, Brief) never carry the emoji. A user instruction against emoji wins over this option, and
the page is then started with `--emoji-markers false` so it matches the terminal.

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `surface` | string | `"terminal"` | Where /planning:interview asks its rounds: terminal (default, inline) or page (a local 127.0.0.1 page the session watches). Unset or terminal: terminal, and the interview names the other available surfaces in one line. |
| `question_pacing` | string | `"round"` | How /planning:interview asks a round's ready questions: round (default, one message), single (one question per message, largest blast radius first) or auto (single for a broad, open-ended topic, else round). A session request overrides it there; a repository's planning.yaml overrides this value. |
| `question_detail` | string | `"standard"` | How much of each question /planning:interview prints: standard (default; hides Origin, Basis, Checked against and the source quote), full (the whole block) or lightning (condensed entries, up to 8 a round in one message). The round file keeps the full block. |
| `ask_when` | string | `"decision"` | Which choices /planning:interview asks in the terminal: decision (default, every choice with a live alternative) or stop-list (only the interview's stop list; the rest is decided from evidence and shown as one line you can reopen). A session request or planning.yaml overrides it. |
| `questions_per_round` | number, *min 1* | `4` | The most questions one /planning:interview round asks (default 4); ready questions over it go to the next round. A shared session holds at most 8 whatever this says. A session request or planning.yaml overrides it. |
| `citation_links` | string | `"plain"` | How /planning:interview prints a file citation: plain (default, file.md:48), vscode (a link that opens the line in VS Code, in its WSL remote form inside WSL) or file (a file:// link to the file). The round file always keeps plain labels; planning.yaml overrides this value. |
| `use_ask_user_question` | boolean | `false` | When enabled, the planning skills' question rounds (interview, prd, design, plan) render a round of independent questions that fits one AskUserQuestion call instead of inline prose. Default: inline prose (dictation-friendly). |
| `use_emoji_question_markers` | boolean | `true` | When on, each interview round question leads with a ❓ anchor on its `Q<N>` line and its My recommendation line leads with ➡, in the terminal and on the page surface. Purely presentational: persisted artifacts never carry the emoji. Default: on; turn off for plain text. |
| `shared_session_open_browser` | boolean | `true` | When on, starting a /planning:interview shared session opens the owner's page in the default browser. Turn off to open it yourself. Default: on. |
| `tunnel_hostname` | string | *(none)* | Hostname of a named Cloudflare tunnel for /planning:interview shared sessions (such as interview.example.com), so the guest link survives a restart. One session serves it at a time; others get a quick tunnel. Empty (default): a quick tunnel, whose link changes on restart. Setup: shared/README.md. |
| `tunnel_token_file` | string | *(none)* | Absolute path, or one starting with ~/, of a file holding the named tunnel's token, readable only by you; cloudflared runs from it. Used only when tunnel_hostname is set. Default: empty. |
| `tunnel_api_token_file` | string | *(none)* | Absolute path, or one starting with ~/, of a file holding a Cloudflare API token with Cloudflare One Connector: cloudflared Write (it can change every tunnel in the account), readable only by you; sessions check connectors and route the tunnel to their port. Empty: port 8765. See shared/README.md. |
| `live_sandbox_hostname` | string | *(none)* | Leave empty for a Quick Tunnel per live prototype (default). For one live prototype at a time, use a dedicated hostname such as proto.sandbox-example.net on a separate site and a separate named Cloudflare tunnel from the interview. |
| `live_sandbox_token_file` | string | *(none)* | Private file holding the dedicated named tunnel's run token. Use an absolute path or a path starting with ~/ and a different tunnel from the interview. Leave empty for Quick Tunnels. |
| `live_sandbox_api_token_file` | string | *(none)* | Optional private Cloudflare API token file for routing the sandbox tunnel to the approved port, including changing build folder ports. Use an absolute path or a path starting with ~/. Without it, configure ingress yourself. Quick Tunnels need no token. |
| `plan_store` | string | `"local"` | Where /planning:plan keeps an approved plan: local (default, PLAN.md in the memory slice only) or tracker (also posted as one comment on the claimed work item). A repository's docs/conventions/planning.yaml plan_store key overrides this value. |
| `plan_reader` | string | `"step-by-step"` | How much of an approved plan /planning:plan publishes: step-by-step (default, the whole plan), standard (Brief, design, phase outline) or guardrails (Brief and design). A --reader argument overrides it per run; a repository's docs/conventions/planning.yaml plan_reader key overrides this value. |
| `phase_order` | string | `"composed"` | How /planning:plan orders phases: composed (default: dead-code removal, integration slice, riskiest unknown, scaffold, features), subtraction-first (removal, scaffold, features) or riskiest-first. A repository's docs/conventions/planning.yaml phase_order key overrides this value. |
| `scaffold_stubs` | boolean | `false` | When on, /planning:design hands off the stub files and signatures a change needs, and /planning:plan puts one stub phase right after dead-code removal (first when there is none). Default: off. A repository's docs/conventions/planning.yaml scaffold_stubs key overrides this value. |
| `time_units` | boolean | `false` | When on, the planning skills may state an estimate or budget of work in hours, days or weeks; when off they use the work_size levels instead. Practice cadence and measurement windows are not affected. Default: off. A repository's docs/conventions/planning.yaml time_units key overrides this value. |
| `medium` | string | `"auto"` | Where planning views go. auto (default): plan, brainstorm and design views go to a private Artifact, kept by the publish gate for a non-public repository or credential-shaped record; PRD and interview views stay local. terminal: no page; file: local; artifact: publish anyway; hosted = artifact. |
| `branding` | string | *(none)* | Palette, type and logo overrides for rendered HTML pages as one JSON object matching branding in docs/conventions/rendered-views.yaml. Empty (default): shipped look. Repository team and personal override files win; invalid values are reported and ignored. |
| `own_folder_gate_enabled` | boolean | `true` | Deny a Bash, Glob or Grep call aimed at this plugin's own folder and point the agent at Read; the plugin's scripts still run. Default true. A repository's docs/conventions/planning.yaml own_folder_gate_enabled key sets it for contributors who have not set their own. |
| `native_suggestions` | string | `"auto"` | Whether skills suggest Claude Code commands only you can run. auto (default) suggests /goal in draft-goal-condition, whose condition is for it, and not /plan in plan; on suggests both in attended runs; off hides both. A repository's native_suggestions in planning.yaml beats this option. |

### How to set these

Set the options above for `planning@<marketplace>`, replacing `<marketplace>` with the
marketplace you installed this plugin from:

- **In a session or headless:** [`/plugin` in a session](https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session) or
  [`claude plugin configure`](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure). The configure command is the preferred
  headless route in the [plugin-reconfiguration convention](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/plugin-reconfiguration.md), which records its limits.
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
