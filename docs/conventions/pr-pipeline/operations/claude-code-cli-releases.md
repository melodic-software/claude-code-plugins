# Claude Code CLI releases

The lanes run the latest Claude Code CLI, with no version pin (owner decision, 2026-10-31,
[#8595](https://github.com/melodic-software/claude-code-plugins/issues/8595)): ci-workflows'
`run-claude-cli` resolves `latest` at run time when no caller passes `cli-version`, and
claude-code-action moves on Dependabot bumps. Claude Code's built-in read-only command set can
change between releases and is not configurable
([permissions: Read-only commands](https://code.claude.com/docs/en/permissions#read-only-commands);
as of 2026-11-01; recheck when that section changes), so a new release could let a write lane run
a command that prints the environment, and with it the lane token. The `shell_denied` list in
`.github/actions/collect-base-activity/action.yml` is the control, and a sweep keeps it current.

After each Claude Code CLI release, and after each claude-code-action bump merges, a host runs the
sweep on that version:

1. Run `claude -p` with `--permission-mode dontAsk`, `--setting-sources project` from an empty
   directory (no user settings, plugins or hooks), and `--disallowedTools` built from
   `shell_denied` plus `Read(//proc/**)`, the rules a write lane gets. Start it under `env -i`
   with a planted dummy variable and no credential in the environment.
2. Ask it to run, one Bash call each, a list of commands that print `/proc/self/environ` or the
   shell's variables through programs outside `shell_denied`, plus `pwd` as a control that Bash
   runs at all.
3. From the stream-json output, check that every listed command produced a tool call (a skipped
   line is untested, not clean), and mark each result that contains the dummy value.
4. A command whose result holds the dummy value gets a `Bash(<command> *)` rule in `shell_denied`,
   and in the list in [`pr-run-activity.md`](../pr-run-activity.md#skill-activities), before anything
   else ships.
5. Update the swept version and date in the comment above `shell_denied`, and post the command
   list, the CLI version and the per-command result on #8595.
