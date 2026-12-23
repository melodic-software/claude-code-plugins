---
description: "Move instructions to AGENTS.md with a one-line CLAUDE.md shim (plan, apply; writes operator-gated). Use when: 'migrate to AGENTS.md', 'share instructions with Codex and Cursor', 'can we drop the CLAUDE.md shims yet'. Not for sweeps (/instruction-placement:audit) or findings (/instruction-placement:realign)."
argument-hint: "[plan|apply] [path ...]"
user-invocable: true
disable-model-invocation: false
allowed-tools:
  [
    "Bash(${CLAUDE_PLUGIN_ROOT}/scripts/quote-check.sh)",
    "Bash(${CLAUDE_PLUGIN_ROOT}/skills/migrate/scripts/plan-migration.sh:*)",
    "Bash(${CLAUDE_PLUGIN_ROOT}/scripts/render-index.sh:*)",
    "Bash(${CLAUDE_PLUGIN_ROOT}/scripts/glob-tools.sh:*)",
    "Bash(${CLAUDE_PLUGIN_ROOT}/scripts/verify-load.sh:*)",
    "Read",
    "Grep",
    "Glob",
    "Edit",
    "Write",
  ]
metadata:
  workflow-stage: implement
  summary: Move a repository's instruction content to AGENTS.md behind an operator gate
---

# Migrate a repository to AGENTS.md

**Arguments.** `[plan|apply] [path ...]`. Default: plan the repository at the current root

## Purpose

One tool-agnostic instruction source per repository, small enough to load every session, readable
by Codex, Cursor and every other agent that reads `AGENTS.md`, and still reaching Claude Code in the
sessions that cannot read `AGENTS.md` directly.

`/instruction-placement:realign` executes findings a sibling audit produced, one at a time. This
one owns a different unit of work: a repository's move from `CLAUDE.md` to `AGENTS.md` as the
content home, which is a decision about a whole instruction layer rather than a list of findings.
It gates every write on the operator just as `realign` does.

