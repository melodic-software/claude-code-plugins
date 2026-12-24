---
bump: patch
---

### Changed

- `validate-cases` accepts the documented `disallowed_tools` key in `prompt.md` and reports a grader whose `type` is a list instead of ending in a traceback; `check-matchers` reports it too. `check-matchers` and `select-cases` read a `case.yaml` the same way as `validate-cases`, so one that opens with `---` passes `check-matchers`. `run-validity` reads quotes, multi-line blocks and trailing comments in `input_match` and `description`.
