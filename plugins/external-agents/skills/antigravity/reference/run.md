# Run and review

## Run

```bash
external-agents run antigravity --use <task|investigate> --prompt-file <file> [--mode read-only|write] [--add-dir <absolute dir>]... [--unsandboxed auto] [--model <model>] [--effort <level>] [--resume <thread-id>|--last]
```

- **Decide the write fence before the run.** List every directory outside the worktree the task
  will write, and pass each one with its own `--add-dir <absolute path>`; pass none when the
  worktree is enough. Pass exactly those, never a parent folder to be safe. Name the same
  directories in the prompt, and tell agy to write nowhere else.
- **Keep local edits, builds and tests sandboxed.** Request `--unsandboxed auto` only when a
  specific command needs access outside the sandbox, such as a system service. Explain why in
  the prompt. The [operator grant](../../../README.md#antigravity-auto-mode) defaults off.
  A repository cannot supply it, even in an untracked personal file.
- `--add-dir` and `--unsandboxed` require a write run. A read-only run, a review, a missing
  grant for `--unsandboxed`, or a relative or missing directory causes a refusal before launch
  (exit `2`). For a started job, `external-agents status <job>` prints the run's `fence:`
  (`sandbox` or `unsandboxed auto`) and `add_dirs:`.
- **Uncommitted `.agents/` files stop the run.** A run, resume or review is refused before launch (exit
  `2`) while `.agents/` in the workspace has untracked, ignored or modified files. Relay the file
  the refusal names and let the user decide whether to commit, stash or remove it.
- **Pick the use from the request.** Use `--use task --mode write` for edits and
  `--use investigate --mode read-only` for questions. The configured `antigravity.uses.<use>.mode`
  sets both default and ceiling. Tasks default to write and investigations to read-only.
  Repository files override the machine's mode options. A read-only ceiling lowers a write
  request and prints a notice naming the key. Use `--mode read-only` to narrow a task.
- **Model and effort.** By default pass neither: `antigravity.model` and `antigravity.effort` from config
  apply when set, and agy's own default applies when not. Pass `--model` or `--effort` for one
  run when the user names one, or when `/multi-agent:route vendors <task>` recommends one for a
  heavy whole-task delegation. Name the override and its basis in the reply.
- **Resume** continues an agy conversation this plugin started. `--resume <thread-id>` takes a
  `thread_id` from `external-agents status <job>`; a thread that is not in this repository's job
  files is refused. `--last` resumes this plugin's newest job with a thread in this repository. Each
  resume checks the current mode and operator permission again. Pass the flag again only if needed.
- **Timeout.** A run that passes `antigravity.timeout_seconds` is stopped and recorded
  `timed-out`.
  The prompt states the limit and asks for a partial report before it.
- agy works in the current directory. Run from the repository or worktree agy should work in.

### How each mode holds

- **read-only** runs agy's default mode with a per-run settings file; agy refuses every shell
  command and file write it would have to ask about, and the command records each refusal from
  agy's `denied_actions` field. The prompt gets a preface saying so, so name the files to read.
- **write** (fence `sandbox`, the default) runs `--mode accept-edits` with a per-run settings file
  that turns on agy's terminal sandbox, lets sandboxed commands proceed, and turns off access
  beyond the workspace and the `--add-dir` directories. The command records each action agy
  reports refusing, and records the run `blocked-by-mode`. Before relying on what the mode or a
  setting allows, read
  [Execution modes § Auto-approve edits with accept-edits mode](https://antigravity.google/docs/cli/modes#auto-approve-edits-with-accept-edits-mode) and
  [Terminal sandbox § CLI configuration](https://antigravity.google/docs/sandbox#cli-configuration).
- **authorized write with `--unsandboxed auto`** (fence `unsandboxed auto`) runs `--mode auto`. Before
  relying on what it lets agy run outside the sandbox, read
  [Terminal sandbox § CLI permissions integration](https://antigravity.google/docs/sandbox#cli-permissions-integration).
  Its limits are in the hub's gotchas.

### First stdout line

`antigravity: <status>` with a parenthesized reason and details when there are any, such as the
refused actions and the mode that refused them. Statuses: `ok`, `failed`, `blocked-by-mode`,
`timed-out`, `cancelled`. A run stopped before agy started prints `antigravity: failed (...)`,
`antigravity: skipped (...)`, `antigravity: unavailable: ...` or `antigravity: refused: ...`.
agy's final message follows the line whenever agy produced one.

stderr carries `job: <id>` and any `notice:` lines (mode ceiling, config problems, agy's own
warnings, a foreign `CLAUDE_PLUGIN_DATA`). Relay every notice.

## Review

```bash
external-agents review antigravity --base <ref> [--brief-file <file>] [--model <model>] [--effort <level>]
```

- Always read-only, whatever any config says. `<ref>` must be a commit that shares history with
  `HEAD`; the review covers the merge base with it up to `HEAD`.
- The command writes the diff into the job's own folder, gives agy read access to that folder
  only, and names the file in the prompt; agy never runs `git`.
- `--brief-file` adds review instructions (a focus, a threat model). Write it like a prompt file:
  paths and questions, no pasted contents.
- First line: `antigravity: ran (...)`, `antigravity: failed (...)` or
  `antigravity: skipped (...)`; this is the same line council reads. Findings follow `ran` only.
  Exit `0` for `ran`, else `1`, `2` or `4`.
- A `notice:` about `.agents/` means the branch carries agy workspace configuration (hooks) that
  loads into the review: relay it before the findings.
