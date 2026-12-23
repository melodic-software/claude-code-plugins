# harness-config

A Claude Code plugin bundling nine configuration-health skills (plus a `setup` skill) for one
cohesive capability: keeping a repo's Claude Code configuration healthy. Each skill answers a
different question about the same surface:

| Skill | Question it answers |
|---|---|
| `/harness-config:audit` | Are the configuration FILES (`settings.json`, `settings.local.json`, `.mcp.json`, hooks, plugins, permissions) correct against upstream truth? |
| `/harness-config:audit-automation-gaps` | Is the configured automation SET the right set? Are there genuine gaps, judged against the enforcement hierarchy? |
| `/harness-config:audit-permission-grants` | Are the permission GRANTS (`allowed-tools`, `permissions.allow`) portable and durable? Do they survive auto mode, work across machines, and live where they can take effect? |
| `/harness-config:audit-permission-state` | Which permission rules are actually IN EFFECT, and where does each one come from, across managed policy, user-global, project, local, and the pre-v2.1.211 start-directory copy? |
| `/harness-config:audit-instructions` | Are the INSTRUCTIONS you wrote (CLAUDE.md, a natively read AGENTS.md, rules, skill bodies, agents, hooks, output styles) still earning their context cost against current model capability, or are they leftover workarounds for an earlier model's failures that now hold the current one back? |
| `/harness-config:audit-pass` | Can all of that run as ONE ordered, resumable pass over a named target, with every scope inventoried before any check, one reconciled findings artifact, and one human gate, instead of several separate runs whose results nobody reconciles? |
| `/harness-config:unhobble` | What does the CURRENT MODEL actually still need, measured rather than reasoned: reversibly strip the project's standing instructions to a bare baseline, log real stumbles, and re-add only what the evidence earns back? |
| `/harness-config:audit-prompting-postures` | What posture guidance does an instruction component LACK that the official prompting guide says its purpose needs (delegation, guardrails, stop rules, destructive-action confirmation)? |
| `/harness-config:draft-auto-mode-rules` | What should and should not be auto-approved, written as a paste-ready `autoMode` classifier block (each entry in the shape the classifier reads well, every section keeping `$defaults`) drafted by interview and printed only, never written to a settings file? |

The instruction/memory-layer *hygiene* question (is `CLAUDE.md` too long, well-placed, free of
inferable content) is owned by the `audit` skill in the separate `harness-memory` plugin;
`audit-instructions` here owns the distinct *capability* question (do these instructions still fit
what current models need) and routes memory-layer hygiene findings to `harness-memory:audit`.

Boundary: `harness-memory` owns the health of `CLAUDE.md`, `AGENTS.md`, `CLAUDE.local.md`,
`.claude/rules/` and auto-memory (structure, size, placement, index integrity); `audit-instructions`
here judges whether instruction text across those files and skills, agents and hooks still fits the
current model, and runs no memory-file hygiene checks.

All default to report-only; mutations (`--fix`, `--implement`) require explicit opt-in and per-item
user approval. `audit-permission-grants` is report-only (its correct remediation is operator-manual).

## What each skill does

### audit

Five phases: run the engine, validate the judgment rows of nine categories (schema, permissions,
MCP servers, hooks, plugins, env vars, skill-listing budget, model and effort settings, deep-link
registration), recheck against live official docs and known upstream issues, report severity-rated
findings, and optionally fix. `scripts/audit-engine.sh` decides every deterministic row in one run
and writes a findings document whose rows carry `audit-pass`'s identity tuple, so a later run can
diff against it and `audit-pass` can append it unchanged; the model reads that document and does
only what needs a reading. Plugin drift is detected against the `marketplace.json` of
each marketplace declared in the audited file, fetched for a `github` source and read from disk for
a `directory` source (ORPHAN / NEW / RENAME modes, NEW computed against the merged user, project and
local scopes and reported only), with a fix that removes only orphan `false` entries, never adds a
key, and never removes a plugin the user explicitly enabled. Hooks are
inventoried from the directory the session loads, and a divergence from the registry's cache is
reported. The skill-listing budget is read from an existing debug log before anyone is asked to
relaunch. `settings.local.json` is inspected structurally (key counts and the four model and
effort keys) only, never read or echoed. `scripts/check-doc-citations.sh` greps every docs page the
checklist cites for the keys and sentences it relies on. The engine and the citation check both read
docs pages through `scripts/fetch-docs.sh` (a synced copy of the shared `lib/fetch-docs.sh`), which
writes each page verbatim plus a per-run manifest (`url`, `retrieved`, `sha256`, `status`,
`content_type`, `bytes`, `lines`, `state`, `reason`, and `claude_version`).

