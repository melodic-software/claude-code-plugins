---
description: "If fewer-permission-prompts resolves in this session, prefer it for prompts; this skill merges every settings scope read-only into allow/ask/deny set in effect (source/precedence per rule), flagging auto-mode drops. Use when: 'what permissions are actually in effect', 'which of my rules survive auto mode', 'is my managed policy being read'."
argument-hint: "[--repo <dir>] [--json] [--unattended] [--scopes|--entry-diff|--lint|--managed|--block]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: anytime
  summary: Report the permission rules actually in effect and what auto mode drops
---

# Audit permission state

**Arguments.** `[--repo <dir>] [--json] [--unattended] [--scopes|--entry-diff|--lint|--managed|--block]`. Full form: (none) every read-only stage | `[--repo <dir>]` anchor target repo | `[--json]` `candidate-handoff/v1` envelope | `[--scopes]` `[--entry-diff]` `[--lint]` `[--managed]` `[--block]` narrow | `[--oracle]` `[--critique]` priced

## Purpose

For "where is this rule written", use `/permissions`. This skill answers a different question: it
computes the merged allow/ask/deny outcome itself, locally and off a live session, as line records a
script can read, and it reports a scope it could not read apart from one that was empty.

- **Pointer**: when deciding whether a built-in surface already exports the merged set, fetch
  [CLI commands](https://code.claude.com/docs/en/cli-reference#cli-commands) and the `/permissions`
  row of [commands: all commands](https://code.claude.com/docs/en/commands#all-commands) live.
- **Recheck trigger**: a release note mentions a permissions export or a `/permissions` export
  action, or either section adds one.

It answers a question the siblings do not. `audit-permission-grants` asks whether the grants you
**wrote** are durable and portable; `audit` asks whether your config files are **correct**. This
skill asks what is **in effect**: which scopes exist on this machine, which of them this reader
could actually open, and what each one holds.

## Scope boundary (route out)

- Grant portability and auto-mode durability (P1/P2/P3) → `harness-config:audit-permission-grants`.
- Settings-file correctness **outside the permission plane** (schema and unknown keys, baseline
  deny/ask presence, deny-rule placement, MCP, hooks, plugin drift) → `harness-config:audit`. The
  permission plane's own dead config, the `disableAutoMode` type trap, and rules that cannot match
  stay here, in Phase 4: they are read across all five scopes at once, which is this skill's asset
  and not something a project-scope reader can do.
- The instruction layer (CLAUDE.md, a natively read AGENTS.md, rules, auto-memory) → the
  `harness-memory` plugin.

## Boundary, native Claude Code surfaces

Two native surfaces act on the same permission rules this skill reports, so "fix my permissions"
can mean any of the three.

- **`fewer-permission-prompts` (bundled skill)**: writes an allowlist into project settings to cut
  prompts. Either the model or the person may run it.
- **`/permissions` (built-in command).** The person's interactive editor for rules by scope and
  for auto mode's classifier rules. This skill never runs it.
- **This skill (marketplace plugin).** Computes the effective merged set across every scope, off a
  live session, with source, precedence, auto mode drops, and dead config. It writes nothing.

The built-in `/status` command is the person's in-session view (what it lists: its row of [All commands](https://code.claude.com/docs/en/commands#all-commands)).
This skill never runs it; its `inert` record, naming the rule that outranked each beaten entry, is the evidence-backed answer off a live session.

**Native suggestions.** Resolve `native_suggestions` by walking these layers from highest to lowest and stopping at the first one that is set:

1. The `native_suggestions` key of `<home>/harness-config.local.yaml`.
2. The same key of `<home>/harness-config.yaml`.
3. `${user_config.native_suggestions}` (a literal unexpanded token means unset).
4. None set: `on`.

`<home>` is what `bash "${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-home.sh"` prints, else `docs/conventions`. If the layer you stop at holds a value other than `on` or `off`, name it and resolve `on`; never fall through to a lower layer. When the result is `off`, skip the `/permissions` offer below and write nothing in its place, not even a note that it was skipped or why.

**Routing.** When the bundled `fewer-permission-prompts` skill resolves in this session, prefer it
for reducing prompts by writing an allowlist; prefer this skill to see what is in effect. When the
report ends with a rule the person wants added, removed, or moved, offer it to the person:
If /permissions is available in your session (gate basis: it varies by version and host; records
in [reference/native-surfaces.md](reference/native-surfaces.md)) and native suggestions are on
(`native_suggestions`, [Configuration](../../README.md#configuration)), you can run it to view and
edit these rules interactively. When the caller passes
`--unattended`, omit the offer, write `Withheld suggestion (unattended): /permissions` in the
output, and do not ask; without that flag it asks.

**Mutation gate.** `fewer-permission-prompts` writes project settings, and `/permissions` writes
whichever scope the person edits. This skill never chains into either on its own behalf.

**Availability is never assumed.** Settings, version and host decide whether either surface
resolves; this section states what to do
when they resolve, never that they are present. The four-part records live in
[reference/native-surfaces.md](reference/native-surfaces.md).

## Report-only, permanently

**This skill writes no settings file, in any scope, under any flag.** That is the contract, and it
holds including under `--oracle`. It is not the same as writing nothing at all: `--oracle` spawns a
real `claude -p` session, and a session rewrites `~/.claude.json` and adds project, session-env,
security, subagent and backup state under your config directory. The flag prints that before it
spawns anything. Every other action writes nothing anywhere. This skill treats managed policy as
read-only by construction: it reads the managed sources and never authors them.

- **Pointer**: when deciding which managed sources exist and who can write each, fetch
  [managed settings: where each mechanism stores the policy](https://code.claude.com/docs/en/managed-settings#where-each-mechanism-stores-the-policy)
  live.

## Arguments

Parse `$ARGUMENTS`. **Flags narrow; they never widen.**

- (no argument): every read-only stage, in order, through one entry point. See "Run it" below.
- `--repo <dir>`: anchor project and local settings discovery at `<dir>` without writing to it; user
  and managed surfaces remain read-only as today and are still recorded in the output.
- `--json`: emit a `candidate-handoff/v1` JSON envelope on stdout (validated against
  `docs/contracts/candidate-handoff/candidate-handoff.schema.json`), mapping lint, managed-conformance,
  auto-mode entry-drop, and block-lint findings to `candidates[]` (`human_gated: true`) and any
  unreadable, skipped, or unavailable scope/stage to `gaps[]`.
- `--unattended`, anywhere: the caller declares nobody is present, changing the `/permissions` offer
  (see "Boundary" above), refusing `--oracle`, and failing open into `gaps[]` under `--json`. Pass
  `--unattended` directly to `audit.sh`.
- `--scopes`: surface records only, no rule inventory and no downstream stage. Use when the question
  is "which scopes exist and which could you read", not "what is in them".
- `--entry-diff`: inventory, merge, and the auto-mode entry diff (Phase 3).
- `--lint`: inventory and the permission-plane lint (Phase 4).
- `--managed`: inventory and the managed-conformance report (Phase 6).
- `--block`: the `autoMode` block lint (Phase 5). Reads the CLI, not the inventory, so it runs alone.
- `--oracle`: with `--entry-diff`, cross-check the prediction against the harness's own drop
  narration. **Spawns a real `claude -p` session**; never fires without this flag. See its cost
  notice, which the run prints before anything is spawned.
- `--critique`: with `--block`, add `claude auto-mode critique`. Slow, and it truncates or returns
  nothing while still exiting 0, so its result is reported as unavailable rather than as clean.

## Run it

One entry point runs each stage once and fans the inventory out, instead of walking every scope once
per pipeline:

```shell
bash "${CLAUDE_PLUGIN_ROOT}/skills/audit-permission-state/scripts/audit.sh" $ARGUMENTS
```

The phases below document what each stage decides and how to read it. Every stage script stays
independently invocable and composes on its own, which is what `draft-auto-mode-rules` and
`audit-pass` rely on; `audit.sh` is a convenience caller, never a gateway.

**Read the `status=` token on every summary line before the counts above it.** `status=read` means
the stage saw every scope; `status=incomplete` means at least one could not be opened and the counts
cover only what was read. A finding count of zero under `status=incomplete` is not a clean bill.

**Search scope.** Search plugin sources with the Grep or Glob tool rooted at the installed version
directory of the plugin in question (its `installPath` in `plugins/installed_plugins.json` under the
config directory), never the whole plugin cache; search transcripts with Grep rooted at one session
directory; bound any shell walk with `timeout` below the Bash tool's own. Hand this rule to any
subagent this run starts: a recursive search of `~/.claude/plugins/cache` walks every marketplace and cached
version.

## Phase 1: Discover and inventory

Stage: `permission-state.sh`, the deterministic spine every other stage consumes. It emits one record
per line:

```text
<scope> <surface> <status> <path>          one per settings surface
rule <scope> <surface> <kind> <rule text>  one per allow/ask/deny entry
NOTE: <text>                               anything the operator must know
```

| Field | Values |
| --- | --- |
| `scope` | `managed`, `user`, `project`, `local`, `startdir-local` |
| `surface` | `file`, `dropin-dir`, `dropin-file:<name>`, `registry`, `plist` (managed); `toplevel` (project, see Scopes); `settings` elsewhere |
| `status` | `present`, `absent`, `unreadable`, `invalid-json`, `skipped`, `not-applicable` |
| `kind` | `allow`, `ask`, `deny` |

## Phase 2: Merge into the effective set

Stage: `permission-merge.sh`, fed the inventory. It reports what is actually in force, each rule
carrying its provenance. It passes the records above through, then appends:

```text
CAVEAT: <text>                                                 what bounds the claim
effective <kind> scopes=<a,b> precedence_basis=<token> <rule>  one per live rule
inert <kind> scopes=<a,b> outranked_by=<kind> <rule>           one per beaten entry
carveout <kind> source=<scope>:<surface> [bare] <rule>         one per ! Read/Edit rule
```

These mechanics decide those records, and conflating them produces confident wrong answers:

- **The merge treats rules as merging across scopes, never overriding**, so the same rule in the
  same list at two scopes has no winner. Both are live, and `scopes=` names every contributor.
  Never report one of them as having overridden the other.
- **The merge decides kind by the fixed evaluation order `scripts/permission-merge.sh` encodes,
  across scopes, and records which rule made another inert.** That `inert` record is what answers
  "why is my allow rule ignored". When checking that order and whether scope rank enters it, fetch
  [settings: permission rules combine differently than you expected](https://code.claude.com/docs/en/settings#permission-rules-combine-differently-than-you-expected)
  live.
- **The merge treats a bare tool name as reaching every call of that tool.** A whole-tool deny
  makes every other rule naming that tool inert, other denies included, with the one exception
  `reference/criteria.md` names. A whole-tool ask leaves no scoped allow for that tool in effect.
  Both print a `NOTE:` naming the tool.
- **The merge keeps a `!` carve-out inside its own source.** A deny or ask `Read` or `Edit` rule
  whose pattern starts with `!` is reported as a `carveout` record naming the one file it came
  from, never merged across scopes, so never read it as reopening a path another file blocks. A
  carve-out whose pattern is a bare `!` is tagged `bare`, and its effect is a known gap the merge
  does not model.
  - **Pointer**: when you need what a carve-out reaches, fetch
    [permissions: Read and Edit](https://code.claude.com/docs/en/permissions#read-and-edit) live.

`reference/criteria.md` maps every `precedence_basis` token to the docs section it follows from,
and states the two standing bounds the run prints.

## Phase 3: What entering auto mode drops

This stage predicts which of your broad allow rules auto mode sets aside on entry, with no notice,
until the session leaves auto mode again, and which carry over.

**It describes a transition not every run shape makes, so state the precondition when you report
it.** The run prints it as a `DIFF-NOTE`, with a run shape that never makes the transition and the
pointer to the live start-mode table; carry it rather than presenting the diff as unconditional. `reference/criteria.md` §"The auto-mode entry
diff" and §"The precondition: which sessions enter auto mode at all" hold the pointers.

Stage: `automode-entry-diff.sh`, fed the merge.

```text
DIFF-NOTE: <text>                                     classifyAllShell state, bounds
entry-diff dropped class=<class> scopes=<a,b> <rule>  dropped on entry
entry-diff suspended reason=classifyAllShell ...      suspended while auto mode is active
entry-diff kept scopes=<a,b> <rule>                   carries over
entry-diff summary allow_before=<n> dropped=<n> suspended=<n> kept=<n>
```

- **The diff covers allow rules only.** We treat deny and ask as evaluated before the classifier
  in every mode, so they are not part of this diff. Do not report them as "surviving".
- **Neither label is permanent.** `dropped` and `suspended` both describe what is in force while auto
  mode is active, and this skill edits no settings file. What Claude Code does with those rules
  when the session leaves auto mode:
  [how auto mode evaluates actions](https://code.claude.com/docs/en/permission-modes#how-auto-mode-evaluates-actions).
  The two labels are kept apart because the remedies differ: a `dropped` rule is fixable by
  narrowing that rule, while `suspended` is a global switch no rule edit reaches.
- **`class` names the reason**: `blanket`, `interpreter-wildcard`, `wrapper-wildcard`,
  `leading-wildcard`, `path-wildcard`, `package-manager-run`, `agent`, or `monitor`. The six shell
  shapes come from `lib/permission-patterns.sh`, the vocabulary `audit-permission-grants` check P1
  also scans with; `agent` and `monitor` are whole-tool classes this script tests on the tool token,
  `monitor` with the version bound `reference/criteria.md` §"The auto-mode entry diff" records.
- **`autoMode.classifyAllShell` inverts the answer wholesale.** The stage treats it, when true, as
  suspending *every* Bash and PowerShell allow rule, so narrow rules do **not** carry over. It
  resolves the key only from the scopes it treats the classifier as reading, so a project- or
  local-scope copy is reported inert rather than obeyed. `reference/criteria.md` holds the pointers.
- **`--oracle` is opt-in and priced.** It spawns a real `claude -p` session to corroborate the
  prediction, and prints what that session costs and leaves behind before it spawns anything; the
  measured list is `reference/criteria.md` §"The auto-mode entry diff", "What the oracle costs,
  measured". A capture that yields nothing is **unavailable**, never an empty drop set.

## Phase 4: Configuration that is written but never read

The permission plane accepts things it silently ignores. This finds them across every scope at once,
before a session starts:

Stage: `permission-plane-lint.sh`, fed the inventory.

```text
finding <severity> [<check>] <scope> <detail>
lint summary findings=<n> checks_run=<n> status=<read|incomplete>
```

Twelve checks: three `C2-*` dead-config gates, `C5-disableType`, and eight `C6-*` rule-shape checks, including a malformed Tool(content) rule, an uncompilable Read/Edit path, and a `*` in a Bash allow rule's leading variable assignment.
`reference/criteria.md` maps each to the docs section it follows from and lists the legitimate rule
shapes the checks are written not to flag.

- **`C5-disableType` is the one to read first.** It flags any value other than the string
  `"disable"` as a false lockout: valid JSON the operator believes locks auto mode out. When deciding which value
  locks it out, fetch
  [settings reference: `disableAutoMode`](https://code.claude.com/docs/en/settings-reference#disableautomode)
  live (as of 2026-11-03; recheck when that section changes the value that disables auto mode).
- **The three `C2` gates stay separate findings.** Different scope sets, different version histories:
  an operator who fixed one and saw the count drop would reasonably believe they had fixed all three.
- **`findings=0` is a clean bill only under `status=read`.** Under `status=incomplete` a scope could
  not be opened and was never linted; the accompanying `LINT-NOTE` names which.
- **Advisory: the lint always exits 0 when it ran.** Exit 2 means it could not run at all, never
  "nothing found".

## Phase 5: The `autoMode` classifier block

A different surface from everything above: four natural-language sections an LLM classifier reads,
not permission rules the harness matches. Independent of the pipeline, it reads the CLI, not stdin:

```shell
bash "${CLAUDE_PLUGIN_ROOT}/skills/audit-permission-state/scripts/automode-block-lint.sh" [--critique]
```

- **`C4-defaults`**: a customized section that omits `"$defaults"`. We treat such a section as
  **replacing** the built-in list rather than adding to it, so the finding names how many built-in
  entries are gone. `reference/criteria.md` §"The `autoMode` block lane" holds the pointer.
- **`C2b-contradiction`**: the same subject in `allow` and in a deny section.
- **`C3-shadowed`**: an entry an earlier `hard_deny` already forecloses, so it can never fire.
- **`C5-provenance`**: a date or issue reference in an entry you wrote.
- **`--critique` surfaces `claude auto-mode critique`, wrapped and never replaced.** It owns the
  semantic judgment. What this adds is honesty about it: its exit status is not trusted, so a
  mid-sentence cut is reported as truncated, and an empty result is reported as unavailable, telling
  you to run the critique yourself, never as rules that are clean. The measured runs behind this are
  `reference/criteria.md` §"The measured defensive contract".

**This lane is optional.** It needs `python3`: the `claude auto-mode config` output needs a
non-strict parser, which neither `jq` nor a line-oriented POSIX filter provides
(`reference/criteria.md` §"The measured defensive contract" records why). Absent `python3` or
`claude`, the lane prints a visible skip notice and exits 0; every other stage still runs.

**Exit status is never trusted here.** A run that exits 0 having produced nothing is reported
`status=unavailable` with an explicit "this is NOT a clean bill". The distinction between "your block
is clean" and "the block was never read" is the whole point.

## Phase 6: What managed policy actually enforces

An administrator deploys managed policy believing it is policy. Some of it is; some is not, and
nothing surfaces which. Stage: `managed-conformance.sh`, fed the inventory.

- **`managed enforced deny <rule>`**: the strongest thing an administrator can write. We treat a
  managed permission rule as outranked by no level, command line included, and a tool denied at
  any level as allowed at none.
- **`managed loosenable rule …`**: the interaction that surprises people, reported when a
  lower-scope rule of an earlier-evaluated kind outranks a managed rule, because an administrator
  reads the managed rule as policy. When deciding how managed rules rank and evaluate, fetch
  [permissions: settings precedence](https://code.claude.com/docs/en/permissions#settings-precedence)
  live.
- **`managed loosenable autoMode`**: we report a managed `autoMode` section as **additive, not a
  policy boundary**, since a developer's own entries can loosen it.
- **`managed loosenable lockout`**: `disableAutoMode` set to anything but the string `"disable"`.

`reference/criteria.md` §"Managed policy, and what it does not buy" holds the pointers for all
four.

**This report never prescribes.** It says what the consumer's own policy does and does not achieve;
every rule string it prints came from a file it read. It ships no security floor of its own.

**Completeness is bounded on every run.** "Managed" means the local admin surfaces only. We do not
fold the server-managed cache into the effective set, and do not treat it as the live policy. When
deciding where the cache lives and how current it is, fetch
[server-managed settings: fetch and caching behavior](https://code.claude.com/docs/en/server-managed-settings#fetch-and-caching-behavior)
live. A surface that could not be read gets its own note saying so, because an administrator
reading silence as "no policy deployed" is the failure this report exists to prevent. The note
routes that diagnosis to the Organization policy line in `/status` and `claude doctor`.

- **Pointer**: for where a managed source and a policy that failed to load are shown, see
  [Read the source in /status](https://code.claude.com/docs/en/managed-settings#read-the-source-in-/status)
  and the `/status` row of [All commands](https://code.claude.com/docs/en/commands#all-commands).
- **As of**: 2026-09-28
- **Recheck trigger**: those pages drop the Organization policy line or stop naming `/status` as the
  place a managed source is shown.

## Reading the output honestly

<!-- fresh-eyes-exempt: external-input -- the material judged here is the consumer's own configuration as read by a deterministic script; no step in this skill judges output this skill authored -->

Interpret and report the records below; the judgment is over the consumer's configuration, never over
anything this skill produced. The status vocabulary carries the whole point of the skill, so do not
collapse it in the report:

- **`absent` means looked and found nothing.** **`skipped` means could not look.** Never present a
  `skipped` surface as "no policy". Say the surface was not read and why. The script emits a `NOTE:`
  naming the reason every time.
- **Every scope and every managed surface emits a record on every OS**, including the ones that do
  not apply here (`not-applicable`). A surface missing from the output is a defect in this reader,
  not evidence about the machine.
- **`managed` means the local managed surfaces.** The script does not fold the server-managed cache
  at `~/.claude/remote-settings.json` into the effective set, and treats the Organization policy
  line in `/status` as the failure read. The script says so on every run; carry it into the report
  rather than implying completeness.
- **An `ask` finding names where the contract lives**: the auto mode config page, and the
  upstream issue anthropics/claude-code#83766 against it. Carry the caveat `reference/criteria.md` §"Ask rules under auto
  mode" words, with its pointer, when reporting an `ask` result, and point at
  `permissions.deny` where the outcome must hold regardless.
- **`invalid-json` is not `absent`.** A malformed settings file contributes no rules to the
  inventory. Report the parse failure, not an empty scope, and do not describe a managed parse
  failure as silent non-enforcement: we treat an unparsable managed source as stopping Claude Code
  at startup, on the versions the pointer names, and an unparsable user, project, or local file as a
  reported settings error.
  - **Pointer**: for managed sources that fail to parse, fetch
    [managed settings: find entries Claude Code dropped](https://code.claude.com/docs/en/managed-settings#find-entries-claude-code-dropped)
    live; for other settings files, fetch
    [settings: fix a broken settings file](https://code.claude.com/docs/en/settings#fix-a-broken-settings-file)
    live.

## Scopes

Five: `managed`, `user`, `project`, `local` and `startdir-local`. `local` and `startdir-local` are
the two easy to get wrong; when deciding where the local file is read from, fetch
[settings: where Claude Code keeps the local file in a git repository](https://code.claude.com/docs/en/settings#where-claude-code-keeps-the-local-file-in-a-git-repository)
live.
The reader takes its own working directory as the session's primary working directory, the one input
for `project` and `local`. Run it from the directory the session started in (or last moved to with
`/cd`). Below the repository root it reads two shared files, `project settings` from its own
directory and `project toplevel` from the root, and no other. So after an in-session Bash `cd`, the
start directory's file is not read unless it is the root's: a session started in `repo/a` that ran
`cd b` gets `repo/a/b` and the root, never `repo/a`. Both files it reads feed the merge, and the set
can over-report the one not in force. Say which directory the session started in when that decides
the answer. When judging whether a `cd` still carries over, fetch
[tools reference: what persists between commands](https://code.claude.com/docs/en/tools-reference#what-persists-between-commands)
live.
`managed`
is four admin surfaces per OS, not one file, plus a `remote-cache` record for the server-managed
cache that is not folded into the effective set. `reference/criteria.md` §Scopes has the full table
and the dated record.

**The reader resolves every condition we treat as keeping the local file beside
`.claude/settings.json` instead**, and the basis line names which applied. One further case, the
Agent SDK's `resolveSettings()` helper, is stated rather than detected, because it is a helper's
behavior and not a session property. `reference/criteria.md` §"The four start-directory
conditions, and the one that is not detectable" holds the list and its pointer.

**A cloud session reads a different scope set, and the run says so.** We treat a user-scope record
in a cloud session as describing the container, not the operator. The reader detects a cloud
session by `CLAUDE_CODE_REMOTE`, the only entrypoint variable it branches on.
`reference/criteria.md` §Scopes holds both records.

## Prerequisites

- **`jq`, required for correctness.** Absent, the script stops at the entry point with
  `ERROR: jq required` and exit 2, followed by the install command for the platform when it finds
  one. Report the environment gap and that install line; do not report a clean bill.
- **`reg` (Windows) and `defaults` (macOS), required for an optional feature.** Absent, that one
  managed surface is `skipped` with a visible notice and everything else still runs.

## Next

/harness-config:draft-auto-mode-rules when the audit shows dropped rules or an autoMode block needing drafting.

## Related

- Check grant portability and auto-mode durability: /harness-config:audit-permission-grants.
- Check settings correctness outside permission plane: /harness-config:audit.
- Audit CLAUDE.md and rules: /harness-memory:audit.

## Gotchas

Failure modes that produce a confidently wrong answer, and the honest limits of what has been
verified on real hardware, are in [reference/gotchas.md](reference/gotchas.md). Read it when a result
looks wrong, when debugging a stage by hand, or before trusting a managed surface on macOS or Linux.
