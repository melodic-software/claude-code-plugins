# The built-in `/changelog` command: verification record

Detail behind the `## Boundary, the built-in /changelog command` section in
[SKILL.md](../SKILL.md). Each row is our decision and the pointer to read live. `/changelog` here is
always the built-in command; our skill is `/harness-ops:changelog`.

| Decision | Pointer | As of | Recheck when |
|---|---|---|---|
| We suggest `/changelog` at the end of `fetch` to a person who only wants to read a release's notes, and never run it: our extraction of Claude Code 2.1.333, before the rename, marked it as a command only the person can run, and the page does not say who can. What it shows is read live | The `/changelog` row of [commands: all commands](https://code.claude.com/docs/en/commands#all-commands) | 2026-12-23 | A release renames or removes it, or the page says the model can invoke it |
| We keep `diff`, `status` and `apply` here, because the row names no release range to pass and no report about a repository | The same row | 2026-12-23 | The row gives it a range, an impact report or a repository edit |
| We never assume `/changelog` is present: the row requires Claude Code 2.1.345 or later, and a host may lack it. On an older version the person types `/release-notes`, its old name and now its alias | The same row | 2026-12-23 | The row changes the version or drops the alias |
