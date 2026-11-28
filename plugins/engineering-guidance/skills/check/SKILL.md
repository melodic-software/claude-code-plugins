---
description: "Deterministic pass/fail check of a guidance dir: area.topic ids unique, each topic file listed once and present, no frontmatter, no position in two files, files within 200 lines. Use when asked to check guidance or validate a guidance index before a pull request. Loading guidance: /engineering-guidance:load."
argument-hint: "[<guidance dir>]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: review
  summary: Check a guidance dir's index and topic files
---

# Check

Run the check script over a guidance dir and report what it prints:

```bash
node "${CLAUDE_PLUGIN_ROOT}/scripts/check.mjs" [<guidance dir>]
```

With no argument it reads `guidance_dir` from `docs/conventions/standards.yaml` in the current
directory. `--help` lists the rules' output shape and exit codes.

- Exit 0: clean; stderr names the id and file counts.
- Exit 1: each stdout line is one finding, `<file>:<line>: <rule>: <message>`. Report them as
  printed, grouped by rule. Fix one only when asked.
- Exit 2: the dir, its `README.md` index or its index table could not be found or read; stderr
  says which. Report it; it is not a finding.

If the run is refused, report the refusal and stop; never reshape the command and retry.

The rules, all from the topic-file shape the
[Guidance layer](../../reference/standards-contract.md#guidance-layer) and its index follow:

| Rule | Fails when |
|---|---|
| `id-shape` | a `Surface` is not `area.topic`, each part lowercase kebab-case |
| `duplicate-id` | an id is on two rows |
| `file-listed-twice` | two rows name one file |
| `missing-file` | a row names a file that does not exist |
| `file-unlisted` | a topic file no row names |
| `frontmatter` | a topic file starts with `---` |
| `too-long` | a topic file has more than 200 lines |
| `position-in-two-files` | one position (a list item, compared without case, spacing or a final period) is in two files |

## Next

`/engineering-guidance:add`, to place a new position once the dir is clean.

## Gotchas

- A position wrapped over several lines is compared by its first line only, so two positions
  that share a first line and differ after the wrap are reported as one held in two files.
