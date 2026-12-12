# machine-health setup: schedule the monthly checkup

**The owner's allow rules reach both routes.** We treat every allow rule in the owner's settings
as live in a scheduled run (for the Desktop route, read
[Permissions for scheduled tasks](https://code.claude.com/docs/en/desktop-scheduled-tasks#permissions-for-scheduled-tasks)),
so a run steered by the machine-derived text it reads could use it. In
step 1 of either route, read the rules, read-only, through the PowerShell tool, and show the owner
every rule that grants a shell, file-write or network action beside the proposed task:
`$f = Join-Path ($env:CLAUDE_CONFIG_DIR ?? (Join-Path $HOME '.claude')) 'settings.json'; if (Test-Path -LiteralPath $f) { @((Get-Content -Raw -LiteralPath $f | ConvertFrom-Json).permissions.allow) -match '^(Bash|PowerShell|Monitor|Edit|Write|NotebookEdit|WebFetch|WebSearch|Agent|Workflow|mcp__)' } else { 'no user settings file' }`
Quote the rules as data. Never edit the settings file: narrowing a rule is the owner's change.

**The monthly run researches the web in auto mode.** Both routes run in auto mode
([Permission modes, "Eliminate prompts with auto mode"](https://code.claude.com/docs/en/permission-modes#eliminate-prompts-with-auto-mode)), with no tool list or deny rules of their own: auto mode and the owner's settings decide
what the run may do. The audit researches new unfamiliar findings and its check proposals through
`/discovery:research` (if enabled), per audit SKILL.md step 5, so the run reads web
pages and writes a notes file beside the report. Say so to the owner with the task. Before step 1
of either route, run, appended to the [roots block](../SKILL.md#resolving-the-state-root):

```powershell
if ($reportRoot) { $reportRoot } else { Join-Path $env:USERPROFILE 'Documents\MachineHealth' }
```

It prints the report folder the monthly runs will write to: show it to the owner with the task.

**Desktop task** (recommended where the Claude Desktop app is open on the first of the month):

1. Present it: a local task named `machine-health-monthly`, working folder `<StateBase>`,
   instructions `/machine-health:audit on-demand --scheduled`, Custom schedule `0 9 1 * *` (local
   time, minute hour day-of-month month day-of-week), and the owner's allow rules read above.
2. The task uses **Auto** mode. Manual is not offered: the research step reads different pages and
   writes different paths each month, so answers given on one run never cover the next, and a
   Manual run would stall on a prompt.
3. On yes, create it. A Desktop session can create the task itself, as the page below describes;
   from any other surface, walk the owner through the **New task** form, then the task's **Edit**
   form, which holds the Custom schedule.

- **Pointer**: creating a task and its Custom schedule are in
  [Desktop scheduled tasks, "Create a scheduled task"](https://code.claude.com/docs/en/desktop-scheduled-tasks#create-a-scheduled-task);
  when a task runs and what happens to a missed run are in
  ["How scheduled tasks run"](https://code.claude.com/docs/en/desktop-scheduled-tasks#how-scheduled-tasks-run)
  and ["Missed runs"](https://code.claude.com/docs/en/desktop-scheduled-tasks#missed-runs); the
  modes a task can take are in
  ["Permissions for scheduled tasks"](https://code.claude.com/docs/en/desktop-scheduled-tasks#permissions-for-scheduled-tasks).

**Task Scheduler fallback** (no Desktop app): a monthly task that runs a copied wrapper, which calls
`claude -p "/machine-health:audit on-demand --scheduled"` in auto mode under the wrapper's time
limit (its `-TimeoutSeconds` default) and records each run in
`<StateBase>/logs/monthly-run-<runStamp>.status.json` (read by `check` step 6). A plugin update that
changes the wrapper leaves the copy stale, and `check` step 6 FAILs it and offers the refresh.

1. Present the task: the `schtasks` command in step 2, which names it `machine-health monthly`,
   runs it only while the owner is logged on (`/it`), and runs
   `pwsh -NoProfile -File <StateBase>/scheduler/monthly-run.ps1` on the schedule its `/sc`, `/d`
   and `/st` arguments set; and the owner's allow rules read above. Ask whether the run should
   start in a plugin profile (`/plugin-profiles:profile` (if enabled) lists them; the default is none, which
   runs without a profile). The profile must include machine-health, or the run does not start; with one
   named, the wrapper's `-PluginProfile` parameter applies it at each run,
   and its help in `<StateBase>/scheduler/monthly-run.ps1` says how. Refuse
   the fallback when `<plugin-data>` ends in `-inline`: a `--plugin-dir` session's data directory is not
   the one the task's `claude -p` run writes, so `latest_newer` could never hold. And refuse it
   when `<StateBase>` sits under a cloud sync root, where the audit writes no state: run, appended
   to the [roots block](../SKILL.md#resolving-the-state-root),

   ```powershell
   $lib = Join-Path $pluginRoot 'skills/audit/scripts/windows/lib/Assert-StateBaseLocation.ps1'; . $lib; (Assert-StateBaseLocation -Path $stateRoot).Synced
   ```

   and refuse on `True`.
2. On yes, run, appended to the [roots block](../SKILL.md#resolving-the-state-root), through the PowerShell
   tool, never Git Bash, so the slash-led `schtasks` arguments such as `/create` reach it unchanged
   (pointer below):

   ```powershell
   $lib = Join-Path $pluginRoot 'skills/setup/scripts/Install-MonthlyRun.ps1'; . $lib; $i = Install-MonthlyRun -StateBase $stateRoot; $pwsh = (Get-Command pwsh -CommandType Application | Select-Object -First 1).Source; schtasks /create /f /tn 'machine-health monthly' /sc MONTHLY /d 1 /st 09:00 /it /tr ('"{0}" -NoProfile -File "{1}"' -f $pwsh, $i.WrapperPath)
   ```

   With a profile named, end the `/tr` value with it: `('"{0}" -NoProfile -File "{1}" -PluginProfile {2}' -f $pwsh, $i.WrapperPath, '<profile>')`.

   It writes the wrapper into `<StateBase>/scheduler` and removes a `scheduled-settings.json` an
   earlier build left there. The wrapper runs only from that folder, never from the plugin install,
   which a plugin update replaces. Re-running this step refreshes the copy and replaces the task. Then show the owner the command the task will run:
   `(Get-ScheduledTask -TaskName 'machine-health monthly').Actions | Format-List Execute, Arguments`.
3. Offer one run now, on its own yes, as a background command appended to the
   [roots block](../SKILL.md#resolving-the-state-root):

   ```powershell
   pwsh -NoProfile -File (Join-Path $stateRoot 'scheduler/monthly-run.ps1')
   ```

   With a profile named, add `-PluginProfile <profile>`, as in the task.

   Then run `check` and report step 6.

- **Pointer**: print mode and the `--permission-mode` and `--bare` flags are in
  [CLI reference, "CLI flags"](https://code.claude.com/docs/en/cli-reference#cli-flags); the
  wrapper never passes `--bare`.
- **Pointer**: Git Bash's rewriting of slash-led arguments is in
  [MSYS2, "Filesystem Paths"](https://www.msys2.org/docs/filesystem-paths/#automatic-unix-windows-path-conversion).
