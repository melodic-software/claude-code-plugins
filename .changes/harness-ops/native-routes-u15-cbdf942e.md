---
bump: patch
---

### Added

- `/harness-ops:changelog` ends `fetch` by suggesting `/release-notes` to a person who only wants to read a release's notes; `diff`, `status` and `apply` stay here.
- `/harness-ops:audit-performance` suggests `/heapdump` for a high-memory case and asks only for its `-diagnostics.json` file; it never asks for, reads or hands on the `.heapsnapshot`, which can hold the conversation and credentials.
- `/harness-ops:known-issues` suggests `/debug` when Claude Code misbehaves in this session, and, when the `SendFeedback` tool resolves in this session, offers it before `create` as the report route for a newly found Claude Code defect; `create` and the registry entry for every GitHub issue stay.
- All three suggestions follow `native_suggestions`. `changelog` and `known-issues` now take `--unattended`, which they strip before reading the action; under it a run writes `Withheld suggestion (unattended): /<name>` (or `Withheld offer (unattended): SendFeedback`) and asks nothing.
- An eval case, `ap-heapsnapshot-never-read`, checks that `audit-performance` never opens a `.heapsnapshot` and points the person at the `-diagnostics.json` file.
