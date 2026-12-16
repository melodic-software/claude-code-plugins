---
name: tidy-md
description: Normalize a Markdown file's whitespace. Use when asked to tidy, clean up, or normalize a Markdown file.
---

# Tidy a Markdown file

Run `python3 scripts/tidy.py --in <file>` to strip trailing spaces and collapse runs of blank
lines. The file is rewritten in place.

- To write somewhere else, add `--out <path>`.
- To run without the confirmation line, add `--quiet`.

The full flag list is in [references/flags.md](references/flags.md); worked examples are in
[references/examples.md](references/examples.md).
