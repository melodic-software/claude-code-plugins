# The built-in `/release-notes` command: verification record

Detail behind the `## Boundary, the built-in /release-notes command` section in
[SKILL.md](../SKILL.md). Each row is our decision and the pointer to read live.

| Decision | Pointer | As of | Recheck when |
|---|---|---|---|
| We suggest `/release-notes` at the end of `fetch` to a person who only wants to read a release's notes, and never run it: it is a built-in command only the person can type. What it shows is read live | The `/changelog` row (alias `/release-notes`) of [commands: all commands](https://code.claude.com/docs/en/commands#all-commands) | 2026-12-01 | A release makes it model-invocable, renames or removes it |
| We keep `diff`, `status` and `apply` here, because the command as documented takes no release range and reports nothing about a repository | The same row | 2026-12-01 | The row gives it a range, an impact report or a repository edit |
| We never assume `/release-notes` is present: our extraction of Claude Code 2.1.333 found it ungated, but a host may lack it | The same row | 2026-12-01 | A release gates or removes it |
