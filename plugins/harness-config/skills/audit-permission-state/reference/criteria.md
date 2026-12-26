# Effective-Permission Merge Criteria

## Contents

- [Scopes](#scopes)
- [The one thing that is not a contest](#the-one-thing-that-is-not-a-contest)
- [The one thing that is](#the-one-thing-that-is)
- [`precedence_basis` vocabulary](#precedence_basis-vocabulary)
- [Whole-tool rules](#whole-tool-rules)
- [Bounds every run states](#bounds-every-run-states)
- [The auto-mode entry diff](#the-auto-mode-entry-diff)
- [The permission-plane lint](#the-permission-plane-lint)
- [The `autoMode` block lane](#the-automode-block-lane)
- [Ask rules under auto mode: carry this caveat on any `ask` finding](#ask-rules-under-auto-mode-carry-this-caveat-on-any-ask-finding)
- [Managed policy, and what it does not buy](#managed-policy-and-what-it-does-not-buy)

Version: 1.1.0

This file defines what `permission-merge.sh` may claim and which documented mechanic each claim
points at. Each rule below is our decision in our words with a
pointer to the section that documents the mechanic; read the wording there. The reader's own record
contract lives in `SKILL.md`; the per-check grant vocabulary lives in the sibling
`audit-permission-grants`. Neither is restated here.

Pointers:
[settings precedence](https://code.claude.com/docs/en/settings#settings-precedence), and
[Manage permissions](https://code.claude.com/docs/en/permissions#manage-permissions) and
[Settings precedence](https://code.claude.com/docs/en/permissions#settings-precedence) on the
permissions page.

---

## Scopes

| Scope | Why it is its own member |
| --- | --- |
| `managed` | Highest precedence. Four surfaces per OS, not one file. See below |
| `user` | `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json`. Applies in every project, so a broad rule here reaches furthest. The record below says where a prompt approval lands |
| `project` | `.claude/settings.json` in the session's primary working directory, which the reader takes as its own working directory. A session started in a subdirectory or a worktree reads that directory's file, not the repository root's. Below the root the reader also reports the root's file as the `toplevel` surface, because a Bash `cd` moves the reader and not the session and it cannot tell the two apart: one of the two may be over-reported, a start directory that is neither is not read, and the lint names the root file `project:toplevel` |
| `local` | `.claude/settings.local.json`, resolved **through worktrees to the main checkout**, so anchoring on the worktree root looks where the file is not. Four documented conditions keep it beside `settings.json` instead, and the reader resolves all four: no enclosing git repository, a repository root equal to `$HOME`, a Windows host, and a repository root, `.git` or `.claude` entry owned by another user |
| `startdir-local` | A pre-v2.1.211 copy left in the session's start directory. Not a fallback: when both exist the repository root wins on a shared key, **but permission rules from both stay in effect**, so both are live |

This table is the dated owner record for the `pre-v2.1.211` boundary. Every other site in this
plugin that names the boundary points here rather than restating it. The reader treats a
`settings.local.json` that a version before v2.1.211 left in the start directory as live beside the
root file: the root file wins any key both set, and the reader counts both files' permission rules.
It treats the Agent SDK's `resolveSettings()` helper as reading the start-directory file.

- **Pointer**: for where `settings.local.json` is read from, see
  [Where Claude Code keeps the local file in a git repository](https://code.claude.com/docs/en/settings#where-claude-code-keeps-the-local-file-in-a-git-repository).
- **As of**: 2026-09-06, Claude Code 2.1.263
- **Recheck trigger**: that section names a different version boundary or drops the start-directory
  case, or a release note names where `settings.local.json` is read from.

The reader treats the primary working directory as the one input to both project files: it reads the
shared file there and resolves the local file's repository root from there. It cannot see a session's
`/cd` or a Bash `cd`, so it names the directory it used in a note, and an audit run from somewhere
else reports that directory's file.

- **Pointer**: when deciding where the shared file is read from or where a prompt approval lands,
  fetch the same section and
  [permissions: permission system](https://code.claude.com/docs/en/permissions#permission-system)
  live.

### The four start-directory conditions, and the one that is not detectable

The four conditions in the Scopes table's `local` row are the ones the same section documents. All
four are deterministic and the reader resolves all four, naming which applied in the local-scope
basis line.

The Agent SDK helper above is **not** a fifth condition of the same kind. It is the
`resolveSettings()` helper, a standalone inspection function, not a class of running session.
Nothing observable inside a session distinguishes one that used the helper, and no documented
environment variable identifies an Agent SDK or headless run, so the reader states the limit rather
than guessing at it.

- **Pointer**: [Where Claude Code keeps the local file in a git repository](https://code.claude.com/docs/en/settings#where-claude-code-keeps-the-local-file-in-a-git-repository)
  and [Environment variables](https://code.claude.com/docs/en/env-vars).

### Cloud sessions read a different scope set

The reader treats user settings and project local settings (`~/.claude/settings.json` and
`.claude/settings.local.json`) as not read in a cloud session, and device files and MDM profiles as
staying on the operator's machine. So a user-scope record in a cloud session describes the
container's file, never the operator's, and reporting it without that framing invites the wrong
conclusion. The reader cannot tell which kind of cloud session it is in, so its note also sends the
operator to the pointer for two cases: the managed file a self-hosted runner image can carry, and
the project cloud threads that take no permission rules from a repository's shared file.

The reader detects a cloud session only by `CLAUDE_CODE_REMOTE` set to `true`, the only entrypoint
variable it branches on. `CLAUDE_CODE_ENTRYPOINT` is not documented and is never read.

- **Pointer**: [Settings in cloud sessions](https://code.claude.com/docs/en/settings#settings-in-cloud-sessions)
  and the `CLAUDE_CODE_REMOTE` row of [Environment variables](https://code.claude.com/docs/en/env-vars).
- **As of**: 2026-11-04
- **Recheck trigger**: the cloud-session scope set changes or the variable is documented
  differently.

The managed scope is four surfaces. Two are the **portable core**, read on every OS: the per-OS
`managed-settings.json` and its `managed-settings.d/` drop-in directory. Their merge order is
documented rather than guessed, so the reader implements it instead of reporting an inventory:

The reader merges drop-in files by the documented rule, never as a blanket "arrays concatenated,
objects deep-merged", and combines sources under `managedSourcesBehavior: "merge"` by the documented
key kinds. This file restates neither rule: read both from the pointers, and treat a change to
either section as a change the reader's scripts owe.

- **Pointer**: when checking or changing how the reader combines drop-in files, fetch
  [managed settings: split a file-based policy across teams](https://code.claude.com/docs/en/managed-settings#split-a-file-based-policy-across-teams)
  live; when checking how it combines sources, fetch
  [settings reference: managedSourcesBehavior](https://code.claude.com/docs/en/settings-reference#managedsourcesbehavior)
  and
  [managed settings: compose every managed source](https://code.claude.com/docs/en/managed-settings#compose-every-managed-source)
  live.

Two are **declared optional platform integrations**: the Windows policy registry keys and the macOS managed-preferences
domain. Each is read where it is native and readable; where its tool is missing the surface reports
`skipped` with a notice and every other result is unaffected.

`HKCU` is not a peer of `HKLM`. The reader treats it as lowest policy priority, used only when no
admin-level source sets a policy key (pointer: [How Claude Code combines managed sources](https://code.claude.com/docs/en/managed-settings#how-claude-code-combines-managed-sources)),
so the first key that **exists** ends the search and the rest are not consulted, except that an
`HKLM` value with no policy key passes the search on to `HKCU`. An existing key that yields nothing
readable is reported unread, never as permission to fall through.

## The one thing that is not a contest

The reader treats permission rules as merging across scopes, never overriding (pointer:
[Settings precedence](https://code.claude.com/docs/en/permissions#settings-precedence) and
[Lists merge instead of overriding](https://code.claude.com/docs/en/settings#lists-merge-instead-of-overriding)).

Every scope's rules are in effect at once. A rule text present in the **same list** at several scopes
therefore has no winner and no loser. The entries are all live and identical in outcome. Naming one
of them "the" origin would assert an override the documentation explicitly denies, so provenance for
that case is the whole contributor set.

One exception holds while upstream [#8961](https://github.com/anthropics/claude-code/issues/8961)
stays open: a `deny` entry in `settings.local.json` is not enforced. The reader still lists it, so
when reporting, treat a `deny` record whose only contributors are `local` or `startdir-local` as not
enforced, and never as beating an allow under the evaluation order below. A `deny` that also has a
contributor at another scope is enforced through that scope. `/harness-config:audit` tracks the
issue in its known-issues list; recheck when the issue closes.

`scopes=` lists contributors in the order the reader emitted them. That order is presentation only,
never a ranking.

## The one thing that is

The reader evaluates deny, then ask, then allow, and takes the first match, whatever a rule's
specificity. A deny at any scope beats an allow at any other scope, in both directions, because deny
rules from every scope are evaluated before allow rules (pointer:
[Manage permissions](https://code.claude.com/docs/en/permissions#manage-permissions) and
[Settings precedence](https://code.claude.com/docs/en/permissions#settings-precedence)).

The winner is decided by **kind**, and the mechanic is scope-independent in both directions. An
implementation that ranked scopes here would get the cross-scope case exactly backwards: `user` is
the lowest scope and its deny still wins.

## `precedence_basis` vocabulary

Every `effective` record carries exactly one token. A record without one is a defect.

| Token | Emitted when | Mechanic it cites |
| --- | --- | --- |
| `uncontested` | the rule text appears once, in one kind, at one scope | none needed, since nothing contests it |
| `merged-across-scopes` | one kind, two or more scopes | rules merge across scopes rather than override |
| `evaluation-order` | two or more kinds for the same text | deny, then ask, then allow; first match wins, from any scope |
| `evaluation-order+merged-across-scopes` | both of the above | both, in that order |

An `inert` record is an entry that is not in force. It deliberately carries no basis, because a
basis on it would read as a claim about what is in force, and instead names what displaced it:

| Field | Meaning |
| --- | --- |
| `outranked_by=<kind>` | the same rule text exists in a kind that is evaluated earlier |
| `removed_by=deny@<tool>` | a whole-tool deny took the tool out of the model context, so this rule has nothing to act on |
| `outranked_by=ask@<tool>` | a whole-tool ask prompts for every call of that tool, so this scoped allow never applies |

## Whole-tool rules

The reader classifies a rule that names a whole tool apart from a scoped rule, as below.

- **Pointer**: when deciding what a bare or scoped deny or ask does to a tool, and which tool is
  exempt, fetch [permissions: manage permissions](https://code.claude.com/docs/en/permissions#manage-permissions)
  live.
- **As of**: 2026-11-03
- **Recheck trigger**: that section changes what a whole-tool deny or ask does, or which tool it
  exempts.

The tool token is the text before the first `(`; a rule that **is** its own token names the whole
tool. That test needs no pattern matcher, so it is computed rather than caveated.

- **Under a whole-tool deny, the reader marks every other rule for that tool inert**
  (`removed_by=deny@<tool>`), whatever its kind, and reports an inert deny as moot, not weakened.
  Reporting a scoped allow as effective underneath one would claim access the session does not have.
- **`EndConversation` is exempt from that removal here**, the exception the pointer names.
- **Under a whole-tool ask, the reader marks every scoped allow for that tool**
  `outranked_by=ask@<tool>`.

Both cases print a `NOTE:` naming the tool, so the removal is announced rather than inferred from a
run of `inert` records.

## Bounds every run states

- **The command-line scope has no file.** Without `allowManagedPermissionRulesOnly`, `--settings`,
  `--allowedTools`, and `--disallowedTools` rank above local, project, and user settings, and no file
  reader can see them. The merge is the effective set the settings **files** define. With the lock
  set in managed settings, the merge drops every rule the user, project, local and `--settings`
  files carry, of all three kinds; the command-line and session rules the lock keeps are outside any
  file, so outside the merge, and which ones it keeps is the entry's to say. The merge reads the lock
  from the managed `allowManagedPermissionRulesOnly` `conf` records: a file or drop-in `false`,
  quoted or not, turns off a lock that an earlier record turned on, a registry `false` does not,
  `null` changes nothing, and any other value turns the lock on. Pointers: when deciding what the lock
  drops, fetch
  [settings reference: allowManagedPermissionRulesOnly](https://code.claude.com/docs/en/settings-reference#allowmanagedpermissionrulesonly)
  live; when deciding how a value that is not a Boolean reads, fetch
  [managed settings: keys that fail closed](https://code.claude.com/docs/en/managed-settings#keys-that-fail-closed)
  live.
- **Rules are compared by exact text, and the error direction is known.** A deny like
  `Bash(aws *)` wins over each call it covers, a call that a narrower allow like `Bash(aws s3 ls)`
  also covers included (pointer: [Manage permissions](https://code.claude.com/docs/en/permissions#manage-permissions)).
  This merge does not evaluate pattern subsumption, so a narrow allow that a broader deny blocks is
  still reported effective. It over-reports allow; it never over-reports blocking.
- **A rule containing a literal newline or carriage return is reported, never split or stripped.**
  The records are line-oriented, so such a rule cannot be represented in one. Read line by line, a
  newline would yield two records, and the CRLF line-ending strip would silently delete a carriage
  return, turning `Bash(a\rb *)` into `Bash(ab *)`: rule strings present in no settings file, flowing
  downstream as real grants. Both are reachable through an ordinary settings file, so both are named
  as unrepresentable with no rule record emitted. The
  line-ending strip stays, because `jq` emits CRLF on Windows, so the in-string case is caught
  *before* it reaches the strip rather than by weakening it.
- **A surface that could not be read bounds the result.** `skipped`, `unreadable` and `invalid-json`
  each raise a caveat naming the surface. `absent` and `not-applicable` raise none: the reader looked
  and there was nothing, which is a complete answer.
- **A deny rule is not final against a mod everywhere.** The `CAVEAT: mods:` line never presents
  deny rules as final against mods, and names the guard state from the managed records the reader
  takes through `lib/managed-scope.sh`: a present managed surface reads `seated`, unless a managed
  `prependPlugins` names no guard id, and the guard's deny-override option, as the last managed
  file sets it, is appended; a present plist says its contents are not read; a skipped, unreadable or invalid
  managed surface other than the remote cache reads `unknown`; anything else is not seated by
  managed settings, since sign-in state is not read here. Where the guard loads, what its options
  do, and which calls deny rules cover are read live. Pointer:
  [mods admin: know what happens by default](https://code.claude.com/docs/en/plugins/mods/admin#know-what-happens-by-default).

## The auto-mode entry diff

The diff reports these allow rules as dropped on entering auto mode and restored on leaving it:
blanket `Bash(*)` or `PowerShell(*)`, wildcarded interpreters such as `Bash(<interpreter>*)`, a
process wrapper followed only by a wildcard (`Bash(timeout *)`), shell rules that start with a
wildcard (`Bash(* --version)`), wildcarded paths that start with `$HOME` or name a Windows
backslash program other than a `.\` path, rules that run a package (path and version forms such as
`Bash(/usr/bin/npm run:*)` and `Bash(pnpm@9 dlx *)` included), any `Agent` allow rule, and any
`Monitor` allow rule (from v2.1.236; before that version a `Monitor` allow rule stayed in effect in
auto mode). A narrow rule such as `Bash(git status)` carries over, as does an interpreter fixed to a
script path (`Bash(bash tools/x.sh *)`), which a Claude Code 2.1.335 auto-mode probe kept.

The page lists "some wildcarded paths" and names only the `$HOME` and Windows backslash examples, so
the diff reports other path forms as kept. The package-runner path and version forms come from
[changelog 2.1.327](https://code.claude.com/docs/en/changelog), which the page does not reflect yet.

- **Pointer**: [How auto mode evaluates actions](https://code.claude.com/docs/en/permission-modes#how-auto-mode-evaluates-actions).
- **As of**: 2026-11-21
- **Recheck trigger**: a release note or that section adds, removes or narrows a dropped class.

### The precondition: which sessions enter auto mode at all

The diff applies only to a session whose starting mode resolves to `auto`. That turns on the CLI
version, how Claude Code is run, `disableAutoMode`, feature-flag fetching and the first session
after an upgrade, read at the pointer when the report is written; this file keeps no copy of that
table. Reporting the diff unconditionally hands a run that never enters auto mode a verdict for a
mode it never enters.

- **Pointer**: for which mode a session starts in, see
  [Which mode a session starts in](https://code.claude.com/docs/en/permission-modes#which-mode-a-session-starts-in)
  (correlate with [the announcement](https://claude.com/blog/auto-mode-default-in-claude-code), 2026-08-14).

Eight documented classes, and every dropped rule is reported as exactly one of them: `blanket`,
`interpreter-wildcard`, `wrapper-wildcard`, `leading-wildcard`, `path-wildcard`,
`package-manager-run`, `agent`, `monitor`. The shell-shape patterns are not
defined here: they live in `lib/permission-patterns.sh`, shared with `audit-permission-grants` check
P1, so a class change lands once. `agent` and `monitor` are whole-tool classes with no shell pattern
to share, so the diff driver tests them on the tool token instead.

- **`monitor` is carried by this skill only.** `audit-permission-grants` check P1 flags `Agent`
  allow rules through its own `scan_agent` and has no `Monitor` equivalent, so a fragile `Monitor`
  grant is reported by the entry diff and not by that check. A clean P1 run is not evidence that a
  `Monitor` allow rule survives auto mode.
- **The `monitor` verdict is version-dependent and the diff says so.** Before v2.1.236 a `Monitor`
  allow rule stayed in effect, so reporting it dropped on an older version is inverted in the
  direction that matters: it tells an operator a live grant is already suspended. The script cannot
  read the running version, so whenever it classifies a `Monitor` rule it emits a `DIFF-NOTE`
  naming the v2.1.236 bound rather than asserting the verdict unqualified. Confirm the running
  version before acting on a `monitor` verdict.

- **Only allow rules are in scope.** Deny and ask are evaluated before the classifier in every mode.
- **`autoMode.classifyAllShell` inverts the carry-over answer.** When true, the diff treats every
  Bash and PowerShell allow rule as suspended while auto mode is active, so a narrow
  `Bash(git status)` does **not** carry over. A diff that cannot see this key can be exactly wrong,
  which is why the reader inventories it as a `conf` record. Pointer: when deciding what the key
  does and from which version, fetch
  [auto mode config: route all shell commands through the classifier](https://code.claude.com/docs/en/auto-mode-config#route-all-shell-commands-through-the-classifier)
  live.
- **The key is resolved only from scopes the classifier reads**, and the reader implements that set:
  user settings, managed settings, and inline `--settings`/SDK JSON, never `.claude/settings.json` or
  `.claude/settings.local.json`. A project- or local-scope occurrence is reported as having no
  effect, never obeyed. Pointer: when checking that set, fetch
  [auto mode config: where the classifier reads configuration](https://code.claude.com/docs/en/auto-mode-config#where-the-classifier-reads-configuration)
  live. As of: 2026-10-11. Recheck trigger: that section adds or removes a scope the classifier
  reads.
- **A bare tool name is the broadest shell grant, not a surviving one.** `Bash` with no parentheses
  is strictly broader than `Bash(*)`, so it drops as `blanket`, the same treatment `Agent`'s bare
  form already had. Reporting it as kept would tell an operator their widest grant survives.
- **Three scopes set `autoMode`; this reader can open two.** Inline `--settings` and Agent SDK JSON
  have no file, and `classifyAllShell` set there **inverts every shell verdict**. Every run states
  that bound, because the merge's command-line caveat covers rules and not this key.
- **The reader treats `classifyAllShell: false` as the default**, not a type error. Only a value that
  is
  neither boolean is reported as malformed.
- **The oracle is corroboration, not the read path.** `--oracle` spawns a real session to capture the
  harness's own `Ignoring dangerous permission … (bypasses classifier)` narration. Those are
  undocumented `[DEBUG]` strings with no stability contract, so a capture that yields nothing is
  **unavailable** and the prediction stands. An empty capture is never an empty drop set. Its
  measured cost is stated at the flag rather than discovered afterwards.

  **What the oracle costs, measured.** Claude Code 2.1.225, Windows 11, by checksumming the settings
  files and taking a file-mtime census of the config directory either side of one
  `claude --debug-file <scratch> -p` run:

  | Question | Measured answer |
  | --- | --- |
  | Are settings files modified? | **No.** `settings.json` and `settings.local.json` byte-identical afterwards |
  | Is anything under the config root rewritten? | **Yes: `~/.claude.json`.** The harness's own state file; carries no `permissions` key, but it does change |
  | What new files appear? | A `projects/` entry for the working directory, a `session-env/` entry, per-session `security/` and `subagents/` state, a `backups/` entry |
  | Does a plain `-p` session emit drop lines? | **Yes: 216 of them, with no mode flag passed.** On a machine whose `defaultMode` may already have been `auto`, so this does **not** establish that drops require auto mode |

  A probe with `CLAUDE_CONFIG_DIR` pointed at a scratch directory **cannot authenticate**, because
  credentials live in the real config root, so a probe of this shape necessarily touches it. That is
  why the flag enumerates what it leaves behind rather than implying an isolation it cannot have.

  The narration `Ignoring dangerous permission <rule> from <path> (bypasses classifier)` delimits
  **neither field**, and both sides may legitimately contain the separator: a rule
  (`Bash(<interpreter> <arg> from <arg> *)`) and a directory (`notes from work`). No fixed choice of first-
  or last-separator is right for both, so the split is resolved by which candidate leaves a
  well-formed tool token on the left. A line that resolves to zero candidates or several is
  **announced as unresolvable**, never silently split, because a wrong rule name in a divergence
  verdict is worse than an admitted gap.

## The permission-plane lint

Thirteen checks over one question: the operator wrote something believing it takes effect, and it does
not. Several also emit a startup warning upstream; the added value here is reading every scope at
once, before a session, and naming the file the dead entry is in.

**The three `C2` gates never merge into one finding.** They cover different scope sets and carry
different version histories, so a merged count would let an operator fix one and believe they had
fixed all three.

| Check | Firing rule, in our words, and the pointer to its mechanic |
| --- | --- |
| `C2-autoMode` | Fires on an `autoMode` key in `.claude/settings.json` or `.claude/settings.local.json`, which the classifier does not read. Before v2.1.207 it also read local settings, so a local-scope finding says so rather than implying it never worked. Pointer: [Where the classifier reads configuration](https://code.claude.com/docs/en/auto-mode-config#where-the-classifier-reads-configuration) |
| `C2-defaultMode` | Fires on `permissions.defaultMode` `auto` or `bypassPermissions` in `.claude/settings.json` or `.claude/settings.local.json`, which we treat as ignored there (`bypassPermissions` from v2.1.257); user, `--settings` and managed settings read both, and `acceptEdits`, `plan`, `dontAsk`, `default`, and `manual` apply from any file in a terminal session. An ignored value still hides a user-scope one unless a higher-ranked settings file or `--permission-mode` sets a mode: `auto` falls to the built-in default, `bypassPermissions` to Manual, so the finding says to remove it from the named file. **Version for `auto`: unverified, so the lint states none.** No page stated a version for `auto` (checked: permission-modes, settings, settings-reference, auto-mode-config, managed-settings, changelog). **Pointer**: [`permissions.defaultMode`](https://code.claude.com/docs/en/settings-reference#permissions-defaultmode), [Common setups](https://code.claude.com/docs/en/permission-modes#common-setups), [Switch permission modes](https://code.claude.com/docs/en/permission-modes#switch-permission-modes), and the [2.1.257 changelog entry](https://code.claude.com/docs/en/changelog#2-1-257). **As of** 2026-09-29. **Recheck when** settings-reference or permission-modes changes which files honor `auto` or `bypassPermissions`, a page gives a version for `auto`, or the 2.1.257 changelog entry changes |
| `C2-planMode` | Fires on `useAutoModeDuringPlan` in `.claude/settings.json`, which we treat as not read from shared project settings. That covers `.claude/settings.json` only, so a local-settings occurrence is **not** claimed dead, since doing so would assert a restriction no page states. Pointer: [`useAutoModeDuringPlan`](https://code.claude.com/docs/en/settings-reference#useautomodeduringplan) |
| `C5-disableType` | Fires on `permissions.disableBypassPermissionsMode` or `permissions.disableAutoMode` set to anything other than the **string** `"disable"`, which is the only value we treat as a lock. Checked at both documented key paths, in every scope; it is not managed-only. Pointer: [`permissions.disableBypassPermissionsMode`](https://code.claude.com/docs/en/settings-reference#permissions-disablebypasspermissionsmode) and [`disableAutoMode`](https://code.claude.com/docs/en/settings-reference#disableautomode) |
| `C6-winPath` | Fires on a path rule whose path has a Windows drive-letter or UNC shape, since we treat Windows paths as normalized to POSIX form (`/c/...`) before matching, so the Windows spelling never matches. Pointer: [Read and Edit](https://code.claude.com/docs/en/permissions#read-and-edit). Tested on the **shape**, a drive-letter or UNC prefix, never on the backslash character. Tested on the shape because a character test fails in both directions: the doubled JSON-source spelling is decoded away by `jq -r`, so a test on it is dead in the real pipeline, and a bare backslash is ordinary in shell rules (a regex, an escape, `\n`), so a test on it turns every rule into a severity-`error` finding and drowns the single true one. A UNC path gets its own message: the drive-letter remedy is wrong advice for it |
| `C6-contentField` | Fires on a `Tool(param:value)` rule naming the tool's primary content field. The fields the lint checks, by tool: Bash and PowerShell `command`; Read, Edit, Write `file_path`; Grep, Glob `path`; NotebookEdit `notebook_path`; WebFetch `url`. We treat such a rule as ignored with a startup warning. Pointer: [Match by input parameter](https://code.claude.com/docs/en/permissions#match-by-input-parameter) |
| `C6-allowParam` | Fires on an **allow** rule in `Tool(param:value)` form, since we treat parameter matching as a deny-and-ask feature only; allow rules keep each tool's own specifier syntax. Pointer: [Match by input parameter](https://code.claude.com/docs/en/permissions#match-by-input-parameter). An operator writing one believes they narrowed a grant and has not. Fires only on parameters the page names for tools whose own syntax is a path or a command. `WebFetch(domain:host)` is the documented WebFetch form and `Bash(git:*)` is a command prefix, so neither is distinguishable from a parameter by shape and neither fires |
| `C6-uncoveredPath` | Fires on a path rule whose tool is `Write`, `NotebookEdit`, `Glob`, `Grep`, or the retired `MultiEdit`, since we treat file access as decided by `Read(path)` and `Edit(path)` rules alone; such a rule is accepted, never consulted, and warned about at startup (v2.1.210+; a `Glob` rule passed in `--allowedTools` is the stated exception). Pointer: [Read and Edit](https://code.claude.com/docs/en/permissions#read-and-edit). **As of** 2026-10-13. **Recheck when** that section stops naming `MultiEdit` or changes which tools path rules cover |
| `C6-colonStar` | Fires on a mid-pattern `:*`, as in `Bash(git:* push)`, since we treat `:*` as prefix syntax only at the end of a pattern: mid-pattern, the colon is a literal and the `*` a wildcard, so `Bash(git:* push)` matches `git:<anything> push` and none of the git commands its author meant. We saw no startup warning for such a rule in a `-p` run, so the lint reports it. **Pointer**: when the mid-pattern colon matters, fetch [Wildcard patterns](https://code.claude.com/docs/en/permissions#wildcard-patterns) live. **As of** 2026-10-10. **Recheck when** that section changes how a mid-pattern `:*` matches, or a release makes it prefix syntax. **Probe**: probed on Claude Code 2.1.296, 2026-10-10; evidence in the pull request that carries this change. The mechanic is about **command-prefix** patterns, so a documented parameter form is exempt: WebFetch's `domain:` prefix takes `*` wildcards ([WebFetch](https://code.claude.com/docs/en/permissions#webfetch)), and firing on `WebFetch(domain:*.example.com)` called a documented, working rule broken. A body that starts with `*` and holds no space, as in `PowerShell(*env:*lefthook*)`, is exempt too: it has no command prefix, so the literal colon is what it means to match. A space restores the prefix-then-words shape, so `Bash(* git:* push)` and `Bash(*foo:* rm)` still fire. **Ambiguous form:** in a deny or ask rule a mid-pattern `:*` with no space after it, as in `Bash(git:*push)`, does not fire this error; unless its tool and prefix are a known parameter, it is reported as the warning `C6-colonStarAmbiguous`, asking the author to say which they meant. It is structurally identical to the parameter form `Agent(model:*-haiku)`, so once the space is gone nothing in the rule text distinguishes them; the space was the only signal. The documented example is the space form, and the pages show no no-space mid-pattern rule anywhere. The exemption is by **grammar**, where in a deny or ask rule an `identifier:value` body is the parameter form, not by a list of parameter names: we treat parameter matching as working for any scalar parameter on any built-in tool, and an `mcp__` rule with parentheses in a settings file as a separate case this row does not judge ([Match by input parameter](https://code.claude.com/docs/en/permissions#match-by-input-parameter)), so an allowlist could only ever chase it and would flag documented forms such as `Agent(model:*-haiku)` |
| `C6-malformed` | Fires on text after a specifier's closing parenthesis, as in `Bash(ls) x`, and on an unclosed specifier. A parenthesis inside the specifier does not fire, so `Edit(./Finance (2024)/**)` is one rule. **Pointer**: when deciding which rule shapes are accepted and how trailing text is treated, fetch [permissions: permission rule syntax](https://code.claude.com/docs/en/permissions#permission-rule-syntax) live. |
| `C6-literalPath` | A Read or Edit path that is not a usable gitignore pattern, such as an unclosed `[`. As a deny or ask rule it protects only that literal path; as an allow rule it grants nothing |
| `C6-assignStar` | Fires, as a warning, on a Bash **allow** rule with a `*` in the value of a leading variable assignment, as in `Bash(PORT=* npm run dev)` or `Bash(CI=1 PORT=3* npm start)`, since Claude Code warns at startup on that shape from v2.1.323. The changelog states the warning and not what the rule then matches, so the finding claims only the warning. Silent on a deny or ask rule, on PowerShell, on an `=` after the command name (`--port=*`), on a bare variable name with no `=` (`Bash(NODE_ENV*)`), and on a trailing `:*`, which is the end-of-pattern prefix syntax and not part of the value (`Bash(NODE_ENV=production:*)`); a `*` before it still fires (`Bash(PORT=3*:*)`). **Pointer**: the [2.1.323 changelog entry](https://code.claude.com/docs/en/changelog#2-1-323). **As of** 2026-11-21. **Recheck when** that entry changes, or the [Bash wrappers](https://code.claude.com/docs/en/permissions#process-wrappers) section starts documenting how an allow rule's assignment wildcard matches |
| `C6-mcpParam` | Fires on an `mcp__` rule with parentheses that Claude Code skips when loading a settings file (v2.1.352+): a parameter rule on a whole server (`mcp__github(repo:x)`), a parameter rule on a wildcard tool pattern (`mcp__github__*(repo:x)`), or any MCP **allow** rule with parentheses. Silent on bare MCP rules without parentheses (`mcp__github`, `mcp__github__*`, `mcp__github__search`) and on single-tool MCP `deny` or `ask` parameter rules (`mcp__github__create_pull_request(repo:*-private)`). **Pointer**: [Match a parameter on an MCP tool](https://code.claude.com/docs/en/permissions#match-a-parameter-on-an-mcp-tool). **As of** 2026-12-25. **Recheck when** that section changes which MCP parameter shapes Claude Code skips |

The version boundaries and field lists a row names are the ones its script emits; before acting
on one, read it at the row's pointer.

- **Pointer**: when a lint row's version boundary or field list decides a finding, fetch the
  section that row links live.
- **As of**: 2026-10-11
- **Recheck trigger**: a linked section changes which files honor a key, which fields it names, or
  the version it states.

**`C5-disableType` is the highest-consequence check here.** A boolean is valid JSON, is accepted, and
does nothing, so the operator believes auto mode is locked out and it is not.

**False positives these checks are written to avoid**, each a legitimate documented shape:

- A **bare tool-name rule** (`deny: ["Write"]`) matches at the tool level everywhere; `C6-uncoveredPath`
  fires only on a *path* rule.
- `:*` **at the end** (`Bash(git:*)`) is the working form; only mid-pattern use matches something other than what it looks like.
- A parameter rule on a **non**-content field (`WebFetch(domain:example.com)`) is the working form.
- A POSIX-form absolute path (`//c/**/.env`) is the documented Windows spelling and must not trip
  `C6-winPath`.

**Advisory by contract: exit 0 whenever the lint ran.** Exit 2 means it could not run at all, never
"nothing found". A findings count of zero is printed as a summary line, so a clean plane is stated
rather than inferred from silence.

## The `autoMode` block lane

A different surface from the permission plane: four natural-language sections (`environment`,
`allow`, `soft_deny`, `hard_deny`) that an LLM classifier reads. Only mechanical checks live here.
Prose judgment belongs to `claude auto-mode critique`, which is surfaced rather than reimplemented.

| Check | What it means |
| --- | --- |
| `C4-defaults` | a customized section omits `"$defaults"`. The finding names how many built-in entries are gone, because "you dropped N soft_deny rules" is actionable where "missing $defaults" is not. **Pointer**: when deciding what omitting `"$defaults"` does, fetch [auto mode config: override the block and allow rules](https://code.claude.com/docs/en/auto-mode-config#override-the-block-and-allow-rules) live. |
| `C2b-contradiction` | the same label subject appears in `allow` and in a deny section |
| `C3-shadowed` | an entry whose subject is already in `hard_deny`, which cannot be overridden, so the entry can never change an outcome |
| `C5-provenance` | an entry absent from the built-in list carries an ISO date or an issue reference (`#N`, `owner/repo#N`, or an issue or pull request URL). The classifier reads entries as prose, so history belongs in git. Severity `info`: whether such text changes a verdict is unmeasured |

Comparison is by **label subject**, never by body text. The bodies are prose written for an LLM, and
no mechanical comparison of prose is defensible; a shared label across two sections is a mechanical
signal, and the finding says which two sections to reconcile rather than which one is right.

A section still carrying every built-in entry was **never customized**. The CLI expands `"$defaults"`
in its own output, so an expanded section and an omitted one differ only in what is missing. Firing on
the expanded case would report a discard that did not happen.

### The measured defensive contract

Every item below was measured on 2.1.225, not assumed. Each is a way this lane could have reported a
confident wrong answer.

- **Probe**: three consecutive `critique` runs on one unchanged config: two cut mid-sentence, one
  empty, all exit 0. `scripts/automode-block-lint.sh`'s `--critique` handling defends against them.
- **As of**: 2026-08-12
- **Recheck trigger**: a release note changes the output or exit status of `claude auto-mode
  config`, `defaults` or `critique`.

| Defect | What the reader does |
| --- | --- |
| An older CLI can emit **raw control characters inside JSON string values** of `claude auto-mode config`, which `jq` and strict `json.loads` both reject, exit status still 0. Not seen on 2.1.355 or 2.1.358 (2026-12-24) | parses non-strictly, so the output of either CLI is read |
| A section key can be missing from the output. `defaults --label <x>` left out a non-matching key; 2.1.355 and 2.1.358 print an empty list (2026-12-24) | reads a missing key as "no entries", never as an error |
| Entry labels carry a bracketed annotation **before** the colon, as in `Git Destructive [named+specifics …]: …` | splits at the first `[` when one precedes the colon, so the label is not truncated mid-annotation |
| **Exit status is never trustworthy.** `critique` returned 0 on a run producing no output at all | judges every capture by whether it yielded usable content. A run that produced nothing is `status=unavailable` with an explicit "NOT a clean bill", never success |
| A **section** can be present but not a list, as in `{"allow": "not-an-array"}` | reported `status=partial` with a note naming the section, never `read`. Returning an empty list for it would give a clean bill on a section no check could examine |
| A payload can **parse and still be the wrong shape**. A JSON array or string is valid JSON and has no sections | shape is checked before use. Exploding on the first field access would exit 0 with a traceback and no summary line, so a caller grepping `status=` would see nothing and a success exit; instead `status=unexpected-shape`, exactly one summary line, always |

`--critique` prints a cost notice before spawning, for the same reason the entry diff's oracle does:
an unpriced session spawn is the surprise an opt-in flag exists to prevent.

### Optional by declaration

`python3` is **required for an optional feature**, this lane only. Absent, the lane prints a visible
skip notice and exits 0, and every other stage of the skill is unaffected. Node is an equally capable
host and is deliberately not adopted: a second optional runtime doubles the declaration surface for
one feature.

`claude auto-mode reset` is never run. It strips the `autoMode` section from user settings.

## Ask rules under auto mode: carry this caveat on any `ask` finding

Any finding that rests on an `ask` rule prompting under auto mode carries this caveat, named, in our
words: we treat a content-scoped ask rule as checked ahead of the classifier, so an action it
matches always reaches a human prompt in auto mode and never gets a classifier approval.

Exception (from v2.1.352): where a blocked command can be allowed, auto mode blocks a recursive
delete its safety check flags even if an `ask` rule covers it, and the ask rule's prompt opens only
once a retry is allowed.

For the mechanic, read the auto mode config section the pointer names; for an ask rule matching one
subcommand of a compound command, read the permissions section. The caveat is not a claim that every
ask-rule miss is covered.

Where an upstream issue reports `permissions.ask` patterns auto-approved under auto mode (issues
**#42797** and **#83766**), this plugin follows the auto-mode config page, the source with a stated
contract. A reader acting on an `ask` finding checks both issues' current state.

**What this changes in practice:** an `ask` rule is reported here as outranking an `allow`, and as
surviving auto mode. Treat `ask` as a prompt you *expect*, not a guarantee you *rely on*, and use
`permissions.deny` where the outcome must hold. This is not a defect in the reader.

- **Pointer**: [Add a human checkpoint](https://code.claude.com/docs/en/auto-mode-config#add-a-human-checkpoint)
  and [Compound commands](https://code.claude.com/docs/en/permissions#compound-commands).

## Managed policy, and what it does not buy

The reader treats a managed permission rule as one no lower scope, command line included, can
override (pointer: [Settings precedence](https://code.claude.com/docs/en/permissions#settings-precedence)).

A managed rule cannot be removed by a lower scope. It does **not** follow that managed rules win every
contest: a deny at any scope still beats an allow at managed, because deny is evaluated first
everywhere.

### The conformance report

Two claims are both true and their interaction is what an administrator does not expect: managed
settings are the highest **scope**, and evaluation order (deny, then ask, then allow) applies **from
any scope**. So a lower-scope deny changes the outcome of a managed allow without overriding it.

| Verdict | What it rests on |
| --- | --- |
| `enforced deny` | a managed deny, which no other level can allow. The strongest thing an administrator can write |
| `enforced allow` / `enforced ask` | the managed rule is highest and nothing beneath it outranks its kind |
| `loosenable rule` | a lower scope carries an earlier-evaluated kind for the same rule text |
| `loosenable autoMode` | a managed `autoMode` block, which we treat as additive, not a policy boundary: lower scopes can add to it and can outweigh some of its entries, and auto mode has no exclusivity lock of the kind other surfaces have. How the scopes layer is read live (pointer: when grading a managed `autoMode` block, fetch [auto mode config: where the classifier reads configuration](https://code.claude.com/docs/en/auto-mode-config#where-the-classifier-reads-configuration)) |
| `enforced` / `loosenable lockout` | `disableAutoMode` is a real lock only when it carries the documented string `"disable"` |

The remedy the `autoMode` finding names is `permissions.deny` in managed settings, for an action that
must never run whatever the user or the classifier configuration says, since no lower scope can
override it (pointer: [Where the classifier reads configuration](https://code.claude.com/docs/en/auto-mode-config#where-the-classifier-reads-configuration)).

**The report prescribes nothing.** It says what the consumer's policy does and does not achieve, and
every rule string it prints came from a file it read, a property the suite asserts positively rather
than by checking that some recommendation marker is absent. It ships no security floor of its own.

**Completeness bounds every claim.** Server-managed settings are cached at
`~/.claude/remote-settings.json`. The cache is user-writable and can be stale, so `managed` in this
report means the local admin surfaces; the cache is not folded in. The failure read is the
Organization policy line in `/status`. A `skipped` or `unreadable` surface gets its own note stating
that it is not evidence no policy is deployed there. An administrator reading silence as "no policy"
is the failure this report exists to prevent. Pointer:
[Fetch and caching behavior](https://code.claude.com/docs/en/server-managed-settings#fetch-and-caching-behavior).
As of: 2026-09-28. Recheck trigger: that page moves the cache path or the `/status` failure line.
