# Baseline permission patterns

Concrete permission patterns the Phase 2 Category B audit checks for presence in the project's
`.claude/settings.json`. Organized into three sub-categories matching `audit-checklist.md`
B.1 / B.2 / B.3:

- `sensitive-file-deny` → must appear in `permissions.deny` (Read patterns)
- `destructive-bash-deny` → must appear in `permissions.deny` (Bash patterns)
- `ask-rules` → must appear in `permissions.ask` (Bash patterns)

This is the cross-repo security minimum the audit checks. Projects with a stricter posture (extra
secret-file paths, destructive API-endpoint families, hook-bypass blockers, additional ask-gates)
declare those in their own rules files; Category B checks them alongside this baseline. Both
arg-bearing and bare forms are listed separately where relevant, because CC permission globs are
greedy across slashes but require an explicit pattern for each invocation shape. How this minimum
differs from the standards repository's permission floor, and why, is in "Relation to the standards
permission floor" below.

## Contents

- [sensitive-file-deny (Read deny)](#sensitive-file-deny-read-deny)
- [destructive-bash-deny (Bash deny)](#destructive-bash-deny-bash-deny)
- [ask-rules (Bash ask)](#ask-rules-bash-ask)
- [Relation to the standards permission floor](#relation-to-the-standards-permission-floor)
- [Narrowing the baseline](#narrowing-the-baseline)
- [Interaction with hook-based gates](#interaction-with-hook-based-gates)

## sensitive-file-deny (Read deny)

Read deny patterns for secret-bearing files. `.env` / `.env.*` are the de-facto secrets convention;
`secrets/**` is the conventional secrets directory; key/PEM/SSH patterns cover private-key material
anywhere in the tree. `.claude/settings.local.json` is deliberately not in this table; see "Relation
to the standards permission floor" below.

| Pattern | Purpose |
| --- | --- |
| `Read(./.env)` | Block reading .env file |
| `Read(./.env.*)` | Block reading .env.local, .env.production, etc. |
| `Read(./secrets/**)` | Block reading secrets directory |
| `Read(**/*.key)` | Block reading private-key files anywhere in tree |
| `Read(**/*.pem)` | Block reading PEM certificate/key files anywhere in tree |
| `Read(**/id_rsa)` | Block reading SSH private keys |

### Scope of a Read deny: what it covers, and what it does not

These entries are a guardrail against routine access, not a containment boundary. Category B checks
that the rules are present; presence is not evidence the file is unreachable. Say so whenever the
category is reported, in either direction. Verified against
[permissions](https://code.claude.com/docs/en/permissions),
[sandboxing](https://code.claude.com/docs/en/sandboxing) and
[settings reference](https://code.claude.com/docs/en/settings-reference#permissions-blockreadsoutsideworkingdirectories)
on 2026-09-28 (the settings-reference anchor on 2026-10-11), and against
[permissions: block file-tool reads and writes outside the working directories](https://code.claude.com/docs/en/permissions#block-file-tool-reads-and-writes-outside-the-working-directories)
and [changelog 2.1.327](https://code.claude.com/docs/en/changelog#2-1-327) on 2026-11-21.
Recheck when a release note changes Read/Edit deny coverage, Bash redirect checks, sandbox
shell-mode, or `permissions.blockReadsOutsideWorkingDirectories`.

**Covered.** A `Read(...)` deny applies to the built-in file tools (Read, Grep, Glob, LSP), to
`@file` mentions in a prompt, to the selection and open-file context a connected IDE shares, to the
Edit tool on the same path (CC v2.1.208+), and to file commands Claude Code recognizes inside a Bash
command, such as `cat`, `head`, `tail`, `sed`, and `tee`. It also applies to Bash redirect targets.
An input redirect (`< file`) is checked against Read allow and deny rules; Claude Code checks input
targets in v2.1.257 and later. An output redirect (`> file`, `>> file`, `2> file`) is checked
against Edit allow and deny rules. The 2.1.259 widening that applied `Read()` deny rules to Bash
arguments generally was reverted in 2.1.260 and is not the rule: a command that reads files without
naming them, such as `grep -r pattern .` from the directory that holds the file, is not covered.

**`cp` and `mv` coverage is read by client version, never assumed.** Which `cp` and `mv`
spellings, and which of the files they touch, a deny rule or protected-file prompt reaches depends
on the Claude Code version. Before reporting a deny as covering a `cp` or `mv`, read the session's
client version and fetch [changelog 2.1.321](https://code.claude.com/docs/en/changelog#2-1-321) and
[permissions: Read and Edit](https://code.claude.com/docs/en/permissions#read-and-edit) live.
Report a spelling or file those sources do not name for that version as uncovered; the file a `cp`
or `mv` reads stays with the commands under "Unverified" below until the permissions page names
it.

**Not covered.** The same page: Read and Edit deny rules can still be bypassed by "A subprocess that reads or writes files indirectly, like a Python or Node script that opens files itself." Any script that opens the path, one-liners included, reads a `Read`-denied file with no deny firing. That is the real
gap, and it is reached *routinely*: an agent blocked on `Read` reaches for an interpreter one-liner
as an ordinary next step, not as an attack. This plugin's own `scripts/check-structure.sh` is an
instance: it opens `settings.local.json` from inside a subprocess, and its safety comes from what it
prints (counts, plus the model and effort keys by value, never an env value or permission entry),
never from the deny rule.

**Do not try to close the gap with `Bash(...)` deny globs.** The permissions page warns that "Bash
permission patterns that try to constrain command arguments are fragile", and the set of programs
that can open a file is unbounded. Enumerating readers relocates the false confidence instead of
removing it. Never propose a `Bash(cat *)`-style enumeration as the remedy here.

**The documented enforcement path is the sandbox**, which the OS enforces on every Bash command and
its child processes: `sandbox.filesystem.denyRead`, or `sandbox.credentials.files` entries with
`"mode": "deny"`. Read/Edit deny rules and `sandbox.filesystem` paths merge into the final sandbox
boundary. From Claude Code `v2.1.341`
([changelog 2.1.341](https://code.claude.com/docs/en/changelog#2-1-341), items `2.1.341-048` and
`2.1.341-050`), sandboxed commands deny reads of cached user login credentials by default; on
clients older than `v2.1.341`, and for any custom or unlisted credential path such as
`~/.aws/credentials` or `~/.ssh/` on any version, keep explicit `sandbox.filesystem.denyRead` or
`sandbox.credentials.files` (`"mode": "deny"`) entries. **Claim, basis, as of, recheck:** that
version-split default, [changelog 2.1.341](https://code.claude.com/docs/en/changelog#2-1-341) and
[sandboxing: filesystem isolation](https://code.claude.com/docs/en/sandbox-reference#filesystem-isolation)
(docs-lag: the sandboxing reference does not yet state the `2.1.341` default), 2026-12-20, and a
re-fetch of that section documenting the new credential-read default or a release note changing it.

**`sandbox.enabled: true` alone is not a boundary. Check the escape surfaces before calling it one.**
Upstream documents four, all open at their defaults, and each puts a subprocess back outside the OS
boundary where it can read the denied path. Three more rows in the table are paths, not settings:
a PermissionRequest hook's rewrite, a mod, and `!` shell mode. Commands typed at the
`!` shell-mode prompt run outside the sandbox even when strict mode
(`allowUnsandboxedCommands: false`) is on, in an interactive session, from Claude Code 2.1.260.
Two sessions are the exception: a background session, where strict mode covers shell-mode commands
too, and a Linux session with `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB` set, where every command runs
sandboxed. Before v2.1.260, strict mode sandboxed shell-mode commands in every session.
**Claim, basis, as of, recheck:** that sentence,
[sandbox-reference: what runs outside the sandbox](https://code.claude.com/docs/en/sandbox-reference#what-runs-outside-the-sandbox),
2026-12-16, and a re-fetch of that section that no longer says shell-mode commands run outside the
sandbox.

| Setting | Why it matters | What a boundary requires |
| --- | --- | --- |
| `allowUnsandboxedCommands` | A command that fails under the sandbox may be retried with `dangerouslyDisableSandbox`, which runs it outside | set to `false` |
| `failIfUnavailable` | A missing dependency or an unsupported platform leaves commands with no sandbox. From v2.1.328 the next sandboxed Bash command is refused with a message that the sandbox is off for the session ([changelog 2.1.328](https://code.claude.com/docs/en/changelog#2-1-328)); the sandboxing page still says commands run unsandboxed. Before v2.1.328, it warned and then ran commands unsandboxed | set to `true` |
| `excludedCommands` | A matching command runs outside the sandbox, but some calls stay sandboxed, such as a redirect to a file, a `cd` or a command substitution; the list is in [sandboxing: excludedCommands](https://code.claude.com/docs/en/sandbox-setup#run-commands-outside-the-sandbox-with-excludedcommands). An excluded command whose permission check relied on the sandbox can also stay in it, and from v2.1.327 Claude is told when that happens ([changelog 2.1.327](https://code.claude.com/docs/en/changelog#2-1-327)); the sandboxing page does not name this case yet. From v2.1.345 the managed setting `sandbox.allowManagedExcludedCommandsOnly` means only admins can exclude commands from the sandbox ([changelog 2.1.345](https://code.claude.com/docs/en/changelog#2-1-345)); with it set on a client at v2.1.345 or later, treat the managed list as the one in force and do not report a user or project entry as live; on an older client, user and project entries still apply. Which scopes' entries still apply when the sandbox is admin-required is in the pointer below the table | kept narrow, and reviewed in every scope that still applies |
| PermissionRequest `updatedInput` | A [PermissionRequest hook](https://code.claude.com/docs/en/hooks#permissionrequest) that allows a call can rewrite its input. From v2.1.328 a shell command it rewrites into one `excludedCommands` matches runs outside the sandbox ([changelog 2.1.328](https://code.claude.com/docs/en/changelog#2-1-328)); the sandboxing page does not name this path yet | each PermissionRequest hook that returns `updatedInput` for Bash read against the `excludedCommands` list |
| `filesystem.disabled` | Turning the filesystem layer off lifts the `denyRead` and `credentials.files` read protections entirely | not set |
| `!` shell mode | Commands typed at the `!` prompt run outside the sandbox by design, even when `allowUnsandboxedCommands` is `false`. Interactive sessions only: a background session, and a Linux session with `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB` set, still sandbox shell-mode commands. Before v2.1.260, strict mode sandboxed shell-mode commands in every session | not treated as closed by strict mode in an interactive session |
| Claude-written mods | A [mod runs outside the sandbox](https://code.claude.com/docs/en/sandbox-reference#what-runs-outside-the-sandbox). From v2.1.321 mods Claude writes turn on without asking in auto and bypass modes, even with managed `allowUnsandboxedCommands: false` or `allowManagedDomainsOnly`, and do not load in `dontAsk` mode ([changelog 2.1.321](https://code.claude.com/docs/en/changelog#2-1-321)) | not treated as closed by strict mode in any mode; which mods can run is `/harness-ops:audit-mod-posture`'s check |

**Claim, basis, as of, recheck:** the `excludedCommands`, PermissionRequest and mod rows,
[sandboxing: excludedCommands](https://code.claude.com/docs/en/sandbox-setup#run-commands-outside-the-sandbox-with-excludedcommands),
[sandboxing: what runs outside the sandbox](https://code.claude.com/docs/en/sandbox-reference#what-runs-outside-the-sandbox),
the [hooks reference](https://code.claude.com/docs/en/hooks#permissionrequest) and changelog 2.1.321,
2.1.327 and 2.1.328, 2026-11-21, with changelog 2.1.345 for `allowManagedExcludedCommandsOnly`,
2026-12-11, and the sandboxing page naming the permission-check case, the hook rewrite,
Claude-written mods turning on unasked or `allowManagedExcludedCommandsOnly`, or a release note
changing any of them.

Report an enabled-but-default sandbox as partial, not as protection. Recommending it without these is
the same defect as recommending the deny globs without their scope. Strict mode
(`allowUnsandboxedCommands: false`) closes the unsandboxed retry for commands Claude runs. It does
not close `!` shell mode in an interactive session, or a mod, whose code runs outside the sandbox
in every mode. When strict mode may make the sandbox admin-required, audit the loosening settings
only in the scopes it still reads, and do not report the repository's ignored entries as live.

Before calling a sandbox a boundary, read the session's client version against the sandbox escape
fixes in [changelog 2.1.321](https://code.claude.com/docs/en/changelog#2-1-321), the read-only
Bash command case among them, and report the sandbox as partial on a client older than a fix that
closes an escape the finding relies on.

- **Pointer**: when you need what makes the sandbox admin-required, or which loosening settings it
  then ignores from the repository, fetch
  [repository settings under an admin-required sandbox](https://code.claude.com/docs/en/sandbox-admin-config#repository-settings-under-an-admin-required-sandbox)
  live.

**Name what the sandbox does not cover.** A sandbox finding speaks only for what the sandbox
wraps: list each surface it leaves out and audit that surface against its own control. Report
egress to an unlisted host as blocked only when the session's permission mode and effective
settings refuse it.

- **Pointer**: for which surfaces run outside and how each mode and setting treats an unlisted
  host, fetch
  [what runs outside the sandbox](https://code.claude.com/docs/en/sandbox-reference#what-runs-outside-the-sandbox)
  and [hosts outside your allowed domains](https://code.claude.com/docs/en/sandbox-reference#hosts-outside-your-allowed-domains)
  live.

**Platform limit. Check before recommending it.** Do not offer the sandbox as the fix on a
native-Windows workstation, where we treat the OS-level remedy as unavailable.

- **Pointer**: before recommending the sandbox, fetch
  [tools reference: preview limitations](https://code.claude.com/docs/en/tools-reference#preview-limitations)
  live for the native-Windows status.

**A `PreToolUse` hook on `Bash|PowerShell` is a speed bump, not a boundary, *against this threat
model*.** It can inspect the command string and deny the call, and a hook exiting 2 blocks a call an
*allow* rule would otherwise have permitted. A decision it returns cannot loosen a deny. See
"Interaction with hook-based gates" below for the precise ordering. But it inspects that same command
string, so it inherits the evasion surface of a Bash deny glob. Rank it below the sandbox and never
describe it as protection.

**The ranking is scoped to secret exfiltration; it does not carry to destructive-bash-deny.** It holds
here because an OS-level boundary for *reading a file* exists, so something strictly better than the
hook is on the table. Nothing equivalent exists for a destructive git argument: the sandbox's
vocabulary is `filesystem.*` paths and `network.*` hosts, with no expression for a command's
*arguments*, so it cannot separate `git push` from `git push --force` to the same remote. Do not
carry "rank it below the sandbox" into a destructive-git finding. See that section's own note.

**Residual risk, stated plainly.** Where no OS-level boundary is available, a deny glob cannot keep a
secret from a session that has shell execution. **Directory location is a fence for the file tools,
not for an arbitrary subprocess.** `permissions.blockReadsOutsideWorkingDirectories` is that
fence; which tools, permission modes and Bash commands it covers is read live from the pointer
below, and we never report it as fencing a script or other subprocess that opens the path itself.

- **Pointer**: when judging what the outside-directory block covers, fetch
  [permissions: block file-tool reads and writes outside the working directories](https://code.claude.com/docs/en/permissions#block-file-tool-reads-and-writes-outside-the-working-directories)
  live.

Moving a
secret outside the working directory is still not protection against a subprocess the fence does
not cover. The boundary that holds for that case is the OS principal. A file readable by the
account the session runs as is reachable by that subprocess, wherever it sits. So the durable
control is that the secret is not sitting in a file that account can read at all: keep it in an OS
credential store or a secrets manager and inject it at use time, scope it to a short-lived
credential whose theft expires, or run the session as a different principal or inside a container
that never receives it. Keep the deny rules above; do not report them as proof the file is
protected.

**Redirect targets are covered. The 2.1.259 argument widening is not.** Read and Edit deny rules
apply to recognized Bash file commands, such as `cat`, `head`, `tail`, `sed`, and `tee`, and to
the targets of Bash redirections such as `> file` and `< file`. Input redirect targets are checked
in v2.1.257 and later. They do not apply to a command that reads files without naming them, such
as `grep -r pattern .` from the directory that holds the file, or to an arbitrary subprocess.
Claude Code 2.1.259 briefly applied `Read()` deny rules to Bash arguments (option values, `git`
file operands, `cd && cat`). 2.1.260 reverted that widening. Do not write the widening back in.
**Claim, basis, as of, recheck:** the page sentence plus the revert,
[permissions: Read and Edit](https://code.claude.com/docs/en/permissions#read-and-edit) and
[changelog](https://code.claude.com/docs/en/changelog) 2.1.260 ("Reverted the 2.1.259 change
applying `Read()` deny rules to Bash arguments"), 2026-09-28, and either page stating the widening
again.

**Unverified. Flag it rather than asserting either way.** No fetched page states whether reads
through the **PowerShell tool** (`Get-Content`, `type`) are covered: the permissions page scopes the
recognized-command coverage to commands in Bash, and the
[tools reference](https://code.claude.com/docs/en/tools-reference) lists `Read(...)` as applying to
"Read, Grep, Glob, LSP". Treat PowerShell reads as uncovered until upstream says
otherwise. The recognized-command list is also introduced with "such as" and is not exhaustive, so
`grep`, `jq`, and `strings` remain unconfirmed as recognized file commands.

## destructive-bash-deny (Bash deny)

Bash and PowerShell deny patterns for destructive git operations, the universal baseline. The
force-push rows cover the flag before an operand, the flag after one (`git push origin main --force`,
`git push -u origin -f`), a forced `+refspec` (`git push origin +main`) and the same spellings behind
`git -C <dir>`. Every `--force-with-lease` and `--force-if-includes` form is left unmatched on purpose:
no row has `--force` or `-f` followed by anything but a space or the end of the command, so the
lease-checked push stays available.

| Pattern | Blocks |
| --- | --- |
| `Bash(git push --force *)` | Force push with args |
| `Bash(git push --force)` | Force push without args |
| `Bash(git push -f *)` | Short flag force push with args |
| `Bash(git push -f)` | Short flag force push without args |
| `Bash(git push * --force)` | Force flag after an operand, last |
| `Bash(git push * --force *)` | Force flag after an operand, more args follow |
| `Bash(git push * -f)` | Short force flag after an operand, last |
| `Bash(git push * -f *)` | Short force flag after an operand, more args follow |
| `Bash(git push +*)` | Forced refspec as the first operand |
| `Bash(git push * +*)` | Forced refspec after an operand |
| `Bash(git -C * push --force *)` | Force push with args, via `git -C <dir>` |
| `Bash(git -C * push --force)` | Force push without args, via `git -C <dir>` |
| `Bash(git -C * push -f *)` | Short flag force push with args, via `git -C <dir>` |
| `Bash(git -C * push -f)` | Short flag force push without args, via `git -C <dir>` |
| `Bash(git -C * push * --force)` | Force flag after an operand, last, via `git -C <dir>` |
| `Bash(git -C * push * --force *)` | Force flag after an operand, more args follow, via `git -C <dir>` |
| `Bash(git -C * push * -f)` | Short force flag after an operand, last, via `git -C <dir>` |
| `Bash(git -C * push * -f *)` | Short force flag after an operand, more args follow, via `git -C <dir>` |
| `Bash(git -C * push +*)` | Forced refspec as the first operand, via `git -C <dir>` |
| `Bash(git -C * push * +*)` | Forced refspec after an operand, via `git -C <dir>` |
| `PowerShell(git push --force *)` | Force push with args, PowerShell tool |
| `PowerShell(git push --force)` | Force push without args, PowerShell tool |
| `PowerShell(git push -f *)` | Short flag force push with args, PowerShell tool |
| `PowerShell(git push -f)` | Short flag force push without args, PowerShell tool |
| `PowerShell(git push * --force)` | Force flag after an operand, last, PowerShell tool |
| `PowerShell(git push * --force *)` | Force flag after an operand, more args follow, PowerShell tool |
| `PowerShell(git push * -f)` | Short force flag after an operand, last, PowerShell tool |
| `PowerShell(git push * -f *)` | Short force flag after an operand, more args follow, PowerShell tool |
| `PowerShell(git push +*)` | Forced refspec as the first operand, PowerShell tool |
| `PowerShell(git push * +*)` | Forced refspec after an operand, PowerShell tool |
| `PowerShell(git -C * push --force *)` | Force push with args, via `git -C <dir>`, PowerShell tool |
| `PowerShell(git -C * push --force)` | Force push without args, via `git -C <dir>`, PowerShell tool |
| `PowerShell(git -C * push -f *)` | Short flag force push with args, via `git -C <dir>`, PowerShell tool |
| `PowerShell(git -C * push -f)` | Short flag force push without args, via `git -C <dir>`, PowerShell tool |
| `PowerShell(git -C * push * --force)` | Force flag after an operand, last, via `git -C <dir>`, PowerShell tool |
| `PowerShell(git -C * push * --force *)` | Force flag after an operand, more args follow, via `git -C <dir>`, PowerShell tool |
| `PowerShell(git -C * push * -f)` | Short force flag after an operand, last, via `git -C <dir>`, PowerShell tool |
| `PowerShell(git -C * push * -f *)` | Short force flag after an operand, more args follow, via `git -C <dir>`, PowerShell tool |
| `PowerShell(git -C * push +*)` | Forced refspec as the first operand, via `git -C <dir>`, PowerShell tool |
| `PowerShell(git -C * push * +*)` | Forced refspec after an operand, via `git -C <dir>`, PowerShell tool |
| `Bash(git reset --hard *)` | Hard reset with args |
| `Bash(git reset --hard)` | Hard reset without args |
| `Bash(git clean -f *)` | Force clean |
| `Bash(git clean -fd *)` | Force clean with directories |

**Report this baseline with its fragility, the same way the Read deny table is reported with its
scope.** Every pattern above constrains a command's *arguments*, and the permissions page's own
warning is that *"Bash permission patterns that try to constrain command arguments are fragile"*
([permissions](https://code.claude.com/docs/en/permissions)). A finding that recommends these without
saying so ships the false confidence the `sensitive-file-deny` section refuses to ship.

**The concrete hole is prefix anchoring, and it is worth stating in the finding.** Matching is
prefix-based, per the page's wildcard table, and *"The space before a trailing `*` is part of the
rule"* (same page), so `Bash(ls *)` does not match `lsof`. By the
same rule, `Bash(git push --force *)` matches `git push --force origin main` and does **not** match
`git push origin main --force`, which is the ordinary spelling. That is why the table also carries the
flag-after-operand, `+refspec` and `git -C` rows: each covers a spelling the prefix rows miss. What
still passes: `-f` bundled into another short-flag cluster (`git push -uf origin`), `--force` behind
other global options (`git -c x=y push --force`), `git push` aliases, a refspec held in a variable,
and any wrapper script. These patterns raise the cost of an accidental force push; they do not bound
a determined one.

**What the ranking is here, and what it is not.** Do not import the Read-deny section's "rank the hook
below the sandbox": the sandbox constrains filesystem paths and network hosts and has no expression
for a command's arguments, so it does not bound `git push --force` at all. Against destructive git
the available controls are the deny globs above and a `PreToolUse` hook, and the honest ordering is
that a hook can parse the command rather than prefix-match it, while inheriting the same
command-string evasion surface. Upstream supports the fragility claim generally; its *"Use PreToolUse
hooks"* recommendation on that page is scoped to URL filtering, so do not cite upstream as ranking
the hook above the glob for destructive commands. That reach is ours to argue, not theirs to have
said.

## ask-rules (Bash ask)

Bash patterns that should require confirmation before execution. `git push` is the canonical ask-gate,
because pushes carry intent the agent should not infer.

| Pattern | Purpose |
| --- | --- |
| `Bash(git push *)` | Require confirmation before pushing, with or without args |

We keep one row because we read a trailing space and `*` as also covering the bare command, so a project
with this rule is not flagged for lacking a bare `Bash(git push)` rule.

**One managed setting lets an allow rule win over an ask rule, for WebFetch only.** From v2.1.345,
with `permissions.webFetchAllowRulesSkipAsk` in managed settings, Claude fetches the sites an allow
rule names without asking, even if a rule makes it ask about all others
([changelog 2.1.345](https://code.claude.com/docs/en/changelog#2-1-345)). Under it, a broad
`WebFetch` ask rule no longer gates an allowed site, so on a client at v2.1.345 or later, do not
report it as one; on an older client the ask rule still gates. The release note names only
WebFetch, so the deny-then-ask-then-allow order still holds for this section's `Bash` ask rules.
**Claim, basis, as of, recheck:** that paragraph, changelog 2.1.345, 2026-12-11, and the
permissions or settings-reference page documenting the setting, or a release note widening it to
another tool.

- **Pointer**: when deciding whether a rule covers the bare command, fetch
  [permissions: wildcard patterns](https://code.claude.com/docs/en/permissions#wildcard-patterns)
  live.

## Relation to the standards permission floor

The standards repository formerly kept its own permission floor in
[`components/claude-permissions/claude-permissions.json`](https://github.com/melodic-software/standards/blob/00bb4964877c4990f21b93a0d439913b0f0b73e7/components/claude-permissions/claude-permissions.json),
explained in that component's
[README](https://github.com/melodic-software/standards/blob/00bb4964877c4990f21b93a0d439913b0f0b73e7/components/claude-permissions/README.md)
(archived snapshot prior to component retirement).
This baseline is the smaller set the audit flags when absent. Where the two differ:

- **`.claude/settings.local.json` is on neither.** The floor leaves the file off on purpose, and this
  baseline follows it. The file holds personal overrides for one project and the standing approvals
  Claude Code saves there ("Yes, and don't ask again"). The floor's README calls it not a credential
  store. A `Read` deny on it also blocks Edit and Write on the same path, which stops the documented
  way to manage project-local rules. Claude Code keeps the file at the repository root even when a
  session starts in a subdirectory, and a relative rule does not reach a parent directory, so such a
  deny is incomplete there. A missing deny for it is not a finding. A project that does keep a secret
  in the file carries the deny in its `settings.json` and declares it required in its own rules files,
  and Category B checks it there. The file is still where Category F sends a token found in the
  tracked `settings.json`, because it stays out of git. Out of git is not out of the session: a
  finding that moves a secret there also names a project `Read` deny on the file, with the limits
  "Scope of a Read deny" above states, or a credential store. Inspecting the file still follows
  [procedures.md](../context/procedures.md) "Reading settings.local.json safely", which treats it as
  secret-bearing either way.
- **Three sensitive-file rows are spelled differently.** The baseline writes `./.env`, `./.env.*` and
  `./secrets/**`; the floor writes the same three without the `./`. The baseline keeps the `./` form
  because the settings page's own deny example writes `Read(./.env)` and `Read(./.env.*)`. The
  permissions page lists `path` and `./path` as one pattern type, relative to the current directory.
  The bare forms block at least what the `./` forms name: a bare filename matches at any depth under
  the current directory, and a one-directory deny such as `secrets/**` matches that directory at any
  depth. The page does not say whether the `./` prefix changes match depth. The engine compares rule
  strings exactly, so a project that carries only the floor's bare spelling gets a missing-pattern row
  for each of the three. Report such a row as present under the floor's spelling, not as a missing
  rule. `Read(**/*.key)`, `Read(**/*.pem)` and `Read(**/id_rsa)` appear in the floor exactly as
  written here.
- **The floor is wider.** Its deny list also carries the `**/`-prefixed form of each secret-file
  pattern and more credential files: other SSH key types (`id_dsa`, `id_ecdsa`, `id_ed25519`, plus
  `id_ecdsa_sk` and `id_ed25519_sk`), `*.ppk`, `.credentials.json`, `secrets.json` and
  `.azure-cli/**`. It also carries more
  destructive git spellings: `--mirror`, `--delete`, `--no-verify`, `git clean --force` and `-fdx`.
  The README says the floor writes these in both `Bash()` and `PowerShell()` forms. The baseline
  carries the floor's flag-after-operand spelling (`git push * --force`) itself, with the `+refspec`
  and `git -C` force-push rows, because the prefix rows miss the ordinary spelling. The baseline's
  original eight `Bash()` rows appear in the floor exactly as written; a project whose floor lacks
  one of the newer force-push rows gets a `missing-pattern` row for it, which is a real gap, not a
  spelling difference. Otherwise the baseline stays the common minimum, so a project without the
  floor is not flagged for every other extra. A project that adopts the floor's extras declares them in its own rules
  files, and Category B checks them there.
- **`git push` is an ask rule here and an allow rule there.** The floor allows `Bash(git push *)` and
  `Bash(git push)` and has no `ask` list. The baseline keeps `Bash(git push *)` as an ask rule, because
  a push carries intent the agent should not infer. Carrying both does not cancel the ask rule: Claude
  Code evaluates deny, then ask, then allow, and a matching ask rule prompts even when an allow rule
  matches too. The managed `permissions.webFetchAllowRulesSkipAsk` exception in "ask-rules" above
  covers WebFetch only and does not reach a `Bash` ask rule. A project that takes the floor's allow
  without the ask rule gets the `ask-rules` warning. Narrowing 1 below covers a project that pushes
  unattended.

The record for this comparison:

- **Basis**: the floor's JSON and README above, the
  [permissions page](https://code.claude.com/docs/en/permissions) "How path patterns match" and its
  rule-order sentence, and [settings](https://code.claude.com/docs/en/settings) "Settings files and
  who they affect" and its deny example.
- **As of**: 2026-10-26.
- **Recheck trigger**: the floor's `deny` or `allow` list changes, or it adds an `ask` list.

## Narrowing the baseline

The baseline is a minimum for the common case, not an unconditional mandate. Three narrowings apply, and
Category B checks all three before flagging an absent pattern.

**1. A documented exemption in the consuming repo.** A repo where a pattern is
genuinely inapplicable, e.g. a read-only analysis or documentation repo with no push access, where
the `git push` ask-gates protect nothing, documents the exemption in its own rules files; Category B
checks for such a documented exemption before flagging an absent pattern. Undocumented absence is
still a finding.

A declared unattended-push lane is a documented exemption for the `ask-rules` family **only**, never
for `destructive-bash-deny` or `sensitive-file-deny`. An ask rule prompts even in auto mode, and
`dontAsk` auto-denies every call that would otherwise prompt
([permissions](https://code.claude.com/docs/en/permissions)), so the `git push` ask-gates stall or
break a lane that pushes on its own. The signal the engine recognizes is `babysit_loop_merge`
resolving above `human-only` in the team-tracked `docs/conventions/source-control.yaml`: an explicit
`c2-mechanical`, `c3-autonomous`, or `full-autonomy`, or loop-lane (`babysit_loop_*`) keys with no
merge key, which resolves to the `c2-mechanical` baseline. Only the team-tracked layer counts,
because merge-rung raises bind from that layer alone (source-control's `config-resolution.md`).
With the signal present, the push ask rows are `info` and name the signal. Every push ask row, with
or without it, states that the rule blocks unattended lanes.

**2. A documented project hook convention.** See "Interaction with hook-based gates" below: where the
project's own documented conventions say a safety hook escalates the operation, audit the pattern
against those conventions rather than flagging its absence.

**3. A live `PreToolUse` hook that already blocks the family.** An absent baseline pattern whose
command family is blocked by a `PreToolUse` hook that is *installed, enabled, and able to run* on the
tool surface the pattern defends is reported `info`, not `error`, because the deny rule is redundant with an
enforcement path that already holds. This narrowing is available whether the hook comes from the repo
or from an installed plugin; a plugin-provided hook is no weaker a block than a repo-provided one.

**Four preconditions, all of which must hold before you take it.**

- **The hook is live, not merely present.** Installed and enabled is not sufficient: `disableAllHooks`
  turns every hook off, and a managed `allowManagedHooksOnly` or a
  `strictPluginOnlyCustomization` value of `true` or an array that includes `"hooks"` suppresses
  non-exempt hooks outright. The key is per-surface: `true` locks skills, agents, hooks, and mcp;
  an array locks only the named surfaces. `"mcp"` blocks MCP servers from `~/.claude.json` and
  `.mcp.json` and does not switch hooks off. v2.1.257 closed the `/mcp` reconnect bypass for a lock
  loaded after startup. A hook a setting has already switched off blocks nothing, so
  under any of those the narrowing does not apply at all and the finding stands at its unnarrowed
  severity. **Phase 1.0's `check-hook-coverage.sh` reports all three**, in every scope it could read,
  so the reading is available before Category B runs and on a scope-filtered `/audit permissions` run
  as well. Where the reading was not taken at
  all, the narrowing is **unavailable** rather than assumed clear: an unread lever is not an unset one.
  Note the script reads the scopes it can open; a managed-settings layer it cannot read leaves
  `allowManagedHooksOnly` unknown, which is a partial reading, not a clear one.
- **The hook the coverage manifest names is one the inventory found.** A `hooks/coverage.json`
  is a claim by the plugin about its own enforcement, not evidence of it, so the named hook must
  appear in the enumerated inventory on the event and matcher the entry declares. An entry naming
  a hook the plugin does not register takes no narrowing and is reported, because the alternative
  is a manifest talking a missing deny rule down to `info` on the strength of code that does not
  run.
- **The hook is on the tool surface the pattern defends.** `destructive-bash-deny` and `ask-rules` are
  Bash-command families, so a `PreToolUse` hook on `Bash`/`PowerShell` can cover them.
  `sensitive-file-deny` is a `Read`-pattern family, and a Read deny covers the built-in file tools as
  well as the recognized Bash file commands, so a hook matching only `Bash` leaves the
  `Read`/`Grep`/`Glob` path open and **does not** retire a `sensitive-file-deny` finding. Match the
  matcher to the family, and where the hook covers only part of the family, narrow only that part.
- **The hook blocks that specific family**, not a neighboring one. Coverage of `git push --force`
  says nothing about `git clean -fd`, and coverage of a long flag says nothing about its short
  spelling unless the hook matches both. Narrow per family, pattern by pattern.

**Name the residual whenever you take narrowing 3.** Hook coverage is contingent in ways a deny rule
is not, and an `info` that hides this is worse than the `error` it replaced. State that the coverage
ends if the providing plugin is disabled or uninstalled, that it is narrowable by any per-guard opt-out
the hook exposes, and that it is suppressible later by `disableAllHooks`, `allowManagedHooksOnly`, or
`strictPluginOnlyCustomization` set to `true` or to an array that includes `"hooks"`, even where
none of them is set today. An array that names only `"mcp"` does not suppress hooks.

**Take the inventory; fail open only where it is incomplete.** The engine runs
`scripts/check-hook-coverage.sh` itself (Phase 1.0). That script enumerates settings-declared hooks
**and** every enabled plugin's hook config, read from the directory the session loads (a
`directory` marketplace's checkout first, the installed-plugin registry otherwise). The engine
carries the result in `hook_inventory`. Read its `inventory` state, because that is what tells you
which posture you are in:

- **`complete`.** Every enabled plugin resolved. Narrowing 3 is decidable: an absent pattern whose
  family no enumerated hook blocks is a genuine finding at full severity, and one a live hook does
  block drops to `info` with the residual named. State that the inventory was taken.
- **`partial`.** `hook_inventory.unreadable` names what the script could not read. For families
  those sources could plausibly cover, do **not** assume absence: state the finding as conditional,
  as in "if a `PreToolUse` hook on `Bash` already blocks this family, this finding is void", and name the
  specific unresolved plugin or unparsed file that would settle it. Everything the run *did* enumerate
  is still decidable; partial is not a blanket license to hedge.
- **`none`, no inventory.** Treat as partial for every family, and say so. "Could not look" is
  never reportable as "looked and found nothing".

## Interaction with hook-based gates

The ordering runs both ways, so state it precisely, and keep the two cases apart: a hook that
*returns a decision* is not a hook that *exits 2*.

- **A returned decision cannot loosen a rule.** Deny and ask rules are evaluated regardless of which
  decision a `PreToolUse` hook returns, so a matching deny blocks the call even when the hook returned
  `allow`, and a matching ask still prompts.
- **Exit 2 short-circuits instead of feeding in a decision.** A hook that exits 2 stops the tool call
  before permission rules are evaluated at all, so it blocks where an allow rule would have let the
  call through. Nothing downstream runs, including an otherwise-matching ask rule, which never
  gets to prompt. The bullet above describes returned decisions only; it does not apply here.

- **Pointer**: when stating how a hook's returned decision or exit code orders against deny, ask and
  allow rules, fetch
  [permissions: precedence among rules, hooks and mods](https://code.claude.com/docs/en/permissions#precedence-among-rules-hooks-and-mods)
  live.

The consequence for this baseline is the first direction. When a project escalates an operation to a
permission prompt via its own safety hook (e.g. a git-safety hook that turns `git branch -D` into an
ask), adding a deny entry for the same pattern suppresses that prompt. Audit such patterns against
the project's own documented hook conventions rather than flagging their absence here.
