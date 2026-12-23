# The built-in `/heapdump` command: verification record

Detail behind the `## Boundary, the built-in /heapdump command` section in [SKILL.md](../SKILL.md).
Each row is our decision and the pointer to read live.

| Decision | Pointer | As of | Recheck when |
|---|---|---|---|
| We suggest `/heapdump` to the person for a high-memory case and never run it: it is a built-in command only the person can type, hidden from the command menu | The `/heapdump` row of [commands: all commands](https://code.claude.com/docs/en/commands#all-commands) | 2026-12-02 | The row stops marking it hidden, or a release makes it model-invocable |
| We ask only for the `-diagnostics.json` file and never read, request or pass on the `.heapsnapshot`, because the docs say the snapshot holds credentials and the diagnostics file is the one to share. Which files it writes, where, and what each holds are read live | [troubleshooting: high CPU or memory usage](https://code.claude.com/docs/en/troubleshooting#high-cpu-or-memory-usage) | 2026-12-02 | That section changes which file is safe to share or what the snapshot holds |
| We never assume `/heapdump` is present: our extraction of Claude Code 2.1.333 found it ungated, but a host may lack it | The same commands row | 2026-12-01 | A release gates or removes it |
