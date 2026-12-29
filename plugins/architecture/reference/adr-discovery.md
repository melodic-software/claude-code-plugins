# ADR discovery ladder

How to find a repository's architecture decision records, and how to infer the numbering and record
shape once they are found. Loaded by `/architecture:adr` before it writes, and by
`/architecture:improve` before a scan reads existing records.

ADR placement varies widely, so a single default glob misses most of them. Walk the ladder below
from the working area up to the repository root. The first hit wins: a nearer directory beats a
further one, and a declaration beats an observation.

## Rung 1. Declared

A declaration is the strongest evidence, because it states intent rather than residue:

- A `.adr-dir` file at the repository root. Its content is the directory.
- A path named in the project's `CLAUDE.md`, `AGENTS.md`, `.claude/rules/`, or a documented docs
  convention, when it resolves inside the current repository.
- A standards index entry that names where decisions live.
- A `README.md` or a template file inside a candidate directory: `adr-template.md`, `template.md`,
  `0000-template.md`, `NNNN-template.md`.

A declared directory inside the current repository that does not exist yet still wins. Create it
and say why. A declared path that resolves outside the current repository (another repository, a
parent directory) is ignored for discovery and never created or written.

## Rung 2. Existing directory

Absent a declaration, look for a directory already holding records:

`docs/adr/`, `docs/adrs/`, `docs/decisions/`, `docs/architecture/decisions/`, `doc/adr/`,
`doc/architecture/decisions/`, `.adr/`, `adr/`, `architecture/decisions/`.

Also any `*.md` whose name matches `adr-*` or `*-decision*`, which catches records kept beside the
code they describe rather than in a directory of their own.

## Rung 3. None

No convention. The caller decides what that means: `/architecture:improve` reads nothing and moves
on; `/architecture:adr` names the rungs it searched, recommends its default template beside other shapes, and defers.

## Inference: numbering

Parse the identifier prefix of every record in the chosen directory, its archive folder, and every
record ever added under the directory in git history
(`git log --diff-filter=A --name-only --format= -- <dir>`), so a retired record's number is never
reused. The next identifier is the highest number ever used, across
those, plus one, at the same zero-pad width and separator the existing records use (`0031-`,
`ADR-009-`, `31_` are three different answers to the same question). A gap in the numbering marks a
retired record, not an error. A shallow clone hides retired records: fetch the full history first, or
report that retired numbers were not checked.

A date-prefixed scheme uses today's date in the observed format rather than a counter.

Duplicate identifiers are reported, never fixed. Renumbering breaks every inbound link, and the
duplicate is a fact about the repository's history.

## Inference: shape

An explicit template or a directory README wins, because it states the intended shape. Absent one, read the
newest two or three records and follow them.

On disagreement between them, follow the newest and say so, rather than averaging shapes into a
record that matches nothing.

Keep the heading set and any active convention metadata, but do not blindly copy legacy `Status:`,
`Date:`, or `Supersedes:` headers when a template, directory README, lint, or CI check forbids or
does not require status headers; flag legacy status/date headers for cleanup rather than
replicating them. Never copy
the length of existing records, which the [length rule](../skills/adr/actions/record.md#length)
sets. Matching an external template is not the goal.
