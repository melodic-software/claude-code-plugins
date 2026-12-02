# lanes: verified CLI surface

The launcher shells out only to primitives this machine's `claude` reports.
Verified 2026-09-06 against Claude Code 2.1.263, by reading `claude --help`,
`claude agents --help`, and `claude plugin marketplace --help`; `--permission-mode
auto` re-verified 2026-09-27 against Claude Code 2.1.283, by running `claude --bg
-n <test-name> --permission-mode auto "<prompt>"` and confirming `auto` is a
listed `--permission-mode` choice. Its accepted values are read live from the
`--permission-mode` row of
[CLI reference: CLI flags](https://code.claude.com/docs/en/cli-reference#cli-flags)
(as of 2026-11-10). Recheck when the CLI's major or
minor version moves, or a release note names background sessions, the
`agents` command, `plugin marketplace`, or `--permission-mode`. The primitives:
`claude --bg -n <name> --permission-mode auto [--permission-prompts none]
[--model M] [--effort E] [--settings JSON] "<prompt>"` (launch a named
background session, return immediately; `--permission-mode auto` is what makes
an unattended lane run past its first permission prompt instead of stalling
under a machine's Manual default; `--permission-prompts none` is added when
`claude --version` is at least 2.1.259, and older CLIs reject it, so it is
omitted there (see the Record below); `--settings`
accepts inline JSON and applies session-only, per the CLI reference),
`claude -p` with the same flags in place of `--bg -n <name>` (`run-once`: one
print-mode pass that returns when it ends),
`claude agents --json` (list active sessions: pid, cwd, kind, startedAt,
sessionId, name, status),
`claude stop <sessionId>` (stop one session; conversation kept, resumable with
`claude attach`), and `claude plugin marketplace update`. There is no
`claude agents stop` verb. Stop resolves the sessionId from `agents --json` and
only for a configured lane name.

**Record.** Claim: an unattended lane launches with `--permission-mode auto`, and
with `--permission-prompts none` when `claude --version` is at least 2.1.259.
The flag is documented for print mode and unattended runs; whether a `--bg` lane
honors it, and so denies a prompt that would have asked a person, is not probed.
Basis:
<https://code.claude.com/docs/en/headless#turn-off-permission-prompts-in-unattended-runs>
and the `--permission-prompts` row of
<https://code.claude.com/docs/en/cli-reference> (the row says print mode). A
probe on Claude Code 2.1.282 showed only that `--bg` accepts the flag together
with `--permission-mode auto` and backgrounds a session, which was then stopped.
As of: 2026-09-28. Recheck: the CLI flag row stops listing `none`, a `--bg`
launch rejects the flag, a release note changes what `none` denies, or a probe of
a `--bg` lane whose prompt would ask (`AskUserQuestion` or a `permissions.ask`
rule) records what the lane does.
