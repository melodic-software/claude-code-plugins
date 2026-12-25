---
description: "Report-only permission grant audit: allowed-tools frontmatter, permissions.allow, portable auto-mode durability (dropped interpreter wildcards, machine paths, substitution tokens, inert plugin grants, guarded helper denied despite allow rule). Use when: 'why was my allowed-tools grant ignored', 'audit allow rules', 'is this permission portable'."
argument-hint: "[frontmatter|settings|plugins|all] [--unattended]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: anytime
  summary: Audit permission grants for portability and auto-mode durability
---

# Audit permission grants

**Arguments.** `[frontmatter|settings|plugins|all] [--unattended]`. default: all

## Purpose

Audit whether a repo's permission **grants** actually take effect. Answers a question the sibling
`audit` skill does not: "Are our allow-rules and `allowed-tools` grants portable across
machines and durable when the session enters auto mode, and is the operative rule in a place that can
work?"

The principle, the three anti-patterns, and the correct pattern (with official-doc citations) live in
the marketplace's **permission-rule-hygiene** convention, published at
<https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/lib/references/permission-rule-hygiene.md>.
The mechanical check definitions (P1/P2/P3, severities, detector invocation) are in
[reference/criteria.md](reference/criteria.md), which carries every recommendation this skill needs at
run time. The convention is the doctrine's owner, not a runtime dependency.

## Scope boundary (route out)

This skill owns grant portability + auto-mode durability + who adds the operative rule. It does **not**
own config-file correctness. Baseline deny/ask presence, overly broad patterns, and live plugin
drift belong to the sibling `audit` skill. When a request is about
those, route it there rather than answering here. The `audit` skill in the `harness-memory` plugin
owns the instruction layer (CLAUDE.md / a natively read AGENTS.md / rules / auto-memory).

## Arguments

Parse `$ARGUMENTS` for an optional scope filter. **It narrows which checks may produce findings,
never what the detector scans.** One full detector run happens either way, and the filter is
applied to its output:

- `frontmatter`: skill/command/agent `allowed-tools` only
- `settings`: project, local, and user-global `permissions.allow` only
- `plugins`: plugin `settings.json` self-grant (P3) only
- `all`: everything (default)

`--unattended`, anywhere in the arguments, is not a filter: the caller declares nobody is present, which changes only
the `/permissions` offer (see "Boundary" below). Take it out before reading the filter, and never
pass it to the detector.

The filter reads like a scan-scope, but a detector-side scope flag would buy nothing: the root is a
git toplevel, `$CLAUDE_PROJECT_DIR`, or an explicitly named directory, never an unbounded sweep, and
the walk takes well under a second. A second place for scope to be defined would only add drift. The
coverage block still reports the whole denominator on a filtered run, so a narrowed report never
implies a narrowed scan.

This skill is report-only. There is no `--fix`: the correct P3 remediation is inherently
operator-manual (the bare-name rule must land in user-global `~/.claude/settings.json`, which no
plugin can ship and the permission-rule-hygiene convention leaves to the operator to add; this skill
never writes it), and P1/P2 rewrites are judgment calls the operator confirms.

## Phase 1: Detect

Run the deterministic spine:

```shell
bash "${CLAUDE_PLUGIN_ROOT}/skills/audit-permission-grants/scripts/permission-rule-check.sh"
```