```shell
/harness-config:audit              # full report-only audit
/harness-config:audit permissions  # one category
/harness-config:audit --fix        # audit, then apply approved fixes
```

### audit-automation-gaps

Discovers automation-gap candidates (hooks, MCP servers, skills, subagents, scheduled tasks), then
deep-dives each against eight quality gates (already enforced, too slow, not scriptable, zero
incidents, already exists, YAGNI, platform mismatch, premature) with required evidence. Default
verdict is REJECT. A clean bill of health is a valid outcome.

```shell
/harness-config:audit-automation-gaps               # evaluate, recommend-only
/harness-config:audit-automation-gaps hooks         # one category
/harness-config:audit-automation-gaps --implement   # implement user-approved items
```

### audit-permission-grants

Audits permission GRANTS (not file correctness, which is `audit`) for the failure modes that
make a grant silently do nothing: interpreter-wildcard / blanket rules that Claude Code drops on
entering auto mode, hardcoded absolute machine/user paths (Bash rules match literally, no expansion),
and inert plugin self-grants. A deterministic detector scans skill/command/agent frontmatter
`allowed-tools` and the project, local, and user-global `permissions.allow` arrays, and recommends the
bare-command-on-PATH pattern. A broad rule in the user-global file
(`${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json`) reaches every project. The remediation of a
finding there is the operator's, since no skill can write that file. Where a prompt approval is
saved is in [permissions: permission system](https://code.claude.com/docs/en/permissions#permission-system).
The principle and citations live in the marketplace [permission-rule-hygiene convention](../../docs/contracts/permission-rule-hygiene/README.md).
Report-only.

```shell
/harness-config:audit-permission-grants              # full grant audit
/harness-config:audit-permission-grants frontmatter  # allowed-tools only
/harness-config:audit-permission-grants settings     # permissions.allow only
```

### audit-permission-state

Reports the permission state actually in effect. Claude Code exposes no `claude permissions`
subcommand and no machine-readable export, so "where is this rule coming from" has meant reading five
files in five places and hoping you knew all five. A deterministic reader discovers every settings
scope, covering managed policy, user-global, project, local, and any pre-v2.1.211 copy left in the
session's start directory, then inventories each one's `allow` / `ask` / `deny` rules with its source named.

The status vocabulary separates two cases: `absent` means looked and found nothing, `skipped` means could not
look. The managed scope is four admin surfaces per OS, not one file, plus the server-managed
cache record; the Windows policy registry keys and the macOS managed-preferences domain are optional
platform integrations that degrade visibly while the
portable core (the JSON file and its `managed-settings.d/` drop-ins) still reads. Server-managed
settings are cached at `~/.claude/remote-settings.json`; the cache is disclosed and not folded into
the effective set. The failure read is the Organization policy line in `/status`. Report-only:
it writes nothing in any scope, and managed policy is read-only by construction.

```shell
/harness-config:audit-permission-state           # scopes + rule inventory
/harness-config:audit-permission-state --scopes  # which scopes exist and which were readable
```

### audit-instructions

Audits instruction *content* against current model capability, a different question from the
sibling audits (config-file correctness) and from `skill-quality:check` (structural lint) or
`docs-hygiene:write-for-agents` (token brevity). It sweeps the locally-owned surfaces (user + project
`CLAUDE.md`, a natively read `AGENTS.md`, `.claude/rules`, skill bodies, agent definitions, hook
instruction text, output styles) against a check catalog cited to current official prompting and harness doctrine, running
plugin-atomic, token-budgeted read-only lanes (see Lane sizing in `skills/audit-instructions/SKILL.md`), then a fresh-context verify pass that re-judges every removal
proposal before it is surfaced. Findings are tiered mechanical vs behavioral and delivered as a
report plus proposed diffs, report-only and never auto-applied. On memory-layer surfaces it runs only
the model-era checks and routes hygiene findings to the `harness-memory` plugin's `audit` skill (with
a documented fallback when it is not installed); upstream-owned plugin-cache and managed-file
findings route to the owning repository rather than being edited in place.

