# Official Claude Code Guidance on CLAUDE.md

## Contents

- [Size and adherence](#size-and-adherence)
- [Context injection clarification](#context-injection-clarification)
- [The deletion test](#the-deletion-test)
- [What to include vs exclude](#what-to-include-vs-exclude)
- [Build and test commands](#build-and-test-commands)
- [@import syntax](#import-syntax)
- [claudeMdExcludes setting](#claudemdexcludes-setting)
- [Skills vs CLAUDE.md](#skills-vs-claudemd)
- [Hooks vs CLAUDE.md](#hooks-vs-claudemd)
- [InstructionsLoaded hook](#instructionsloaded-hook)
- [Specificity](#specificity)
- [Consistency](#consistency)
- [Rules files](#rules-files)
- [Auto-memory limits](#auto-memory-limits)
- [Auto-memory storage](#auto-memory-storage)
- [Subagent persistent memory](#subagent-persistent-memory)
- [HTML comments](#html-comments)
- [Boris Cherny (CC creator)](#boris-cherny-cc-creator)
- [Style enforcement](#style-enforcement)
- [Compaction by steering method](#compaction-by-steering-method)
- [No official scoring rubric](#no-official-scoring-rubric)

Each section states what this audit does, in our words, and points at the section of the official
page that covers the topic. Read the page there for its wording; this file stores none of it.

Refresh this file from current official docs via the skill's `update` action.

---

## Size and adherence

We flag a CLAUDE.md over 200 lines as an adherence risk, and treat a rule the model keeps ignoring
as a sign the file is too long. A third-party guide sets its own, looser line count; we use the
official target.

- **Pointer**: [Write effective instructions](https://code.claude.com/docs/en/memory#write-effective-instructions),
  [My CLAUDE.md is too large](https://code.claude.com/docs/en/memory#my-claude-md-is-too-large),
  [Keep CLAUDE.md short](https://code.claude.com/docs/en/best-practices#keep-claude-md-short);
  third-party: [humanlayer.dev, writing a good CLAUDE.md](https://humanlayer.dev/blog/writing-a-good-claude-md).

## Context injection clarification

We treat CLAUDE.md content as context the model reads, not enforced configuration and not part of
the system prompt, so a finding never promises strict compliance. Where an instruction must sit at
the system-prompt level, we point to `--append-system-prompt`.

- **Pointer**: [Troubleshoot memory issues](https://code.claude.com/docs/en/memory#troubleshoot-memory-issues),
  the "Claude isn't following my CLAUDE.md" entry.

## The deletion test

For each line, the audit asks whether removing it would make Claude make mistakes; a line that
fails the test is a cut candidate.

- **Pointer**: [Keep CLAUDE.md short](https://code.claude.com/docs/en/best-practices#keep-claude-md-short).

## What to include vs exclude

The audit keeps in CLAUDE.md what Claude cannot infer and that holds every session, and flags as
removal candidates what Claude can infer from the code or that changes often:

| Keep | Flag |
|---------|---------|
| Shell commands for this repo that the model would not work out | Facts the model can read off the code |
| Style choices that depart from the language's defaults | A language's ordinary conventions |
| How this repo runs its tests, and with which runner | Full API reference (link to it) |
| This repo's branch, commit and pull request habits | Facts that go stale quickly |
| Design decisions this project made | Tutorials and long background |
| Setup quirks of the dev environment, such as env vars it needs | A file-by-file tour of the codebase |
| Traps and surprising behavior | Advice any engineer already follows |

- **Pointer**: the include list, and its test of what Claude cannot work out from the code, in
  [Keep CLAUDE.md short](https://code.claude.com/docs/en/best-practices#keep-claude-md-short).

## Build and test commands

We expect a project CLAUDE.md to carry the build and test commands, because they lead the list of
what project memory is for and `/init` generates them. A project CLAUDE.md that omits them leaves
those commands to be discovered per session rather than read. Backs C9.

- **Pointer**: [Set up a project CLAUDE.md](https://code.claude.com/docs/en/memory#set-up-a-project-claude-md).

## @import syntax

The audit treats `@path/to/import` content as loaded at launch with the file that imports it, so an
import never saves context. It resolves and follows imports the way the page describes (path
resolution, recursion depth, approval of an external import). The scripts' import walker
(`scripts/lib/imports.sh`) resolves a path against the importing file, stops at four hops, and
skips fenced code and code spans. A backslash keeps a space inside a path, a bare space ends it,
and a quoted path is not an import. The four-hop bound is written twice, in `il_walk` and in
`il_reaches`; change both together.

- **Pointer**: [Import additional files](https://code.claude.com/docs/en/memory#import-additional-files).
- **As of**: 2026-11-04
- **Recheck trigger**: that section changes path resolution, the recursion depth, what import
  parsing skips, or how spaces or quotes in a path are read.

## claudeMdExcludes setting

In a large monorepo, the audit recommends `claudeMdExcludes` to skip ancestor CLAUDE.md files that
do not apply:

```json
{
  "claudeMdExcludes": [
    "**/monorepo/CLAUDE.md",
    "<absolute-path>/other-team/.claude/rules/**"
  ]
}
```

The audit reads the patterns from every settings layer as one combined list. What a pattern
matches, which layers may set it and which files it cannot exclude are read at the pointer.

- **Pointer**: [Exclude specific CLAUDE.md files](https://code.claude.com/docs/en/memory#exclude-specific-claude-md-files).

## Skills vs CLAUDE.md

The audit recommends moving domain knowledge or workflows needed only sometimes out of CLAUDE.md
and unscoped rules into a skill, which loads on demand.

- **Pointer**: [Put team procedures in skills](https://code.claude.com/docs/en/best-practices#put-team-procedures-in-skills),
  [Set up rules](https://code.claude.com/docs/en/memory#set-up-rules).

## Hooks vs CLAUDE.md

The audit recommends a check, not a CLAUDE.md line, for anything that must happen every time: a
CLAUDE.md line is advisory and a hook is deterministic. C8 item 3 in
[criteria.md](criteria.md) picks the mechanism.

- **Pointer**: [Enforce steps with hooks](https://code.claude.com/docs/en/best-practices#enforce-steps-with-hooks).

## InstructionsLoaded hook

To debug which instruction files load, when and why (path-scoped rules, lazy-loaded subdirectory
files), the audit points to the `InstructionsLoaded` hook, for debugging only.

- **Pointer**: [`InstructionsLoaded`](https://code.claude.com/docs/en/hooks#instructionsloaded) and
  [Troubleshoot memory issues](https://code.claude.com/docs/en/memory#troubleshoot-memory-issues).

## Specificity

The audit flags an instruction too vague to verify (format code properly, test your changes, keep
files organized) and proposes a concrete one: an indentation width, a named test command, a named
directory.

- **Pointer**: [Write effective instructions](https://code.claude.com/docs/en/memory#write-effective-instructions).

## Consistency

The audit flags two instructions that contradict each other across CLAUDE.md files, nested
CLAUDE.md files and `.claude/rules/`, since the model may pick either.

- **Pointer**: [Write effective instructions](https://code.claude.com/docs/en/memory#write-effective-instructions)
  and [Audit your instruction files](https://code.claude.com/docs/en/memory#audit-your-instruction-files).

## Rules files

The audit treats `.claude/rules/` as the place for modular instructions, and a path-scoped rule as
loading once Claude reads or writes a file its globs match. It accepts a symlinked rule shared
across projects and a user-level rule as rules files, and reads a path-scoped rule's globs from its
`paths:` frontmatter. Where user-level rules sit and their load order relative to project rules are
read at the pointer.

- **Pointer**: [Organize rules with `.claude/rules/`](https://code.claude.com/docs/en/memory#organize-rules-with-claude/rules/),
  [Set up rules](https://code.claude.com/docs/en/memory#set-up-rules),
  [Path-specific rules](https://code.claude.com/docs/en/memory#path-specific-rules),
  [Share rules across projects with symlinks](https://code.claude.com/docs/en/memory#share-rules-across-projects-with-symlinks),
  [User-level rules](https://code.claude.com/docs/en/memory#user-level-rules).

**Path scoping status (verified working 2026-07-24 on Claude Code 2.1.219):** Path scoping defers as
documented. The audit treats a path-scoped rule as absent at session start and loaded once Claude
reads or writes a matching file, and prices a move into one on that basis; which tools and Bash
commands count is read live, not restated here. A first-party repro on 2.1.219 with
`paths: ["**/*.tsx"]` found the rule absent at session start, present after reading a matching
`.tsx` file, and absent again after reading a non-matching one: deferral works in both directions.
Probe: the repro recorded in the description of pull request #1393
(`gh pr view 1393 --repo melodic-software/claude-code-plugins`).
No changelog entry or maintainer comment pins the version where this began working, so do not claim
a version floor. Recheck trigger: a Claude Code release note or memory-doc change touching rule
loading, or any session in which a path-scoped rule is present at session start.

- **Pointer**: when a finding depends on what loads a path-scoped rule or a nested CLAUDE.md, fetch
  [Path-specific rules](https://code.claude.com/docs/en/memory#path-specific-rules) and
  [How CLAUDE.md files load](https://code.claude.com/docs/en/memory#how-claude-md-files-load) live.

Caveats that do survive, each verified:

- An `@import` **inside** a path-scoped rule defeats the scoping: the imported content inlines at
  session start whether or not a matching file is ever read, since imports load at launch (pointer:
  [Import additional files](https://code.claude.com/docs/en/memory#import-additional-files)).
- Path-scoped content is not inherited by a subagent, and is invisible to teammates and
  skill-forked contexts. Issue #32906 covers this and is closed as not planned, so it is accepted
  behavior rather than a pending fix. Pointer: `gh api repos/anthropics/claude-code/issues/32906`,
  which returns `state: closed` and `state_reason: not_planned`. As of: 2026-09-06, Claude Code
  2.1.263. Recheck trigger: that issue reopens or closes as completed, or the memory page's
  subagent section changes.
- Non-inheritance is not unreachability: a subagent does receive a path-scoped rule once it reads
  a covered path itself. On Claude Code 2.1.268 a non-fork subagent inherits none of its parent's
  on-demand instruction surfaces, and receives a path-scoped `.claude/rules/` file, or a nested
  `CLAUDE.md` and the `AGENTS.md` its shim imports, when it reads a path that surface covers; the
  glob is matched against the requested path, so even a read that finds no file fires it.
  Pointer: our probe run inside a dispatched general-purpose subagent on the harness
  `claude --version` reports as `2.1.268 (Claude Code)`, observing the `Contents of <path>:` block
  appended to `Read` tool results. As of: 2026-09-13. Recheck trigger: the consuming repository's
  Claude Code minor version moves past 2.1.268, a release note names subagent context inheritance,
  memory loading, or path-scoped rule triggering, or a read of a covered path inside a subagent
  injects nothing.
- A session whose `--setting-sources` leaves out `project` is a session where the audit does not
  count on on-demand rules loading; which rules that drops is read at
  [Set up rules](https://code.claude.com/docs/en/memory#set-up-rules).

## Auto-memory limits

The audit's size gate treats only the start of `MEMORY.md`, up to the documented load limit, as
loaded at session start, and everything after it as unread. It applies that limit to `MEMORY.md`
only, never to a CLAUDE.md. The gate's firing values and its counting rule live in
[criteria.md, M1](criteria.md#m1-index-size-fail). Stripping YAML frontmatter and block-level HTML
comments before counting is our gate's rule, not a documented load behavior.

- **Pointer**: [How it works](https://code.claude.com/docs/en/memory#how-it-works) (auto memory).

## Auto-memory storage

The audit resolves the auto-memory directory the same way the sibling `stateless` skill does,
default location and `autoMemoryDirectory` override included; that skill's reference holds the
model.

- **Pointer**: [Storage location](https://code.claude.com/docs/en/memory#storage-location), and
  for our model of it, the stateless reference's
  [official-guidance](../../stateless/reference/official-guidance.md), "Storage location".

## Subagent persistent memory

The audit reads a subagent's `memory` field as one of the scopes the page defines and resolves
each scope to the directory the page lists for it. It applies the same `MEMORY.md` load limit it
applies to auto memory. It recommends `project` unless the agent's learnings must stay out of
version control.

- **Pointer**: [Enable persistent memory](https://code.claude.com/docs/en/sub-agents#enable-persistent-memory).

## HTML comments

The audit recommends block-level HTML comments in a CLAUDE.md as the place for maintainer notes
that should spend no context, and does not count them toward the file's loaded size. Which
comments are stripped, and where they stay visible, are read at the pointer.

- **Pointer**: [How CLAUDE.md files load](https://code.claude.com/docs/en/memory#how-claude-md-files-load).

## Boris Cherny (CC creator)

Practices we take from Boris Cherny's published workflow, in our words:

- Add a CLAUDE.md line whenever Claude makes a mistake you do not want repeated.
- Keep editing CLAUDE.md until the mistake rate measurably drops.
- End a correction by asking Claude to update CLAUDE.md so the mistake is not repeated.
- **Auto-Dream (memory consolidation):** a subagent that reviews past sessions and consolidates
  what matters into cleaner memory.
- **`@claude` PR mentions:** an `@claude` mention in a PR review comment can ask for a CLAUDE.md update as part of that PR.
- **Progressive disclosure for skills:** a skill is a folder, with SKILL.md as the hub and spoke
  files doing the work.

- **Pointer**: for the `@claude` mention that a PR-review update rides on, see
  [Respond to @claude mentions](https://code.claude.com/docs/en/github-actions#respond-to-@claude-mentions);
  for a skill as a folder with SKILL.md as its hub, see
  [Add supporting files](https://code.claude.com/docs/en/skills#add-supporting-files). No docs
  section covers Auto-Dream; correlate with
  [howborisusesclaudecode.com](https://howborisusesclaudecode.com) for the practices themselves.

## Style enforcement

The audit flags a CLAUDE.md line that asks the model to do a linter's job and recommends a check
instead: a model is slower and costlier than a linter at that. C8 item 3 in
[criteria.md](criteria.md) picks the mechanism.

- **Pointer**: [humanlayer.dev, writing a good CLAUDE.md](https://humanlayer.dev/blog/writing-a-good-claude-md).

## Compaction by steering method

The table is the audit's own pricing model, not a copy of a docs page. C3 prices every recommended
move with the destination's row, because a move that saves session-start context can lose the
content after `/compact`, and the recommendation has to state that cost. Before a finding rests on
a row, read the pointers below it; where a section there disagrees with the row, the section wins
and the row is fixed:

| Method | Session start | After compaction | On-demand trigger |
|--------|---------------|------------------|-------------------|
| CLAUDE.md | Full load | Project-root re-injected; nested reload on demand | Nested: file read, write or edit in that subdirectory |
| Path-scoped rules | Matching paths only | Re-injected when paths match again | File read, write or edit |
| Unscoped rules | Full load | Re-injected | None |
| Skills | Name + description | Listing re-injected; invoked bodies only partly (priced below) | `/skill` or model choice |
| Subagents | Name + description | Listing re-injected (our model; no docs row covers it) | Dispatch |
| Hooks | N/A (deterministic) | N/A | Every tool call |
| Auto-memory MEMORY.md | The start of the file, up to the load limit ([Auto-memory limits](#auto-memory-limits)) | Re-injected from disk | None |
| Output style | If non-default | Persists for session | `/config` |

We price a move into a skill as surviving compaction only partly. How much of an invoked body
comes back, and which bodies come back at all, is read at the pointer at run time, not here.

- **Pointer**: [What survives compaction](https://code.claude.com/docs/en/context-window#what-survives-compaction),
  [Instructions seem lost after `/compact`](https://code.claude.com/docs/en/memory#instructions-seem-lost-after-/compact),
  and [Skill content lifecycle](https://code.claude.com/docs/en/skills#skill-content-lifecycle)
  (correlate with [Steering Claude Code](https://claude.com/blog/steering-claude-code-skills-hooks-rules-subagents-and-more)).

`AGENTS.md` is its own row's worth of behavior, and the row depends on the repository.

The audit models an `AGENTS.md` as loading either directly, where no `CLAUDE.md`,
`.claude/CLAUDE.md` or `CLAUDE.local.md` in the working directory or above it displaces it and
`AGENTS.md` support is available, or through a `CLAUDE.md` that imports or symlinks it, on that
`CLAUDE.md`'s row. The displacement walk continues above the repository root, because a
`CLAUDE.md` up there displaces the file as one beside it does. A user-scope `~/.claude/CLAUDE.md`
and `.claude/rules/` files load alongside an `AGENTS.md` and never displace it; a bare `CLAUDE.md`
in the home directory is not the user-scope file and does displace it. Both `AGENTS.md` names load,
with no precedence between them. `scripts/lib/agents-md.sh` applies this condition for every audit
script. Read directly, it differs from a `CLAUDE.md` in the ways the pointer lists;
imported, it behaves as part of its `CLAUDE.md`. The audit never counts `disableAllHooks` or
`allowManagedHooksOnly` against direct support. The model assumes the default value
(`claude-md-or-agents-md`) of the setting that chooses which instruction files load, and a session
able to read `AGENTS.md` at all; a repository on another value is outside it, and the audit says so
rather than pricing it.

- **Pointer**: for when an `AGENTS.md` is read, the setting that changes it, when support is
  unavailable, and how it differs from `CLAUDE.md`, see
  [AGENTS.md](https://code.claude.com/docs/en/memory#agents-md),
  [When Claude Code reads AGENTS.md](https://code.claude.com/docs/en/memory#when-claude-code-reads-agents-md),
  [Choose which instruction files load](https://code.claude.com/docs/en/memory#choose-which-instruction-files-load),
  [When AGENTS.md support is unavailable](https://code.claude.com/docs/en/memory#when-agents-md-support-is-unavailable),
  [Where AGENTS.md differs from CLAUDE.md](https://code.claude.com/docs/en/memory#where-agents-md-differs-from-claude-md)
  and the "My AGENTS.md isn't loading" entry under
  [Troubleshoot memory issues](https://code.claude.com/docs/en/memory#troubleshoot-memory-issues);
  for which settings stop built-in mods,
  [Mods built into Claude Code](https://code.claude.com/docs/en/plugins/mods/overview#mods-built-into-claude-code).
- **As of**: 2026-10-11 for the memory page; 2026-10-18 for the mods overview
- **Recheck trigger**: those sections change which file names displace an `AGENTS.md`, name a
  precedence between `AGENTS.md` and `.claude/AGENTS.md`, change the setting's values or default
  (`claude-md-or-agents-md`) or which sessions lack support, the `/memory` listing or the difference table
  changes, the mods overview changes which settings stop a built-in mod, or a release note names
  `AGENTS.md`.

## No official scoring rubric

We use no scoring rubric for CLAUDE.md quality, because no official one exists. The
`claude-md-improver` skill of the `claude-md-management` plugin (Anthropic's
`claude-plugins-official` marketplace, not this one) reports quality scores its author devised, not
ones derived from official documentation.

- **Pointer**: when someone asks about that skill's scores, fetch
  [README: Skill: claude-md-improver](https://github.com/anthropics/claude-plugins-official/tree/main/plugins/claude-md-management#skill-claude-md-improver)
  live.

The quality measure the audit uses is the [deletion test](#the-deletion-test).