It scans frontmatter `allowed-tools` and settings `permissions.allow` across the consuming repo and
the user-global settings file (`${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json`), and prints one
finding per fragile grant (`<severity> [<check>] <source>: <detail>`). `--count` prints the count.
**Exit 2 is the environment-gap channel: report the gap rather than a clean bill.** It is raised by a
missing `jq` (its message names the platform's install command when it finds one), a missing
shared pattern library, a scan root that resolves to neither a git toplevel nor
`$CLAUDE_PROJECT_DIR`, and any argument the script does not recognize. An unresolvable **user**
scope is not one of them: the run records it in the coverage block, says so on stderr, and
continues.
On an unresolvable project root, say the scan did not run and
give the fix: run from inside the repository you mean to scan, pass `--root <dir>`, or set
`$PERMISSION_HYGIENE_SCAN_ROOT` explicitly. That variable is a supported operator lever, not a
test-only seam; `$PERMISSION_HYGIENE_FIXTURE_DIR` is an alias for it, and
`$PERMISSION_HYGIENE_SCAN_ROOT` wins when both are set. On exit 2, report the environment gap
above, not "no fragile permission grants found".
`settings.local.json` is parsed for its `permissions.allow` array only, never echoed wholesale.

**Search scope.** Search plugin sources with the Grep or Glob tool rooted at the installed version
directory of the plugin in question (its `installPath` in `plugins/installed_plugins.json` under the
config directory), never the whole plugin cache; search transcripts with Grep rooted at one session
directory; bound any shell walk with `timeout` below the Bash tool's own. Hand this rule to any
subagent this run starts: a recursive search of `~/.claude/plugins/cache` walks every marketplace and cached
version.

### Report the denominator, always

Every run ends with a **coverage block**. It is what makes a clean result readable. Carry its
numbers into the report:

- **A clean bill needs a non-zero denominator.** `No fragile permission grants found.` is printed
  only when the run read and examined at least one input, even if that input held no `allowed-tools`
  block or allow rule. When it examined none the detector prints `NOTHING TO AUDIT` instead. **Relay that as the outcome; never soften it
  into a clean bill.** A scan of nothing is not evidence about grants.
- **A clean bill also needs every input to have been readable.** When the run found no findings but
  failed to open or parse at least one input, it prints `INCOMPLETE SCAN, NOT A CLEAN BILL` with the
  audited and blocked counts. Relay that as the outcome too. The rule is the same one the denominator
  serves: the run cannot speak for a scope it never read, and the violation it missed may be sitting
  in the file it could not parse.
- **A clean bill needs frontmatter coverage when there was frontmatter to cover.** When a run
  with no finding and no unreadable input excluded every frontmatter candidate as non-loadable, it
  prints `NO FRONTMATTER AUDITED, NOT A CLEAN BILL` in place of the clean bill. Relay it as the outcome, and check that each plugin
  directory under the root sits at `plugins/<name>/` or holds `.claude-plugin/plugin.json`.
- **Say what was not read.** The block counts paths the walk could not open, settings files present
  but not valid JSON (whose rules were skipped entirely), and files an exclusion rule removed. Each
  of those is a hole in the denominator, and each belongs in the report next to the finding count.
- **Name the scopes this detector never opens**: managed-policy and enterprise settings, a
  `--settings` flag file, the start-directory copy. `audit-permission-state` owns the
  question of which scopes exist, and its `reference/criteria.md` §Scopes carries the dated record
  for the start-directory copy; this skill's silence about them is a boundary, not a result.

A user-global finding is reported the same as any other, but its remediation is the operator's: this
skill never writes that file. When deciding where an approval-prompt grant lands, fetch
[permissions: permission system](https://code.claude.com/docs/en/permissions#permission-system)
live; when deciding whether anything prunes it, fetch
[permissions: manage permissions](https://code.claude.com/docs/en/permissions#manage-permissions)
live.

If a scope filter was given, run the full detector and present only the matching checks. P1, P2, P2b
and P4 are all emitted by the same rule scan, which runs over frontmatter `allowed-tools` and over
settings allow rules alike, so each of those four maps to `frontmatter` or `settings` by the source
the finding names rather than by its check id. P3 maps to `plugins`.

### Gate modes

The detector is advisory by default and a gate on request:

- `--check` exits 1 when any error-tier finding fired (P2, P2b, P4, P5), and 0 when none did.
- `--strict` does the same and adds the warning tier (P1, P3).
- Under either flag a `NOTHING TO AUDIT` result exits 2 rather than 0, and so does a run that saw no
  gate-firing finding but could not read one of its inputs. A scan that could not look is never a pass.
- Combining flags applies the strictest, whatever the order. An unrecognized argument prints usage on
  stderr and exits 2 without scanning, because a one-character typo in a CI invocation would otherwise
  leave the gate exiting 0 forever on a tree full of findings.
- The default report mode and `--count` are unchanged and always exit 0, however many findings print.

**A gate flag does not make this skill a fixer.** The skill stays report-only for the reason stated
above.

## Phase 2: Report

Present findings as the severity-rated table in
[reference/criteria.md](reference/criteria.md) "Output format". For each finding, give the concrete
recommendation from its check. For P1, match the platform reality the convention records: where
plugin `bin/` is not reliably on the Bash tool's PATH (see the convention's **Known gap** section),
prescribe the bundled-path grant that works today and an operator-setup note for the bare-name rule.
Do not unconditionally tell the operator to expose a bare command on PATH when that end state is not
yet reachable on the measured platform. Add an **Operator setup** note wherever a user-global
`~/.claude/settings.json` rule is required.

### Severity guide

| Severity | Criteria |
| --- | --- |
| error | Non-portable grant that leaks a username / breaks on other machines (P2, P2b), or a substitution token that stays literal in this rule's context so the grant never matches (P4), or an allow rule with text after its closing parenthesis (P5) |
| warning | Interpreter/runner-led grant whose broad forms auto mode drops, or an inert self-grant (P1, P3) |

P4 does not flag `${CLAUDE_PLUGIN_ROOT}` or `${CLAUDE_PLUGIN_DATA}` in a **plugin skill's**
`allowed-tools`; in a `Bash(...)` rule anywhere else it does. See [reference/criteria.md](reference/criteria.md), P4. When
deciding where those variables resolve, fetch
[plugins reference: where each variable resolves](https://code.claude.com/docs/en/plugins/manifest-reference#where-each-variable-resolves)
live.

A clean scan ("No fragile permission grants found.") is a valid outcome. Report it as such, with
the denominator beside it. `NOTHING TO AUDIT` is **not** that outcome; see "Report the denominator".

## Boundary, the built-in `/permissions` command

"Fix my permission rules" can mean this audit or the dialog that edits the rules.

- **`/permissions` (built-in command)**: the person's tool for editing rules; the model does not
  invoke it. When describing what it does, fetch its row in
  [commands: all commands](https://code.claude.com/docs/en/commands#all-commands) live.
- **This skill (marketplace plugin).** Audits grants for portability and auto mode durability
  across frontmatter and every settings scope, and writes nothing.

**Native suggestions.** Resolve `native_suggestions` by walking these layers from highest to lowest and stopping at the first one that is set:

1. The `native_suggestions` key of `<home>/harness-config.local.yaml`.
2. The same key of `<home>/harness-config.yaml`.
3. `${user_config.native_suggestions}` (a literal unexpanded token means unset).
4. None set: `on`.

`<home>` is what `bash "${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-home.sh"` prints, else `docs/conventions`. If the layer you stop at holds a value other than `on` or `off`, name it and resolve `on`; never fall through to a lower layer. When the result is `off`, skip the offer below and write nothing in its place, not even a note that it was skipped or why.

**Routing.** When a finding calls for adding, removing, or rewriting a settings rule, offer it to
the person: If /permissions is available in your session (gate basis: not gated in the extraction,
though a host may lack it; records in [reference/native-surfaces.md](reference/native-surfaces.md))
and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)),
you can run it instead of or alongside editing the file by hand. A grant
in `allowed-tools` frontmatter is outside the dialog; the finding's own remedy applies there. When
the caller passes `--unattended`, omit the offer, write `Withheld suggestion (unattended): /permissions`
in the output, and do not ask; without that flag it asks.

**Mutation gate.** `/permissions` writes whichever scope the person edits. This skill never runs
it on the person's behalf.

**Availability is never assumed.** This section states what to do when the person can run
`/permissions`, never that it is present in their host. The four-part records live in
[reference/native-surfaces.md](reference/native-surfaces.md).

## Spoke paths

The `reference/` files write this skill's directory as `<skill-dir>`, which is
`${CLAUDE_SKILL_DIR}`. Put that path in place of the placeholder before running a command or writing
it into a brief, so no command depends on a `${…}` token in a file this skill reads at run time.

- **Pointer**: when deciding where a `${…}` token resolves, fetch
  <https://code.claude.com/docs/en/plugins/manifest-reference#where-each-variable-resolves> live.

## Next

- A finding needs its operative rule located across scopes:
  `/harness-config:audit-permission-state`.
- The question is config-file correctness rather than grant portability: `/harness-config:audit`.

## Consumer conventions

A consuming repo may declare, in its own `CLAUDE.md` (or the `AGENTS.md` a session reads natively,
whether in place of a `CLAUDE.md` or alongside one) / `.claude/rules/`, additional interpreter tokens
or path shapes it treats as fragile, or a documented exemption (e.g. a deliberately broad grant behind
a PreToolUse hook). Read those when present; this skill does not assume them.

**Three constraints on those declarations, because the repo being audited is the repo that writes
them.** This skill treats every grant and exemption read out of the audited tree, a checked-in
skill's own tool pre-approvals included, as input from the subject of the audit (Pointer: when
weighing a repository's own grants, fetch
[skills: pre-approve tools for a skill](https://code.claude.com/docs/en/skills#pre-approve-tools-for-a-skill)
live):

1. **Disclosure.** Every declaration the run read is named in the report, with the file it came from
   and what it changed, whether or not it altered a single finding. A declaration that was read and
   left no trace in the report is indistinguishable from one that was never read.
2. **Narrowing only in the report, never in the finding set.** A declaration may add fragile tokens
   or path shapes. It may never delete a finding. An exemption downgrades a finding's severity and
   annotates it `exempt — <declaration source>: <stated reason>`; the row stays in the table and
   stays in the counts.
3. **A suppressed report must not read like a clean one.** If every finding in a run is exempted,
   the report says so explicitly, "N finding(s), all exempted by consumer declaration", and does
   not print a clean bill.
