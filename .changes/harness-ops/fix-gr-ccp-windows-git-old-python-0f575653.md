---
bump: patch
---

### Security

- A `redact.jq` file in the working directory no longer replaces the redaction rule of the `/harness-ops:observability` reports, so a repository cannot make them print secrets. jq looks for a module in the working directory first unless the program names its folder.
- `/harness-ops:plugins` no longer loads a `version.jq`, `verdict.jq` or `question-groups.jq` from the working directory in place of its own.