Check I15 asks whether two surfaces contradict each other, which is a different unit of judgment
from the other checks. A per-surface lane sees only one half of a pair, so I15 is answered by its own
pass over the pair set, against `skills/audit-instructions/reference/conflict-criteria.md` and `conflict-gates-and-pass.md`. The `conflicts` scope runs that
pass alone, so a scheduled hygiene routine can compose it on its own token budget.

```shell
/harness-config:audit-instructions              # every locally-owned surface, plus the conflict pass
/harness-config:audit-instructions skills       # one surface (claude-md|rules|skills|agents|hooks|output-styles)
/harness-config:audit-instructions conflicts    # the cross-surface conflict pass only
/harness-config:audit-instructions --opinion    # also run the default-off OPINION-tier checks
/harness-config:audit-instructions --unattended # nobody to answer: disclose the ~20-dispatch cost instead of asking
/harness-config:audit-instructions --resume     # continue the latest run, re-running only incomplete or changed lanes
/harness-config:audit-instructions --persist-findings  # also write I28-I33 findings as a review-findings file for review:fanout fix
```

### audit-pass

Coordinates one pass rather than adding checks: every check is delegated to the plugin that owns it
through a presence-gated invocation with a documented fallback. It supplies run semantics that
invoking those skills by hand does not:

- A three-scope inventory taken before any check runs: managed policy read-only, user scope routed
  as recommendations, and project scope.
- An exclusion set derived at run time from the target's own shared-source registry, the `vendor/`
  rule, `git worktree list`, and the pass's own artifacts.
- Content-derived finding identity that survives an unrelated edit above it.
- A `finding_id`-keyed suppression record with staleness reporting.
- Per-lane persistence with resume.
- One human gate per run.

Findings report in three tiers: derived (exact equality across runs),
judged (a stability tolerance whose violation fails the run's self-check), delegated. `/doctor` is an
operator handoff, never a dispatch, because it is interactive.

**The target must be a git repository**, and a non-git target is refused non-zero rather than
reinterpreted. The git requirement is not incidental: the state key,
the scan baseline, the worktree exclusion, and the top read-only assertion are all defined over git,
and suppression is enacted only by the *tracked* layer, so on a non-git target no suppression would
ever persist. Audit such a directory by opening it as a repository, or through the delegated skills
directly.

```shell
/harness-config:audit-pass                    # read-only pass over the current repo
/harness-config:audit-pass --opinion          # include the default-off OPINION-tier checks
/harness-config:audit-pass --resume           # resume an interrupted run
/harness-config:audit-pass --fix              # apply, per-finding confirmed, project scope only
/harness-config:audit-pass --repo api --repo web  # one pass per repository, findings merged
```

The target defaults to the active project root. A `target` naming another repository, or a target
form such as `--repo`, `--owner` or `--fleet`, runs one pass per repository with its own run state
and lock. A delegate that takes no target of its own reads only the active project, so outside it
that lane is listed as skipped rather than run against the wrong repository.

### unhobble

The empirical counterpart to `audit-instructions`: instead of judging instruction *text* against
doctrine, it measures the *model* against the repo with the instructions gone. Four resumable
phases:

| Phase | What it does |
|---|---|
| `snapshot` | Inventories the live project surfaces on a dedicated experiment branch and classifies each hook as policy or behavioral |
| `bare` | Reversibly strips the behavioral tier: tracked files via git, settings entries via manifest-recorded backups. Policy gates and managed settings are never touched |
| `observe` | You work normally in fresh sessions, logging real stumbles to a ledger |
| `readd` | Restores only instructions with at least two same-cause ledger rows, each restore citing its evidence. Everything else stays deleted, with git history as the archive |

The canonical trigger
is a frontier model release. Instructions written for the previous generation are the experiment's
subject. Human-gated at every mutation; the manifest and stumbles log live in the repo under
`.claude/unhobble/<experiment-id>/`, and `${CLAUDE_PLUGIN_DATA}` holds only `backups/` (see State in
`skills/unhobble/SKILL.md`).

```shell
/harness-config:unhobble            # guided full flow
/harness-config:unhobble snapshot   # inventory + classify + strip plan
/harness-config:unhobble bare       # apply the confirmed strip plan
/harness-config:unhobble observe    # ledger instructions for the observation window
/harness-config:unhobble readd      # evidence-gated restores; close the experiment
/harness-config:unhobble status     # manifest summary: phase, ledger rows, candidates
```

## Consumer conventions

The skills read the consuming repo's own `CLAUDE.md` (or the `AGENTS.md` a session reads natively,
whether in place of a `CLAUDE.md` or alongside one) / `.claude/rules/` for project-specific policy:
additional required permission patterns, documented reasons for disabled MCP servers, and a custom
enforcement hierarchy. Nothing project-specific is baked into the plugin.

