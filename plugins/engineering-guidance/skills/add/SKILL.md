---
description: "Adds one engineering position to the guidance topic file it belongs in, in a guidance repository checkout the person names, then opens a pull request there. Use when asked to add, record or publish a guidance position for the team. Loading guidance: /engineering-guidance:load; a binding rule belongs in standards, not guidance."
argument-hint: "<position> [--source <checkout path>]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: anytime
  summary: Write one guidance position into its topic file and open a pull request
---

# Add

Write one position into the guidance of a repository the person maintains, and propose it there
as a pull request. The plugin ships no guidance, so every position lands in someone's own
repository.

## Find the checkout

- `--source <path>` names a local checkout of the repository that publishes the guidance. Without
  it, ask the person for one. Never write into a checkout the standards reader cached: those are
  read-only copies it refreshes.
- Confirm the path is a git working tree, then read `guidance_dir` from its
  `docs/conventions/standards.yaml` ([Concern file](../../reference/standards-contract.md#concern-file-docsconventionsstandardsyaml)).
  No `guidance_dir`: stop and say the repository publishes no guidance yet.
- The index is `<guidance_dir>/README.md`; each row's `File` resolves relative to `<guidance_dir>`.

## Place the position

1. Restate the position as one plain sentence, an imperative or a stance, with its source in
   parentheses when the person gives one.
2. Route it by meaning over the index's `Applies when` column to the one topic it belongs in. When
   two topics fit, take the narrower one.
3. Inside that file, put it under the stage heading it applies to, reusing the headings the
   guidance already uses. A stage the file lacks gets a new heading in the order the other files
   keep. Topic files hold no frontmatter and no inline tags.
4. When no topic fits, propose a new `area.topic` id (an existing area where one fits), its file
   and its index row, and ask the person before writing it. Name the topic for the concern a problem
   raises, never for the kind of advice (principle, pattern, practice): a split by kind would spread
   one problem over many files. A topic with no position gets no file.
5. Search the other topic files for the same position. If one already holds it, stop and say
   where; a position lives in one file.

Done when the person has seen the edit, the file and any row change, and said yes; write nothing
before that yes.

## Propose it

1. Make the change on a new branch of that checkout, by its own worktree convention
   (`/source-control:worktree` (if enabled)).
2. Run `/engineering-guidance:check <guidance dir>` and fix what it reports until it exits 0.
3. Commit with `/source-control:commit` (if enabled) and open the pull request with
   `/source-control:pull-request create` (if enabled), naming the position in the title.

Done when the pull request is open: report the file, the stage heading and its link.

## Next

`/engineering-guidance:load`, to work with the new position in this session.

## What this skill does not do

- Load guidance into this session: `/engineering-guidance:load`.
- Write a binding rule: that is a standards file, read through the standards contract.
