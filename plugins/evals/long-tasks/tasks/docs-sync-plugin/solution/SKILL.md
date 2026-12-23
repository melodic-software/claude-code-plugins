---
name: tidy-md
description: Normalize a Markdown file's whitespace. Use when asked to tidy, clean up, or normalize a Markdown file.
---

# Tidy a Markdown file

Run `python3 scripts/tidy.py --input <file>` to strip trailing spaces and collapse runs of blank
lines. The file is rewritten in place.

- To write somewhere else, add `--output <path>`.
- To run without the confirmation line, add `--silent`.
- To print the result instead of writing it, add `--dry-run`.
- To rewrap plain paragraphs, add `--width <columns>`.

The full flag list is in [references/flags.md](references/flags.md); worked examples are in
[references/examples.md](references/examples.md).
