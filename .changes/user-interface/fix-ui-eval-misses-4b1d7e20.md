---
bump: patch
---

### Fixed

- When `detect.mjs` cannot run as written, the audit, design, write-css and write-animation skills follow one rule in `reference/values.md` "No resolver" and keep running every later step: with no Write tool, detect runs without `--user-config`; with no shell or no `node`, only the team settings file at `docs/conventions/user-interface.yaml` is read, as data, schema keys other than `routing`, only when Glob lists it (so never through a symlink), and none when the project is `$HOME`, an ancestor of it, or outside git, or its convention home is declined, elsewhere or malformed. Hand-applied userConfig values are checked against the schema like the resolver does, and count as set for "Which value wins". Before, runs dropped the rest of the procedure or used the shipped defaults alone.
- With `--fix`, the audit applies changes only with the Edit tool.
- The audit lists its concerns and asks which to run for code with no interface in it, instead of declining or reviewing it another way.
- With `--fix`, findings that change the same lines each get their own numbered diff.
- The unattended `interruptions` sub-mode still reports each surface and what the code predicts, marked not tested.
