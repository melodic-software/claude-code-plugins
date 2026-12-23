<!-- GENERATED from docs/contracts/comment-keep-list/README.md by scripts/sync-shared-copies.sh. Do not edit this copy:
edit the canonical source, then rerun the script. -->

# What `necessary` keeps above the floor

The comment rule and the shipped keep list. A repository replaces this file through the
`comment_keep_list` setting (`/code-tidying:remove-comments`, setting `comment_keep_list`); the
floor is kept under every list.

This file is copied into plugins by `scripts/sync-shared-copies.sh`, its text unchanged under a
generated header, so it contains no relative markdown links; neighboring files are named in
backticks instead. `scripts/shared-copies.txt` lists the copies.

The rule is Lauren Tan's, in our words, from
[Comment Sicko](https://github.com/cursor/plugins/blob/main/pstack/agents/comment-sicko.md) and
[no-comments](https://github.com/cursor/plugins/blob/main/pstack/skills/no-comments/SKILL.md)
([MIT](https://github.com/cursor/plugins/blob/main/pstack/LICENSE)). Citing in place of restating,
and the entries under "Our additions", are ours.

## The rule

A comment stays only when it is about something outside this repository that the code cannot
express, and then it cites the source instead of restating it. When in doubt, it goes.

## What stays

- **Legal and license headers**, in the floor.
- A **cited outside constraint**: the code has a shape a reader would not expect, and only a
  dependency, platform, vendor service or protocol this repository cannot change forces it. The
  comment is the link, or the RFC number and section, with at most a few words that name the
  subject (`# Idle timeout: https://vendor.example/limits#idle`). The value, the reason and the
  explanation stay in the source.
  - The source is the party's own documentation, specification, source code or issue tracker. Where
    the party documents nothing, it is the record of your own measurement.
  - Keep it only when verified: the adjacent code depends on the named party, and nothing in this
    repository could remove the reason. A comment that the code or its source contradicts is
    class A.
  - With no source to cite, the comment goes.
- A **doc comment that is a public API contract**: the language's structured doc-comment form (a
  docstring, an XML doc, JSDoc or TSDoc, a GoDoc sentence) on a declaration that callers outside
  this repository use. A public name whose callers are all inside it is not one, such as an exported
  name in a Go `internal/` package.

## What goes, and what takes its place

| Comment | In its place |
|---|---|
| A surprise in our own code, or the reason for our own choice | A rename, an extract, a type or a redesign, until the code shows it |
| A rule that could do harm when broken | A test, a type or a lint check that fails when someone breaks it. The commit message records the reason, but it stops nobody, so it is not enough alone |
| A workaround, linked or not | The fix of the root cause. What cannot be fixed now is open work: a `TODO(#issue)` marker or an item in the report, never an explanation |
| A lint, type or security suppression | The fix in the code. The suppression stays only when its rule is wrong here, pedantic or about style, never when the rule catches real defects or protects correctness or safety |

## Our additions

The source does not name these. Each stays only where a tool or a caller reads it.

- A **script's exit-code list**: in a script's opening `#` comment block (the comment lines that
  start the file, after any shebang), an `Exit`, `Exit codes` or `Exits` heading line and its
  entries, each a line starting with a status number then text, plus that entry's continuation
  lines indented deeper than the number (`# Exit codes:` / `#   2  usage error`). The heading
  line may hold the first entry (`# Exit 2: usage`). Why: a script has no signature that could
  carry its exit codes, so for a caller the list is what a doc comment is for an API. Keep it only
  when a caller outside the script branches on the codes or a tool prints the header, and each
  number is one the script can exit with; an entry the code contradicts is class A. The rest of that
  header, and the same text after the first line of code, is not this keep.
- An **ADR pointer**: one line that names one of this repository's decision records by the id or
  path form its ADR folder uses (`# See docs/adr/0042`), restates none of the record's reason, and
  sits at a module header or on a line whose decision the code does not make obvious. Why: it cites
  a record instead of restating it, and a tool holds it true: the comment lint passes it only while
  the record exists in the `comment_adr_dir` folder (default `docs/adr/`). A pointer to a missing
  record is class A.
- In the floor: **machine-read directives**, which are input to a tool and not prose, and
  **`TODO(#issue)`** markers, which the tracker and the debt-marker check read.