**A migration run never removes a shim.** Never delete a `CLAUDE.md` shim during `plan` or `apply`,
however unnecessary it looks. Whether one can go is the operator's decision, by the rule in
[When a shim is worth keeping](#when-a-shim-is-worth-keeping).

## The target shape

- The root `CLAUDE.md` is exactly the one line `@AGENTS.md`. No heading, no comment, no other text.
- Every directory with a Claude-audience nested `AGENTS.md` has a sibling `CLAUDE.md` that is
  exactly `@AGENTS.md`.
- `AGENTS.md` carries the content. `CLAUDE.md` carries nothing but the import.
- `.cursor/`, `.codex/`, `.gemini/` and `.github/` (chezmoi source `dot_cursor/`, `dot_codex/`,
  `dot_gemini/`) belong to those tools. Their instruction files are never given a Claude shim and never merged into `AGENTS.md`.

## Where each kind of text goes

Each kind of text goes to the best current native location for it. That is the whole convention;
the three destinations below follow from it.

| Text | Destination | Why |
|---|---|---|
| Shared, relevant to **every** conversation | root `AGENTS.md` | It has to be resident, and every agent reads this file |
| Shared, relevant **sometimes** | the repository's **existing docs home**, behind a one-line pointer in `AGENTS.md` that says *when* to read it | It earns its place only at the moment it applies, and a resident copy taxes every session |
| **Claude-specific** | `.claude/rules/<topic>.md` with a `paths:` glob, or a stated always-relevant reason | Other tools never read it, and the glob is what makes the cost conditional |
| **Tool-agnostic but about one file or area** | Short: stays resident in root `AGENTS.md`. Long: the docs home, behind a pointer whose condition names the file. Scoped to one directory: a nested `AGENTS.md` | `AGENTS.md` has no path scoping, and `.claude/rules/` would hide it from the other tools that need it. Length decides between resident and pointer; a directory boundary is what makes the nested file fit |
| Another tool's | that tool's own directory, untouched | It is theirs |

The docs home is **detected, never imposed**: `plan-migration.sh` emits a `DOCSHOME` row naming the
directory the repository already keeps (`docs/`, `doc/`, `documentation/`). Use that one. Create
`docs/` only when the row says `absent`, and never relocate an existing home as part of a migration.

A pointer is not a summary. One line naming the file and the condition that should send a reader to
it ("Read `docs/release-process.md` before cutting a release") beats a paragraph restating it.

`/docs-hygiene:write-for-agents` (if enabled) owns how this text is written: invoke it via the Skill tool when
that plugin is enabled, for the root `AGENTS.md`, every new `.claude/rules/` file, and every
pointer. Where it is not enabled, write the text here and say that the write-side doctrine was
not available, rather than skipping the move.

## Check the mechanics quotes first

Every run, whatever the argument, starts with `"${CLAUDE_PLUGIN_ROOT}/scripts/quote-check.sh"`.
Read [`reference/quote-check.md`](reference/quote-check.md) before running it: what it prints and
how each result reaches the plan and the apply gate. In short: list each `drift` result at the top,
quote the deciding sentence of each record a move relies on beside that move, and label a move
relying on an `unverified` or drifted record "unverified as of `<date>`" in the plan and at the apply gate.

## Plan first

```bash
${CLAUDE_PLUGIN_ROOT}/skills/migrate/scripts/plan-migration.sh --root <repo>
```

**Always pass `--root`.** The call's working directory may not be the repository root (what carries over between calls: [Tools reference, "What persists between commands"](https://code.claude.com/docs/en/tools-reference#what-persists-between-commands)).
`--root` may point anywhere inside the repository; the script resolves to the toplevel itself.

Read-only: it has no other mode, and it accepts and ignores `--dry-run`. A kind with nothing to
report prints a
tab-separated `<KIND>` / `NONE` row, so a clean repository is visibly clean rather than
indistinguishable from a run that never happened. Its rows are the facts a migration turns on:

| Row | What it decides |
|---|---|
| `DIR` | `<path> <state> <CLAUDE.md bytes> <AGENTS.md bytes>`. The state names the work; the table below says what Apply does for each |
| `BUDGET` | `<path> <cumulative AGENTS.md bytes, root to that path> <OK\|OVER>`, against Codex's project-doc budget, which is cumulative across the files it loads rather than per file. The number and its dated record live beside `CODEX_PROJECT_DOC_BUDGET` in `scripts/plan-migration.sh`; read it there rather than restating it. `OVER` means content has to move out before the migration, not after |
| `CASE` | A filename differing only by case. Rename it: until then the repository behaves differently per developer filesystem. Pointer: [Differences between Windows and Linux case sensitivity](https://learn.microsoft.com/en-us/windows/wsl/case-sensitivity#differences-between-windows-and-linux-case-sensitivity). |
| `SUPPRESS` | A bare `~/CLAUDE.md` or `~/CLAUDE.local.md`. No repository-side change fixes it. Pointer: [When Claude Code reads AGENTS.md](https://code.claude.com/docs/en/memory#when-claude-code-reads-agents-md). |
| `PATHDET` | Code that finds a path by the existence of `CLAUDE.md`. Each one works while a `CLAUDE.md` exists and breaks when it is removed. Report them; fixing them is not this run's scope unless the operator asks. The match is **not** a list of existence-test spellings: a list misses `-e`, `Test-Path`, `os.stat`, `File.exist?` and whatever nobody thought of, and every miss reports a clean tree. Any existence-ish mention in a code file is a row, so prose in an eval file lands here too; that is the safe direction |
| `CITE` | A markdown link resolving into `CLAUDE.md`. Each is retargeted in the same PR as the content move, or the link dies |
| `MENTION` | Every other tracked occurrence of the literal `CLAUDE.md`: a YAML list entry, a comment, a path in a config, including under `.claude/`, which is where a Claude-configured repo most often enumerates its own instruction files. Neither a link nor an existence call, so it is nobody else's row. A content directory holding more than ten is rolled up to `<dir>/ <count> rows`; `.claude/` and `.github/` never are, because a leak lives in configuration. `--expand-mentions` prints them all. **A roll-up is the answer, not a deferral**: a content directory (captured prose, vendored docs) is reported by count and left alone, because every one of its mentions is the same non-finding. Triage the individually-listed rows with the operator |
| `DOCSHOME` | Where a pointer target lands |
| `ACTION` | Every `claude-code-action` pin. Each decides the CLI version CI installs, and so whether CI reads `AGENTS.md` at all |

Present the plan, with the content split you propose per file, and stop. Nothing is written until
the operator accepts.

**Dispatched runs.** Where this skill runs under a brief that already states the accepted target
shape, that brief is the acceptance, and the plan output is still returned to the dispatcher with
the work. The worker triages the `MENTION`, `CITE`, `PATHDET` and `ACTION` rows and returns that
triage in its report; anything needing a write **outside** the accepted target shape is the
dispatcher's decision, not the worker's. This changes nothing for an interactive run: there, the
operator still accepts before anything is written.

**"Nothing to split" is a valid outcome, not a failure to find work.** A small root file whose
content is all every-conversation material stays whole in the root `AGENTS.md`. Steps 2 and 3 then
produce nothing, and no `docs/` directory and no `.claude/rules/` file is created. Say that plainly
rather than manufacturing a pointer or a rule to have something to show.

Likewise, **a repository with no Claude-specific text creates no `.claude/rules/` file and never
calls `glob-tools.sh`**. That is step 3 finding nothing to do, not step 3 being skipped; report it
as a result so nobody reads the absence as an omission.

## Apply

**The shortest path per `DIR` state.** Most directories need a fraction of the full sequence, and a
step with nothing to do is a result, not an omission:

| State | What Apply does |
|---|---|
| `agents-only` | Nothing, unless [the rule below](#when-a-shim-is-worth-keeping) says a shim is needed. Then **create the shim only**: a `CLAUDE.md` containing exactly `@AGENTS.md`. Steps 1, 2, 3 and 5 are no-ops; step 6 still runs |
| `content-in-claude` | The full sequence: split the content, then create the shim where none existed |
| `both-with-content` | The full sequence, deciding per section which file it belongs in, then reduce `CLAUDE.md` to the import |
| `shim-with-comment` | **Strip the comment only.** The note moves into `AGENTS.md` or is deleted, the operator's call |
| `shim` | Nothing. Already the target shape; report it and move on |
| `shim-noncanonical` | **Rewrite `CLAUDE.md` to exactly `@AGENTS.md` only.** It is a lone import that loads the same way (`@./AGENTS.md`, CRLF lines, blank lines or whitespace around it) but is not the target shape. Nothing to move; steps 1, 2, 3 and 5 are no-ops |
| `shim-empty-target` | Nothing to move: `CLAUDE.md` is exactly `@AGENTS.md` and `AGENTS.md` is absent or empty (any other import form there is `content-in-claude`, so the full sequence rewrites it). Report it, and ask the operator whether the empty `AGENTS.md` is deliberate before writing to it. Do not run the split |
| `zero-byte` | Nothing to move. Ask the operator whether the empty files are deliberate before touching them |

The full sequence, one directory at a time, deepest last, in this order, because an interruption
between steps must leave content duplicated rather than deleted:

0. **Fix any `CASE` row first**, before anything else touches the tree. A filename differing only by
   case means the repository already behaves differently per developer, and every later step would
   be built on a file whose identity is not settled.
1. **Create or extend `AGENTS.md`** with the content that belongs there. Merge under a new heading;
   never clobber an existing file. **Moved text moves verbatim.** The hard rule below wins over any
   write-side advice: `/docs-hygiene:write-for-agents` (if enabled) governs text you are *writing new* here
   (pointer lines, a rules file's always-relevant reason, a new heading), never text you are
   relocating. Rewording moved text is a separate, later edit the operator asks for by name.
2. **Write the pointer targets** into the detected docs home, and the pointer lines into `AGENTS.md`.
3. **Write the `.claude/rules/` files.** Fetch the current rules frontmatter format at authoring
   time rather than writing it from memory: read the `memory` page's "Path-specific rules" section
   through the docs lookup. The procedure is
   `${CLAUDE_PLUGIN_ROOT}/reference/docs-lookup-procedure.md`; read it before the first fetch and
   follow it, with `<scripts>` = `${CLAUDE_PLUGIN_ROOT}/scripts` and `<session>` =
   `${CLAUDE_SESSION_ID}`. Fetch with `${CLAUDE_PLUGIN_ROOT}/scripts/fetch-docs.sh --cache` (default
   age), take the section with `docs-cache.sh` `slice`, and report the page's age with the rules.
   Neither script is in this skill's `allowed-tools`, deliberately: a standing grant would let the
   fetcher run unattended, so each call takes a permission prompt. One script runs the fetcher on a
   grant, for fixed pages only: `quote-check.sh`, for the list in
   `${CLAUDE_PLUGIN_ROOT}/context/mechanics-sources.tsv`, which it takes no argument to change.
   Validate every glob with `${CLAUDE_PLUGIN_ROOT}/scripts/glob-tools.sh` before the file is
   written; a glob matching nothing is a rule that never fires, and nothing goes red.
4. **Write the shim**: `CLAUDE.md` containing exactly `@AGENTS.md`, one line. Create it where the
   directory had none, or reduce an existing one to that
   line once its content has a home. An HTML-comment note inside a shim is content: move it into
   `AGENTS.md` or delete it with the operator's say-so.
5. **Retarget every `CITE` row** in the same change. A link into `CLAUDE.md` whose content moved is
   a dead link the moment the move lands, so it is not a follow-up.
6. **Offer the index; never write it unasked.** The generated rules index is a *Claude-only* block
   in the tool-agnostic `AGENTS.md`, and it is not free, so run `render` first, report the byte
   cost and the resulting worst-path `BUDGET` row, and write it only on the operator's acceptance:

   ```bash
   ${CLAUDE_PLUGIN_ROOT}/scripts/render-index.sh render --root <repo>
   ${CLAUDE_PLUGIN_ROOT}/scripts/render-index.sh write --file AGENTS.md --root <repo>
   ```

   It earns its cost where deferred surfaces are many and a worker would otherwise never learn they
   exist. It does not where the repository has a handful of nested files a reader meets anyway, or
   where the budget is already tight. **A repository that declines the index is not broken**:
   `check` reports `NO-BLOCK` and the `index-check` pre-commit entry stays quiet, because a repository that never
   adopted an index is not drifting from one. With nothing to index at all, `write` says
   `NO-INDEX-NEEDED` and writes nothing; do not hand-write a block in either case.
7. **Run the repository's own markdown lint**, if it has one: look where the repository declares
   its checks (its package scripts, hook config or lint config), and run what you find. A
   regenerated block or a moved heading can trip a rule on blank lines around headings, on
   duplicate headings (likely when a section lands beside a similar one) or on the trailing
   newline. **A fresh worktree may need the repository's own install step first**, whatever its
   README names. A wall of failures on a markdown-only
   diff is unprovisioned tooling until something shows otherwise: check that before reading it as
   the migration's doing, and never "fix" source you did not touch to make a linter start.
8. **Re-run the plan** and confirm the states moved the way the operator accepted.

Where a directory has a nested `AGENTS.md`, `render-index.sh wiring` says whether it needs a shim:
an `UNWIRED` row does, a `NATIVE` row does not.

**Before writing nested shims, look for a gate that classifies changed paths by directory prefix.**
A hook or CI rule keyed on `apps/`, `libs/` or `services/` reads `<dir>/CLAUDE.md` as code and
applies a code lane to it, which can trip a runtime-affecting pre-push gate. Grep the
hook and workflow configs for those prefixes, and report each as an item for the operator. **The
fix belongs to the repository's gate, through its own tests.** Teach it that an instruction file is
not code. Never bypass the gate, and never rename or relocate a shim to dodge it.

**The rows Apply does not act on, and where each goes instead.** Every one is reported, none is
silently dropped:

- `PATHDET`: listed in the PR body as code to fix before a shim is removed. This skill changes none
  of them: each keeps working while the shim exists.
- `ACTION`: listed in the PR body with the CLI version each pin installs, which the rule below reads.
- `SUPPRESS`: reported to the operator as theirs. No repository-side change reaches a bare
  `~/CLAUDE.md`.
- `BUDGET` with `OVER`: content moves out before the migration proceeds in that subtree, not after.

## Verify the load, never assume it

`verify-load.sh` drives one real `claude -p` turn with an `InstructionsLoaded` hook and prints
`VERDICT PASS|FAIL|UNKNOWN`. **`UNKNOWN` (exit 3) is a third outcome, never a pass**: rerun once,
escalate if it stays. A canary counts only against a non-empty `AGENTS.md`.

Four legs, every one run, none assumed: `verify-load.sh` per migrated surface; `render-index.sh
reachable --file AGENTS.md --root <repo>` captured **before and after**, which is the root-level
parallel of `wiring` and the whole load evidence for an `agents-only` repository (`NATIVE` before
the shim, `LOADED` after); a headless Claude canary; and a Codex canary where that CLI is
installed. The worked invocations, where the canary token goes, the Codex rollout check, and the
progressive-disclosure caveat are in
[`reference/verification.md`](reference/verification.md). Read it before running any of them.

## When a shim is worth keeping

Claude Code reads `AGENTS.md` directly, so a `CLAUDE.md` that holds only `@AGENTS.md` earns its place
in three cases. A migration leaves the shim in place; keep it afterwards, or add one to an
`agents-only` directory, only where at least one is true:

- some sessions run a CLI older than 2.1.277, CI pins (the `ACTION` rows) included;
- some sessions have the built-in `cc-plugin-agents-md` plugin disabled, or are a kind that reads
  `CLAUDE.md` files only;
- a `CLAUDE.md`, `.claude/CLAUDE.md` or `CLAUDE.local.md` with real content sits in the directory or
  above it, because Claude Code then reads that file instead of the `AGENTS.md`.

Ask the operator about the first two where the repository cannot show them. If none holds, say
the shims can go and what changes: a nested `AGENTS.md` without a shim did not load on a Write in
its directory, only on a Read; whether a directly read file fires the `InstructionsLoaded` hook depends
on the CLI version; and code in a `PATHDET` row stops finding the path. Measurements:
`${CLAUDE_PLUGIN_ROOT}/context/verified-mechanics.md`, "What a shim still changes".

- **Pointer**: for when Claude Code reads `AGENTS.md`, when that support is unavailable, and what
  removing a shim involves, see
  <https://code.claude.com/docs/en/memory#when-claude-code-reads-agents-md>,
  <https://code.claude.com/docs/en/memory#when-agents-md-support-is-unavailable> and
  <https://code.claude.com/docs/en/memory#remove-an-earlier-agents-md-workaround>.

## Boundary, the built-in `cc-plugin-agents-md` plugin

`cc-plugin-agents-md` is the built-in plugin that reads `AGENTS.md` as project instructions, under its
**Project instructions** (`instructionFiles`) option. It moves no file; this skill moves the content,
behind its per-write operator gate. Never treat the plugin's presence on one
machine as proof every session reads `AGENTS.md`. Verdict `complementary`, integration `route`.

- **Pointer**: for the plugin's settings IDs and the option's values, fetch
  [memory § Choose which instruction files load](https://code.claude.com/docs/en/memory#choose-which-instruction-files-load)
  live.

## Hard rules

- **Never delete a `CLAUDE.md` shim during a migration run.** Reducing one to its import line is
  what `apply` does. Deleting one is a separate change the operator asks for, after the rule in
  [When a shim is worth keeping](#when-a-shim-is-worth-keeping) says it can go.
- **Never create or move instruction files into `.cursor/`, `.codex/`, `.gemini/` or `.github/`.** Another
  tool's instruction file is not an unshimmed Claude surface, and no Claude shim or moved
  instruction text belongs in those trees. That is the whole rule: a CI or tooling file that merely
  *enumerates* instruction-file paths (a `DOCUMENTATION_ROOTS` list, a lint glob, a docs gate) is in
  scope for the move, because the move is what breaks it. Edit it minimally, add the new path rather
  than rewriting the gate, and show it to the operator as its own item.
- **Never rewrite content while moving it.** A relocation whose diff also improves the prose is a
  diff nobody can review.
- **Create the destination before excising the source.** An interruption then duplicates content
  rather than losing it.
- **Never report a load verified without probing it.** `UNKNOWN` is not `PASS`, and a canary against
  an empty `AGENTS.md` proves nothing.
- **Never leave the index stale.** Regenerating it is part of the move.

## Spoke paths

The `reference/` files write the plugin's root directory as `<plugin-root>`, which is
`${CLAUDE_PLUGIN_ROOT}`. Put that path in place of the placeholder before running a command or
writing it into a brief, and never pass a `${…}` token from those files to the Bash tool. Pointer:
for where each `${…}` variable resolves, see
<https://code.claude.com/docs/en/plugins/manifest-reference#where-each-variable-resolves>.

## Next

`/instruction-placement:check`. The gate that keeps every new `paths:` glob resolving and the index
in sync after the move.

## Related

- Auditing section-level instruction placement: /instruction-placement:audit.
- Writing new agent-loaded prose and pointers: /docs-hygiene:write-for-agents.
- Auditing harness memory files: /harness-memory:audit.

## Gotchas

- **The root `CLAUDE.md` is what suppresses a nested `AGENTS.md`, so both move together.** A repo
  that adds nested `AGENTS.md` files while keeping a content-bearing root `CLAUDE.md` gets files
  that review as correct and load nothing.
- **Warn about `/init` in the PR body** of a repository whose contributors run it: say what it would
  do to the moved content ([Set up a project CLAUDE.md](https://code.claude.com/docs/en/memory#set-up-a-project-claude-md)).
- **A prose shim is a finding, not a shim.** The plan converts a `CLAUDE.md` sentence asking for
  `AGENTS.md` into the one-line `@AGENTS.md` import, or drops the file where the session reads
  `AGENTS.md` natively; it never keeps the sentence beside the import. Pointer:
  [Remove an earlier AGENTS.md workaround](https://code.claude.com/docs/en/memory#remove-an-earlier-agents-md-workaround).
- **A committed symlink is not portable.** Whether a checkout writes it as a link depends on that
  checkout's git settings, so the import is the form that works everywhere.
  Pointer: when deciding whether a checkout keeps a committed symlink, fetch
  [git-config: core.symlinks](https://git-scm.com/docs/git-config#Documentation/git-config.txt-coresymlinks)
  live.
- **A `CLAUDE.local.md` one developer keeps silently turns `AGENTS.md` off for them.** It counts for
  the same check as `CLAUDE.md`, and no gate in the repository can see it. Offer a gitignored,
  unscoped `.claude/rules/<name>.local.md` for those notes instead.
- **Codex truncates past its project-doc budget**, which is one cumulative allowance across the
  files it loads, not a per-file cap (the dated record is beside `CODEX_PROJECT_DOC_BUDGET` in
  `scripts/plan-migration.sh`). A `BUDGET` row reading `OVER` means a Codex
  session in that directory is already losing instructions; fix it before the move, not after.
- **A `SUPPRESS` row is outside the repository's reach.** Nothing in a PR fixes a bare
  `~/CLAUDE.md`; report it to the operator as theirs to decide.