`audit` and `audit-pass` read one tracked consumer-project file: the suppression record, the
`suppressions` mapping of `docs/conventions/harness-config.yaml` (the convention home the repository
binds, when it binds another; schema [`schemas/harness-config.schema.json`](schemas/harness-config.schema.json)),
layered per the marketplace's
[config-cascade](../../docs/contracts/config-cascade/README.md) contract, with its keys owned by
[finding-suppression](../../docs/contracts/finding-suppression/README.md). All layers absent is a
valid state. That record is also how a consumer declares session posture to `audit`: a baseline
finding the team has judged (for example a `git push` ask-gate in a repository whose cloud sessions
must push) is suppressed by its `finding_id` with a reason, and `audit` prints a paste-ready stanza
for every finding it raises. The skill never infers posture from the environment. An entry whose
`date` is older than `exceptions.max_days` (default 90; set it in the same file) is reported for
reconfirmation and keeps suppressing.

A hook plugin can ship `hooks/coverage.json`, declaring which baseline permission patterns its
guards block and the levers that narrow or switch them off. `audit` reads every enabled plugin's
manifest and demotes a covered pattern to `info` while the hook is live, citing the manifest. The
first shipper is this marketplace's `guardrails` plugin.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install harness-config@melodic-software
```

## Configuration

Three `userConfig` options. `native_suggestions` (`off` or `on`, default `off`, or `on` before Claude Code 2.1.334): whether
`audit-instructions`, `audit-permission-grants`, `audit-permission-state` and `draft-auto-mode-rules`
suggest a Claude Code command only you can run, such as `/permissions`; a `native_suggestions` key in
`<home>/harness-config.yaml` sets it for a repository and wins over the option, a personal
`<home>/harness-config.local.yaml` wins over both, and an invalid value is named and that layer
dropped: a valid higher layer still wins, otherwise `on`, never a lower layer's value. A run called with `--unattended` never suggests one and, with the value `on`, writes
`Withheld suggestion (unattended): /<name>` instead; with `off` it writes neither. `time_units` (default off): off, `audit-automation-gaps` sizes each
implementation plan as Small, Medium or Large; on, it may state the size in time units. A time
budget you state is kept in your words either way. A `time_units` key in
`<home>/harness-config.yaml` sets it for a repository and wins over the option.
`audit_pass_suppressions_file` (unset by default) names a file of your own `audit-pass`
suppression entries, which `audit` reads in every repository; your per-repository personal
override is `<home>/audit-pass.local.md`. `<home>/harness-config.yaml` is the
one tracked consumer-project file; it also holds `audit-pass`'s suppression record, above, and
the `verification` level (`off | light | standard | strict`, default `light`, with per-skill
`verification_skills`), read from the default branch only by `lib/read-verification.sh`, which
decides whether `audit-automation-gaps`, `audit-instructions`, `audit-pass` and
`audit-prompting-postures` dispatch their fresh-context verifiers
([levels](../../docs/contracts/verification-level/README.md)). Its `rule_inventory.declared`
list adds rows to the rule-to-enforcer inventory `audit-automation-gaps` prints, for rules no
file shows, such as a type that makes the mistake impossible.
Persistent plugin state: `audit-pass` writes its run reports and manifests under
`${CLAUDE_PLUGIN_DATA}`, which resolves under `~`, outside a target below the home directory and
inside one at or above it. `audit-instructions` keeps its run files under
`${CLAUDE_PLUGIN_DATA}/audit-instructions/runs`, and `unhobble` keeps pre-strip `backups/` under
`${CLAUDE_PLUGIN_DATA}/unhobble/<experiment-id>/`. A run never *scans* what it wrote: where the resolved report path is
contained in the target, the run excludes that path before writing and says so.
Network: `audit` fetches official docs pages and each registered marketplace's `marketplace.json`
from `raw.githubusercontent.com` (read-only; a failed fetch degrades to SKIP).

## Requirements

The bundled scripts run in `bash` (Claude Code's Bash-tool shell on every platform;
[Git Bash](https://code.claude.com/docs/en/setup#set-up-on-windows) on native Windows). The
JSON-parsing scripts require `jq` 1.6 or later; the plugin-drift check and the docs fetcher additionally require `curl`; and `awk`
and `sort` are required by several skills, not one: `audit`'s engine (both),
`audit-automation-gaps`' inventory (`awk`), `audit-pass`'s retirement and digest helpers (both),
`audit-permission-grants`' rule check (both), `audit-permission-state`'s scripts (both), and
`audit-instructions`' scans (both). Only `audit-instructions`' two scans probe for them and
`exit 2` naming the one that is missing; the others call them unguarded, so an absent `awk` or `sort` surfaces there as a bare `command not
found` partway through a run. Both ship with every POSIX userland, so a missing one means a minimal
shell environment (Git Bash, a `busybox` shim) rather than an absent package. Install a full
userland (Git for Windows; `gawk`/`mawk` plus `coreutils` on Linux; `brew install gawk coreutils`
on macOS).

`audit-pass` and `audit-instructions` also need `sha256sum` or `shasum`: their digest,
finding-identity and lane scripts exit naming both when neither is on `PATH`.

`python3` is required by `audit-pass`, which cannot record or assemble findings without it, and by
`audit-instructions`' restatement scan. Without it, `audit-permission-state` skips its `autoMode` block
lane and the docs fetcher leaves an HTML-only page unread; both continue. Install it with
`winget install Python.PythonInstallManager` then `py install default`, `brew install python`, or
`apt-get install python3`, and make sure the name `python3` resolves on `PATH`.

Run `/harness-config:setup` (`check` by default) to verify these prerequisites; `apply`
gives platform install guidance and re-verifies.

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `time_units` | boolean | `false` | When on, /harness-config:audit-automation-gaps may state the size of an implementation plan in minutes, hours, days or weeks; when off it gives a relative size (Small, Medium, Large) instead. A time budget you state is kept in your words either way. Default: off. |
| `audit_pass_suppressions_file` | file | *(none)* | Your own audit-pass suppressions file (Markdown), read by /harness-config:audit in every repository. Only a repository's team record enacts a suppression; an entry here the team record lacks is reported personal-only. Default: unset. |
| `native_suggestions` | string | `"off"` | Whether skills suggest Claude Code commands only you can run, such as /permissions. off (default) hides them; on shows them in attended runs. A repository's native_suggestions in harness-config.yaml beats this option; a personal harness-config.local.yaml beats that. |

### How to set these

Set the options above for `harness-config@<marketplace>`, replacing `<marketplace>` with the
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
