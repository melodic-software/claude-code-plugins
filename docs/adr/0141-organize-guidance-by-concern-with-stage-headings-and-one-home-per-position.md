# Organize guidance by concern, with stage headings and one home per position

- Status: accepted
- Date: 2026-11-28
- Related: [guidance index](https://github.com/melodic-software/standards/blob/main/guidance/README.md)
  in melodic-software/standards;
  [check skill](../../plugins/engineering-guidance/skills/check/SKILL.md) and its script
  `plugins/engineering-guidance/scripts/check.mjs`;
  [add skill](../../plugins/engineering-guidance/skills/add/SKILL.md);
  [Standards files](../contracts/standards/README.md#standards-files) (size budget);
  ADR 0140 (the index format)

## Context

Guidance has to be split so a session loads only what bears on its problem. Positions can be
sorted several ways: by concern (what the work is about), by kind (principle, pattern, practice),
by work stage, or by how hard a choice is to reverse. The index the reader prints is flat, three
columns, and its `Surface` ids may not contain `/`. Standards files carry no metadata and keep to
about 200 lines.

## Decision

1. **Concern is the primary axis.** Each topic has an `area.topic` id (for example
   `design.abstraction`), each part lowercase kebab-case, and one file at `<area>/<topic>.md`.
2. **Stage is a heading, not a tag.** Inside a topic file, positions are list items grouped under
   the work stages they apply to (Design, Plan, Build and their combinations). Files carry no
   frontmatter and no inline tags; kind and reversibility are not separate axes.
3. **One flat index.** One `README.md` lists every topic in a single table. A topic with no
   position gets no file and no row.
4. **One home per position.** A position lives in exactly one topic file. Conflicting positions
   are fixed at their source rather than kept side by side. `check` fails a position held in two
   files, a duplicate id, a file listed twice or missing, frontmatter, and a file over 200 lines;
   `add` searches for an existing home before writing.

## Alternatives considered

- **(a) Kind as the primary axis (principles, patterns, practices).** A problem arrives as a
  concern, not a kind, so routing would cross many files. Not chosen.
- **(b) Inline tags per position.** The contract's files carry no metadata, and the reader
  matches whole files, not entries. Not chosen.
- **(c) Nested indexes per area.** Needs a reader change the flat index avoids. Not chosen.

## Consequences

- Guidance loads through the reader's existing index shape.
- The `area.topic` ids are part of the public contract (ADR 0140); renaming one is a breaking
  change for every subscription that filters on it.
- A position wrapped over several lines is compared by its first line only, so `check` can report
  two different positions as one.
- `melodic-software/standards` does not yet run `check` in its CI; until it does, the one-home rule
  holds only when an author runs `check` or `add`.
