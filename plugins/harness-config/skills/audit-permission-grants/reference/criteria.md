# Permission Hygiene Criteria

## Contents

- [The denominator, and the limits of the exclusion set](#the-denominator-and-the-limits-of-the-exclusion-set)
- [P1: Interpreter-wildcard / blanket allow rule [warning]](#p1-interpreter-wildcard--blanket-allow-rule-warning)
- [P2: Hardcoded absolute machine/user path [error]](#p2-hardcoded-absolute-machineuser-path-error)
- [P4: Inert substitution token in a `Bash(...)` rule [error]](#p4-inert-substitution-token-in-a-bash-rule-error)
- [P3: Plugin self-granted permissions [warning]](#p3-plugin-self-granted-permissions-warning)
- [P5: Malformed Tool(content) rule [error]](#p5-malformed-toolcontent-rule-error)
- [Related but out of scope (route elsewhere)](#related-but-out-of-scope-route-elsewhere)
- [Output format](#output-format)

Version: 1.4.0
Synced from: permission-rule-hygiene convention 1.4.0 (`0a9bae33`)

This file defines the checks the `audit-permission-grants` audit runs. The **principle, the three
anti-patterns, and the prescribed correct pattern, with official-doc citations, live in the
marketplace's permission-rule-hygiene convention** and are not restated here, published at
<https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/docs/contracts/permission-rule-hygiene/README.md>
(pinned at the commit named in **Synced from** above).
This file is the mechanical check layer: what the detector flags, at what severity, and how to read a
finding. Each check's **Recommend** line below carries the fix in the form the report needs, so a run
never depends on fetching the convention.

The deterministic spine is
`bash "<skill-dir>/scripts/permission-rule-check.sh"`. It scans
skill/command/agent frontmatter `allowed-tools` and the `permissions.allow` arrays of
`.claude/settings.json`, `.claude/settings.local.json`, and the user-global settings file, plus any
plugin `settings.json`, and emits one finding per fragile grant. The user-global file resolves as
`${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json`. The scan covers user scope because a
project-only scan would miss every grant kept there, and a user-global finding names the resolved
absolute path rather than `~/.claude/settings.json`. When deciding where prompt approvals are saved
and where the user settings file lives, fetch
[settings: find or create your settings files](https://code.claude.com/docs/en/settings#find-or-create-your-settings-files)
live. Frontmatter files under a `vendor/` path segment are skipped: they are
vendored upstream references, not loadable skills/agents/commands, so their `allowed-tools` never take
effect and a finding on them would be a false positive. Findings are advisory in the default report
mode and under `--count`, which always exit 0 however many findings they print. They are gating under
`--check`, which exits 1 on an error-tier finding (P2, P2b, P4, P5), and under `--strict`, which adds the
warning tier (P1, P3); combining the flags applies the strictest. **An environment gap exits 2 instead
of reporting a clean bill**: a missing `jq`, a missing shared pattern library, a scan root that
resolves to neither a git toplevel nor `$CLAUDE_PROJECT_DIR`, and any argument the script does not
recognize. Under a gate flag, exit 2 also covers the two results a gate must never read as a pass: a
`NOTHING TO AUDIT` run, and one that saw no gate-firing finding but could not read an input. There is no fallback to the current directory, because outside
a repository that is usually the user profile and scanning it would walk the whole home tree and still
exit 0. To scan an explicit directory, set **`$PERMISSION_HYGIENE_SCAN_ROOT`**, a sanctioned
operator lever and the documented remedy for that exit 2, not a test-only override.
`$PERMISSION_HYGIENE_FIXTURE_DIR` is an alias for it; `$PERMISSION_HYGIENE_SCAN_ROOT` wins when both
are set.

`settings.local.json` is parsed for its `permissions.allow` array only, never read or echoed wholesale
(it may hold tokens).

Findings are printed as `<severity> [<check>] <source>: <detail>`.

## The denominator, and the limits of the exclusion set

Every run ends with a **coverage block**: `allowed-tools` blocks parsed and candidate files walked,
allow rules read per settings scope (with `absent` and `NOT VALID JSON` reported distinctly, because
an unparsable rules file is skipped entirely and is the likeliest place for an unexamined grant).
An unparsable user, project, or local file is a reported settings error, and an unparsable managed
source stops startup; do not describe that managed failure as silent non-enforcement. What each
reports, and from which version, is read live, never from here (`audit-permission-state` keeps the
same record).

- **Pointer**: for managed sources that fail to parse, fetch
  [managed settings: find entries Claude Code dropped](https://code.claude.com/docs/en/managed-settings#find-entries-claude-code-dropped)
  live; for other settings files, fetch
  [settings: fix a broken settings file](https://code.claude.com/docs/en/settings#fix-a-broken-settings-file)
  live.

The coverage block also counts plugin manifests and plugin `settings.json` files parsed, paths the
walk could not open, and files an exclusion rule removed. `No fragile permission grants found.` is printed only against a non-zero
denominator with every input readable; a run that parsed nothing prints `NOTHING TO AUDIT`, and a run
that found nothing but could not open or parse an input prints `INCOMPLETE SCAN, NOT A CLEAN BILL`
with its audited and blocked counts. A run that would otherwise print the clean bill, but excluded
every frontmatter candidate as non-loadable, prints `NO FRONTMATTER AUDITED, NOT A CLEAN BILL`.
None of these may be relayed as clean.

**The exclusion set is disclosed rather than extended by path segment, and here is why.** A
blanket `vendor/` or `node_modules/` exclusion would make an `error`-tier check silently blind to
live grants under nested `.claude/skills/` paths, which we treat as live grants because Claude
Code can load them during a session (Pointer: when deciding whether a nested `.claude/skills/`
directory is loadable, fetch
[skills: load skills in monorepos and subdirectories](https://code.claude.com/docs/en/skills#discovery-from-parent-and-nested-directories)
live, with the [changelog entry](https://code.claude.com/docs/en/changelog#2-1-321) for the user
plugins directory. As of: 2026-11-11. Recheck trigger: either section changes which directories
load nested skills). The
detector instead applies a **loadability model**: only frontmatter at documented discovery paths is
audited, meaning the scan root's own `.claude/skills/<name>/SKILL.md`, nested ones below it (we treat
a nested one inside the user plugins directory, `${CLAUDE_CONFIG_DIR:-~/.claude}/plugins/`, as
non-loadable), plugin `skills/<name>/SKILL.md`, and
the parallel agents/commands paths. A plugin root is `plugins/<name>/`, or any directory at or below
the scan root that holds `.claude-plugin/plugin.json`, which covers an installed cache root
(`cache/<marketplace>/<plugin>/<version>/`) and a single-plugin repository
(<https://code.claude.com/docs/en/plugins/manifest-reference> "Standard layout", fetched 2026-11-04; recheck
when that table moves `skills/`, `agents/` or `commands/` off the plugin root). Everything else is
excluded and counted. Filtering to *installed* plugin versions needs an `installed_plugins.json`
oracle this detector does not consult.
A nested `.claude/skills/` inside a plugin root stays audited, though
[2.1.325](https://code.claude.com/docs/en/changelog#2-1-325) stopped loading one inside a plugin
passed to `--plugin-dir` from a session started above it. The tree does not record whether a root
was passed to `--plugin-dir`; that is a launch flag. Without the flag, the same directory is an
ordinary subdirectory whose nested skills do load, so the detector keeps auditing it. The cost is an
over-report on a `--plugin-dir` root, which is the safe direction for an `error`-tier check. As of
2026-11-21. Recheck trigger: the skills page section above names a `--plugin-dir` exception.
An exclusion whose count is printed cannot suppress anything silently, which is the property that
matters.

---

## P1: Interpreter-wildcard / blanket allow rule [warning]

**What**: An `allowed-tools` or `permissions.allow` entry in a class auto mode drops on entry, or a
wider form of one. The detector flags blanket Bash and PowerShell rules, wildcarded interpreters,
package-manager runner subcommands, bare package-manager wildcards (deliberately wider than the
dropped package-manager class: same anti-pattern, same fix) with their path and version forms
([changelog 2.1.327](https://code.claude.com/docs/en/changelog)), script-glob commands, a process
wrapper followed only by a wildcard, rules that start with a wildcard, wildcarded paths that start
with `$HOME` or name a Windows backslash program (not a `.\` path), and `Agent` allow rules. The
page's "some wildcarded paths" names only those two path forms, so the detector flags no others.

- **Pointer**: when deciding which allow rules auto mode drops, fetch
  [permission modes: how auto mode evaluates actions](https://code.claude.com/docs/en/permission-modes#how-auto-mode-evaluates-actions)
  live for the current list.
- **As of**: 2026-11-21
- **Recheck trigger**: that section adds, removes or narrows a dropped class.

This detector does not scan `Monitor` allow rules, and that division of labor is deliberate:
`audit-permission-state` owns the Monitor class in its auto-mode entry diff. Do not report a clean
P1 result as evidence that a repo's Monitor grants are sound.

**How to check**: run the detector. Each P1 alternative requires a wildcard, so an exact narrow rule
(`Bash(git status)`, `Bash(git diff --stat)`, `Bash(babysit_merge.sh:*)`) is not flagged, matching
the official "narrow rules carry over" behavior.

**Why**: every P1 shape is interpreter-, runner- or wildcard-led rather than the portable bare-name
pattern, and the **broad forms**, blanket rules, package-manager runners, interpreters with a
wildcarded or globbed script target (e.g. `Bash(<interpreter> "*<script>":*)`), wrapper-only and
leading wildcards, and the `$HOME` and Windows backslash wildcarded paths, are the ones auto mode drops,
after which the grant does nothing and the action falls to the classifier. A grant whose interpreter
is fixed to a script path (`Bash(bash tools/x.sh *)`, `Bash(bash .claude/hooks/*.test.sh *)`) is not
flagged: a Claude Code 2.1.335 auto-mode probe kept such rules, and rewriting them to the bare script
would stop them matching the `bash <script>` calls they grant. See convention anti-pattern 1.

**Recommend**: where the convention's bare-name-on-PATH end state is reachable (see its **Known gap**
section on step 1's plugin `bin/` delivery), expose the helper as a bare command on PATH and allow the
bare name narrowly. On platforms where plugin `bin/` is not reliably on the Bash tool's PATH, the
measured default on Windows/Git Bash today, keep the finding and prescribe the bundled-path
invocation that works now (`Bash(${CLAUDE_PLUGIN_ROOT}/bin/<helper>:*)` or `${CLAUDE_SKILL_DIR}` for a
skill's own script), plus an operator-setup note for the bare-name rule the operator can add when
delivery is stable. An `Agent` rule has no bare-PATH analog: remove or re-scope it, or run outside
auto mode.

## P2: Hardcoded absolute machine/user path [error]

The general portability doctrine for hardcoded consumer specifics is owned by
`docs/plugin-philosophy.md` § Design boundary → **Hardcoded consumer specifics**. This check is the
permission-grant detector for one slice of that doctrine only.

**What**: An entry containing a concrete user-home absolute path: `/c/Users/<name>/…` (POSIX-normalized
Windows), `/home/<name>/…`, `/Users/<name>/…`, or `C:\Users\<name>\…`.

**How to check**: run the detector. `${CLAUDE_PROJECT_DIR}/…` and `~/…` forms are not flagged, since those
genuinely expand per machine and per user. Only concrete usernames match.

**`//…` is flagged.** It is not a portable anchor like the two expanding forms: `//` is the *absolute*
anchor, so `//Users/<name>/…` resolves to a concrete user home and carries the username. It is the
canonical *spelling* of the defect P2 exists to catch, not an exception to it. Contrast `~/…`, whose
home segment is supplied per user, which is what makes it portable.

- **Pointer**: when deciding what a path prefix anchors to, fetch the pattern table in
  [permissions: read and edit](https://code.claude.com/docs/en/permissions#read-and-edit) live.
- **As of**: 2026-10-11
- **Recheck trigger**: that table changes the `//path` or `~/path` row.

**Why**: the rule names a concrete user home, so it breaks on any other machine or username, and it
breaks after a skill migrates into a plugin, since the install path changes. It also leaks a username into
version control. That portability break is the whole of the finding, and it holds for every rule class this
check fires on.

**Do not state it as "no expansion".** No such rule is documented on the permissions page, and the
blanket form is false for the file tools. Match the mechanism to the rule class:

| Rule class | What actually happens |
| --- | --- |
| `Bash(...)` | Read how it matches from [permissions: Bash](https://code.claude.com/docs/en/permissions#bash) live, and the two exceptions below. |
| `Read(...)` / `Edit(...)` | gitignore pattern syntax, which **does** resolve anchors: `~/path` from the home directory, `//path` from the filesystem root, `/path` from the settings source ([permissions](https://code.claude.com/docs/en/permissions#read-and-edit)). The page's own example: `Read(~/Documents/*.pdf)` matches `<home>/Documents/*.pdf`. |

The two exceptions on Bash rules:

1. **Token substitution in `allowed-tools`.** Some `${CLAUDE_*}` tokens are substituted in Bash rules
   in `allowed-tools`, some only in a plugin skill, and one only from a minimum Claude Code version.
   Read which tokens, where, and from which version live from
   [skills](https://code.claude.com/docs/en/skills#available-string-substitutions). A grant whose
   token that section substitutes in the grant's own context is the documented way to run a bundled
   script without a prompt, e.g. `allowed-tools: Bash(${CLAUDE_SKILL_DIR}/scripts/render.sh *)`; a
   token it does not substitute there, or below its version floor, stays a literal string, and the
   grant never matches.
2. **Leading env-assignment stripping**, which is scoped, and scoped differently for allow rules than
   for deny or ask rules. Read which variables are stripped and how each rule kind matches live from
   [permissions](https://code.claude.com/docs/en/permissions#process-wrappers). Never assume an allow rule
   matches past an assignment that section does not cover.

Full doctrine, and the source this row syncs from: the
[permission-rule-hygiene convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/permission-rule-hygiene/README.md)
anti-pattern 2.

**Recommend**: replace with a portable form: `${CLAUDE_SKILL_DIR}` for a skill's own bundled script, a
bare-name command on PATH, or for `Read`/`Edit` rules the `~/` home anchor.

### P2b: Tilde-user path in a `Bash(...)` rule [error]

**What**: A `Bash(...)` allow rule whose payload begins a path with `~username/` (not the portable
`~/` home anchor). We treat such a payload as naming one account, whatever the shell would expand.
When deciding how a Bash rule reads a tilde, fetch
[permissions: Bash](https://code.claude.com/docs/en/permissions#bash) live.

**How to check**: run the detector. `Read(~/notes.md)` and other `~/` anchors are not flagged. A URL
user-directory segment such as `Bash(curl https://example.com/~alice/index.html)` is not flagged.
Only a tilde-user path that begins a shell word inside the `Bash(...)` payload is.

**Why**: the rule names a specific account, leaks a username into version control, and breaks on other
machines. The portable fixes are the same as P2 for Bash rules: `${CLAUDE_SKILL_DIR}`, a bare-name
command on PATH, or for `Read`/`Edit` rules the `~/` home anchor.

## P4: Inert substitution token in a `Bash(...)` rule [error]

**What**: A `Bash(...)` allow rule containing a token that stays literal in *that* rule's context. Two
classes, because one of them is context-dependent:

| Token | Inert where |
| --- | --- |
| `%USERPROFILE%`, `$env:USERPROFILE` | everywhere. Bash rules match literally and neither Windows spelling is ever expanded |
| `${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}` | everywhere **except a plugin skill's `allowed-tools`**, meaning a personal or project skill, an agent, a command, or any settings file |

A grant naming the plugin-scoped pair from inside a plugin skill **resolves and is not flagged**.
The substitution has a version floor recorded in a release note; read it there rather than here.

The settings-scope half is not an inference from the plugin-skill rule: we treat a `${CLAUDE_*}`
token in a settings `permissions.allow` array as unexpanded, so a rule there is inert whatever the
surrounding checkout looks like.

- **Pointer**: when deciding where a `${CLAUDE_*}` token expands, fetch
  [plugin manifest reference: where each variable resolves](https://code.claude.com/docs/en/plugins/manifest-reference#where-each-variable-resolves)
  and [skills: available string substitutions](https://code.claude.com/docs/en/skills#available-string-substitutions)
  live; the floor for the plugin `allowed-tools` substitution is the
  [changelog](https://code.claude.com/docs/en/changelog#2-1-0) entry for 2.1.0.
- **As of**: 2026-10-11
- **Recheck trigger**: either section starts documenting expansion in a settings permission rule, or
  stops documenting it in plugin `allowed-tools`.

**How to check**: run the detector. It resolves plugin-skill context from a `.claude-plugin/plugin.json`
at the plugin root, falling back to the marketplace-monorepo `plugins/<name>/skills/<name>/SKILL.md`
layout. Each offending `Bash(...)` token is reported separately. Non-Bash rules containing similar
spellings are out of scope for this check.

**Why**: the grant looks configured but is a no-op, so operators believe a helper is pre-approved when
it is not.

**Recommend**: in a non-plugin skill's `allowed-tools`, replace with `${CLAUDE_SKILL_DIR}` for a
bundled script. In settings or other scopes, relocate the helper to a stable bare command on PATH and
allow that name narrowly. **Never recommend rewriting a plugin skill's `${CLAUDE_PLUGIN_ROOT}` grant
to `${CLAUDE_SKILL_DIR}`**: that token cannot name a script shared between a plugin's skills, so the
rewrite breaks a working grant. A plugin skill reaching a sibling skill's script needs the plugin-root
token and has no alternative spelling.

## P3: Plugin self-granted permissions [warning]

**What**: A plugin `settings.json` (a `settings.json` beside a `.claude-plugin/plugin.json`) that
declares a `permissions` block.

**How to check**: run the detector; it reports the offending plugin `settings.json`.

**Why**: we treat a self-granted permission rule as inert, so the operative rule must be added by
the operator to user settings. See convention anti-pattern 3. When deciding which keys a plugin
`settings.json` honors, fetch
[changelog 2.1.323](https://code.claude.com/docs/en/changelog#2-1-323) live, and the `settings`
section of the
[manifest reference, archived 2026-10-30](https://web.archive.org/web/20261030112732/https://code.claude.com/docs/en/plugins/manifest-reference.md)
for the keys listed before that release.

**Recommend**: remove the inert block; document an operator-setup note for the bare-name rule instead.

---

## P5: Malformed Tool(content) rule [error]

**What**: A `permissions.allow` entry with text after the closing parenthesis, such as `Bash(ls) x`.
The detector reads parentheses inside the specifier as part of it (`Edit(./Finance (2024)/**)` is
one rule) and text after the specifier as a malformed rule.

**How to check**: the detector walks each allow rule with the shared token grammar and reports a
remainder that is not another rule.

**Why**: a scan that kept only the token would call `Bash(ls) x` a narrow `Bash(ls)` grant, which
is not the rule the file holds. Pointer: when deciding a rule's shape, and how Claude Code treats a
malformed one, fetch
[permissions: permission rule syntax](https://code.claude.com/docs/en/permissions#permission-rule-syntax)
live.

**Recommend**: delete the trailing text, or rewrite the rule as one `Tool(specifier)`.

## Related but out of scope (route elsewhere)

The sibling `audit` skill owns config-**file correctness**: baseline deny/ask presence,
overly broad patterns like `Bash(git *)`, and live plugin drift. This skill
owns a different question: grant **portability and auto-mode durability**, and who adds the operative
rule. When a request is about baseline security patterns, deprecated syntax, or drift, route it to
`audit` rather than answering here.

## Output format

```text
## Permission Hygiene Report: {date}

### Summary
- Scan root: {resolved root} (resolved from {rung})
- Denominator: {N} allowed-tools block(s) from {M} candidate file(s); {R} allow rule(s) across
  {S} settings scope(s), {per-scope breakdown}; {P} plugin manifest(s)
- Not read: {W} unopenable path(s); {J} settings file(s) not valid JSON; {X} file(s) excluded
- Scopes out of this detector's reach: managed policy, enterprise, --settings file,
  pre-v2.1.211 start-directory copy (dated record: audit-permission-state/reference/criteria.md
  §Scopes)
- Consumer declarations read: {file(s), and what each changed, or "none"}
- error: X findings (P2, P2b, P4, P5)
- warning: X findings (P1, P3)
- exempted by consumer declaration: X (still listed below; never removed)

### Findings
| # | Check | Severity | Source | Finding | Recommended | Exempt? |
|---|-------|----------|--------|---------|-------------|---------|
```

The Summary's first four lines are the denominator, and they are not optional. Without them
"0 findings" carries no information: it reads identically whether the run parsed forty grants and
found them healthy or parsed none at all. A run whose denominator is zero reports `NOTHING TO AUDIT`
and does not print a clean bill. An exemption fills the last column and never empties a row.
