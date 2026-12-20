# guardrails

A Claude Code plugin bundling 25 toggleable **safety guards** that catch risky agent
actions the moment they happen, before a write lands or a bash command runs, and
four git-hook checks that cover every commit and push. Each guard has its own kill
switch, listed under [Per-hook kill switches](#per-hook-kill-switches).

## Contents

- [The guards](#the-guards)
  - [Git hooks](#git-hooks)
  - [Settings-write ask](#settings-write-ask)
  - [Enforceability tiers](#enforceability-tiers)
  - [Scope notes](#scope-notes)
- [Per-hook kill switches](#per-hook-kill-switches)
- [Consumer seams](#consumer-seams)
- [Telemetry (opt-in)](#telemetry-opt-in)
- [Requirements](#requirements)
- [Install](#install)
- [Configuration](#configuration)
  - [Options reference](#options-reference)
  - [How to set these](#how-to-set-these)
  - [Upstream documentation](#upstream-documentation)
  - [Owner-run commands](#owner-run-commands)
- [License](#license)

## The guards

Since **0.31.0** the always-on guards are registered through one dispatcher per event,
`hooks/run-guards.sh`, which reads the payload once, extracts its fields with one `jq`
process, and sources each guard in turn inside that one bash process. Since **0.41.3**
those rows are exec form: `"command": "node"` with `hooks/exec-bash.mjs` and the
dispatcher script in `args`. Each fire starts two processes: node, which finds bash
(the candidate order is in [the launcher's contract](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/hook-budget/README.md#the-exec-bashmjs-launcher); on Windows it is Git Bash,
never the WSL relay) and spawns it, then that bash, which sources every guard in one
process. `workflow-resilience-check.sh` is
the same exec form, with `--require-true WORKFLOW_RESILIENCE_CHECK_ENABLED` so the
default-off checker exits in node before bash starts. The table below
still names every guard, and every guard still ships as its own script with its own
contract test, kill switch, and telemetry envelope, deciding exactly as it did as a
standalone hook. `hooks/hooks.json` lists each guard by file name as an argument of the
dispatcher for its event, so the registration stays readable per guard. What the
dispatcher owns: the spawn shape (one bash process per Bash/PowerShell call where there
were eight, one per Write/Edit PreToolUse where there were three, each started by
the node entry), the exit code (2 if any guard blocks, and every
guard still runs so a command that trips two guards shows both reasons; that
is deliberate, not leftover work, so a dual-blocked PowerShell sink prints both
denials instead of hiding one ([#4236](https://github.com/melodic-software/claude-code-plugins/issues/4236))), and the merge
of several guards' `additionalContext` into the one JSON document a hook process may
emit. A guard that rewrites the call (block-foreground-wait, block-pr-poller) has its
`updatedInput` carried in that document only when it is the one guard that rewrote, the run
exits 0, and no guard returned a `deny` or `ask` document; otherwise the rewrite is dropped and
the call refused (exit 2) with that guard's own refusal, so a rewrite never travels past another
guard's verdict on its row. Each row judges the call as sent, so block-foreground-wait refuses, rather than
moves, a wait that a guard on another row would refuse once moved: one that runs `gh`, which
block-pr-poller judges on the Bash/PowerShell row, and one that names `monitor-poll.sh`, which
source-control's monitor-poll-background-gate judges. Its tests run those two guards on every moved
call; no test covers any other guard. On the Bash/PowerShell row it also refuses (exit 2) a command holding more than
256 command or process substitutions (`$(`, `<(`, `>(`, a backtick pair) before any guard
runs, because the guards' combined cost grows with that count and a row cancelled at its
60-second `timeout` blocks nothing
([#4684](https://github.com/melodic-software/claude-code-plugins/issues/4684)).
On the Bash tool, text inside a single-quoted span does not count, whichever spelling it
holds, because bash substitutes nothing there. Nor does the body of a heredoc whose
delimiter is quoted (`<<'EOF'`, `<<"EOF"`, `<<\EOF`): bash expands nothing there, and
`block-root-delete-target` still reads such a body as commands, at about 1.1 ms per
spelling, unless the whole command is one `cat`, `gh`, `git commit -F -` or `git tag -F -`
line feeding it. For a body that gives it nothing to judge (`$(: rm)`) its 25-second
deadline never starts, so the 16384-character
command ceiling bounds the cost: 2.6 to 3.7 s measured. Unquoted, double-quoted and unquoted-heredoc-body substitutions still
count. A command that names a shell, `eval`, `su`, `env`, `source`,
`. file` or `alias`, or that has quoting the scan does not model, counts whole. PowerShell commands
count as text, quotes included.
It also tokenizes the event's command once and hands every guard that parses it
the same segments. One exception to "every guard still runs": on the Bash/PowerShell
row, a command longer than `MAX_COMMAND_LEN` (16384 characters, passed to the dispatcher
as `--max-command-len`) ends the chain at the first guard that blocks it. The five
guards that carry that ceiling refuse such a command unread, and the row now answers a
~70 KB command in about 64 ms instead of running past its 60-second `timeout`, where
Claude Code would let the call through unchecked (#4528). Each guard keeps its kill
switch; with one disabled, the next guard carrying the ceiling blocks.
The [hook budget accounting](#hook-budget-accounting) carries the measurement.
Each shfmt parse is bounded at 5 s, 15 s on Windows (`shfmt_parse_timeout_seconds` changes it, up
to 15 s). The 10-second block-foreground-wait and block-pr-poller rows pass
`--parse-timeout-cap 6`, so a slow parse is refused by the guard before the row's own timeout.
`workflow-resilience-check` is not always-on and is registered on its own.
`settings-write-ask` and `connected-page-gate` are node scripts with rows of their own that run
`node` on the script directly, outside the dispatcher; both fail open on any internal error.

The `Bash|PowerShell` guards and `block-foreground-wait` also run on `PreSkillShellCommand`, on
each command a skill injects as it loads, with the same row; this needs Claude Code 2.1.332 or
later. A refused injected command does not run, and the skill loads without its output.

- **Pointer**: for what that event receives and how a refusal reaches the skill, read
  [hooks: PreSkillShellCommand](https://code.claude.com/docs/en/hooks#preskillshellcommand) live.

In a session that loads a mod, don't rely on this plugin's `PreToolUse` hooks alone.

- **Pointer**: when a mod is installed beside this plugin, read
  [where settings hooks run in the order](https://code.claude.com/docs/en/plugins/mods/events#where-settings-hooks-run-in-the-order)
  and
  [precedence among rules, hooks, and mods](https://code.claude.com/docs/en/permissions#precedence-among-rules-hooks-and-mods)
  live for how a mod can skip or override these hooks.

| Guard | Event / matcher | Behavior | What it catches |
|-------|-----------------|----------|-----------------|
| **secret-pattern-detection** | PreToolUse · Write \| Edit \| NotebookEdit **and** `mcp__github__push_files` \| `mcp__github__create_or_update_file` (also `mcp__plugin_<plugin>_github__<tool>`, see Scope notes) | **Blocks** (exit 2) | High-confidence secret/credential patterns (AWS/GitHub/GitLab/Slack/Stripe/OpenAI keys, PEM private keys) in new file content. Since **0.32.0** also in content bound for a GitHub repository through an MCP write, where there is no local file to fix afterwards and no pre-commit hook on the path. |
| **hardcoded-path-check** | PreToolUse · Write \| Edit \| NotebookEdit **and** `mcp__github__push_files` \| `mcp__github__create_or_update_file` (also `mcp__plugin_<plugin>_github__<tool>`, see Scope notes) | **Blocks** (exit 2) | Hardcoded machine-specific paths: Windows drive-letter homes, macOS/Linux user homes, machine-specific repo checkout roots. Since **0.32.0** also on the GitHub MCP write lane, which catches the session's own checkout path leaking into pushed content. |
| **block-no-verify** | PreToolUse · Bash \| PowerShell | **Blocks** (exit 2) | Git hook-bypass attempts on `git commit` / `git push`: `--no-verify` / `-n`, `core.hooksPath=` assignment, and hook-manager disable env vars, a configurable prefix set defaulting to `lefthook`, `husky`, `pre_commit`, `simple_git_hooks` (e.g. `LEFTHOOK=0`, `HUSKY=0`, `PRE_COMMIT_*=false`), tunable via `block_no_verify_hook_manager_prefixes`, including inside compound `cd … && …` commands. Also a persistent `git config core.hooksPath <dir>` in any scope, unless `<dir>` is exactly `.githooks`, the directory plain shared git hooks live in, set at local scope while `.githooks/` holds the guardrails dispatcher: a real directory whose `pre-commit`, `pre-push` or `commit-msg` is a regular file, not a symlink, with the line `# checks-dispatcher v1`. The marker is trusted as is, since `.githooks` only runs content a merged change controls; it keeps the guard from approving the key where guardrails is not installed. Known residual: the check reads the working directory, not a `cd other &&` target, so that compound sets the key in a clone whose `.githooks/` it never checked, whose commits then run whatever that directory holds, or no hooks if it is missing. `git -c checks.skipmissing=<tool>`, the check-placement skip key a git-hook check honors only for a missing tool, is allowed. Hook installs through Bash are blocked too: `-c core.hooksPath` on any subcommand (`-c core.hooksPath=/dev/null` passes only on a read or checkout subcommand on a fixed list, such as `rev-parse`, `worktree` or `checkout`, so an alias or `submodule foreach` cannot reach a commit with hooks off); `-c` or `git config` writes of [`hook.<name>.*`](https://git-scm.com/docs/git-config#Documentation/git-config.txt-hookltfriendly-namegtcommand), `include.path`, `includeIf.*.path`, `init.templateDir`, a non-boolean `core.fsmonitor`, and every [git-config](https://git-scm.com/docs/git-config) key whose value git runs as a command (`core.sshCommand`, `core.pager`, `core.editor`, `core.askPass`, `core.gitProxy`, `core.alternateRefsCommand`, `sequence.editor`, `diff.external`, `diff.<driver>.textconv` and `.command`, `merge.<driver>.driver`, `filter.<driver>.clean`, `.smudge` and `.process`, `credential.helper` and `credential.<url>.helper`, `gpg.program`, `gpg.<format>.program` and `gpg.ssh.defaultKeyCommand`, `pager.<cmd>`, `alias.<name>` and `submodule.<name>.update` starting with `!`, `remote.<name>.uploadpack`, `.receivepack` and `.vcs`, `uploadpack.packObjectsHook`, `gc.recentObjectsHook`, `trailer.<token>.cmd` and `.command`, `mergetool.<tool>.cmd`/`.path`, `difftool.<tool>.cmd`/`.path`, `browser.<tool>.cmd`/`.path`, `man.<tool>.cmd`/`.path`, `guitool.<name>.cmd`, `interactive.diffFilter`, `imap.tunnel`, `instaweb.browser` and `.httpd`, `help.browser`, `web.browser`, `sendemail.toCmd`, `.ccCmd`, `.headerCmd` and `.sendmailCmd` (identity forms included) and `sendemail.smtpServer` naming a program, `url.ext::….insteadOf`, `protocol.allow=always`, and `protocol.ext.allow` other than `never`) unless the value runs nothing of the agent's choosing (empty, a boolean, `:` or `cat`); plus `git config --edit`, whose editor can write any key, `git config --rename-section` into those sections, a key named through an expansion, `git init`/`git clone --template`, and `git clone -c`/`--config` of those keys. Setting these keys is owner work, including the common `core.editor`, `core.pager` and `gpg.program`. Also blocked: `GIT_CONFIG_KEY_<n>` naming those keys or built from a variable, `GIT_CONFIG_PARAMETERS` naming them, `GIT_TEMPLATE_DIR`, `GIT_CONFIG_GLOBAL` or `GIT_CONFIG_SYSTEM` at anything but `/dev/null`, and `HOME` or `XDG_CONFIG_HOME` repointed in a command that runs git. Shell writes into a hooks directory (`.git/hooks`, `.githooks`, `.husky`, the repository's own `core.hooksPath`, or a path whose hooks or config parent is a variable) or a git config file are blocked: redirects including `>&file`, `tee`, `cp`, `mv`, `install`, `ln` and a link to a hooks directory or config file, `rsync`, `chmod`, `dd of=`, `sed -i`, `curl -o`/`--output-dir`/`-O`, `wget -O`/`-P`, `tar -C`, `unzip -d`, bundled short flags and a `timeout` prefix included, resolving relative paths through earlier `cd` and `pushd`, a directory destination through the names copied into it, and failing closed on a glob or brace target near `git` or `hook`. An interpreter (`python`, `node`, `ruby`, `perl`, `awk`, `php`, `pwsh`), `xargs` or `find -exec` fails closed when the command names a hooks directory or git config file. PowerShell `Set-Content`, `Add-Content`, `Out-File`, `Tee-Object`, `Copy-Item`, `Move-Item`, `New-Item` (symbolic links included) and `>` are judged the same way. Reading hooks and `lefthook install` pass. |
| **block-lefthook-content-skip** | PreToolUse · Write \| Edit | **Blocks** (exit 2). Shares `block_no_verify_enabled` | A Write or Edit of a `lefthook-local` config (`lefthook-local.{yml,yaml,json,jsonc,toml}`, dotted or under `.config/`) that names `guardrails-remote-pre-commit-content` or `guardrails-remote-pre-push-content`, the secret and machine-path scans, which have no per-clone skip. An Edit elsewhere in a file that already names one is blocked too; an Edit whose `old_string` names the scan and whose `new_string` does not, which deletes the entry, passes. `block-no-verify` refuses the same skip from Bash and PowerShell, and a `LEFTHOOK_EXCLUDE` that names a scan or takes its value from an expansion it cannot read. Other `lefthook-local` edits and `LEFTHOOK_EXCLUDE` values pass. |
| **block-dangerous-git** | PreToolUse · Bash \| PowerShell | **Blocks** (exit 2), handing the owner the command to run themselves (see [Owner-run commands](#owner-run-commands)) | Irreversible git operations: `push --force`/`-f` plus the equivalent leading-`+` refspec and `--mirror` forms, a refspec with an empty source (`:<ref>`, which deletes that ref on the remote; a lone `:` passes), and the unsafe `--force-with-lease` spellings, in the two kinds git itself treats differently. **No expected value** (bare `--force-with-lease` or `=<refname>`) leases against the remote-tracking ref, which git documents as "trivially defeated" by a background fetch, blocked unless `--force-if-includes` is present, which git documents as the mitigation for exactly this form. **A movable `=<refname>:<expect>`**, such as `origin/main`, `HEAD`, a tag, an *abbreviated* object id, or hex of the wrong width for this repository's hash format, all of which git resolves at push time, and gitrevisions resolves a short hex word as a ref before trying it as an object-id prefix, is blocked unconditionally, because git declares `--force-if-includes` a no-op alongside an explicit `:<expect>`. A lease passes only when `<expect>` is immutable: a **literal** object id of the pushed repository's own hash width (detection never evaluates substitutions, so resolve it with `git rev-parse` as a separate step and pass the result) (40 hex under SHA-1, 64 under SHA-256, read from `git rev-parse --show-object-format` with the command's own `-C`/`--git-dir`/`--work-tree`/`--namespace` replayed onto it; undeterminable fails closed) or the empty string asserting the ref must not exist. A lease that pins no full object id (no expected value with `--force-if-includes`, or the empty string) passes by default and is blocked when the `block_dangerous_git_unpinned_lease` option or the repository's `unpinned_lease` team key is `block` (see [Option details](#option-details)); every force-push block message names `--force-with-lease=<ref>:<full-sha>`, the one form that passes under both values. The other width is a ref name there, not an object id. git ignores a ref whose name is full-width hex for its own format, but resolves one of the other width like any name. git scopes a pin to its own ref, so a bare fallback alongside a pinned entry still governs every other ref being updated; where the same ref carries several lease entries, git consults the first, and so does this guard. A trailing `--no-force-with-lease` cancels every previous lease, and a push dry-run disarms the check. Also blocked: `reset --hard`, `clean` with a force flag (any dry-run flag disarms; on the Bash tool, a plain `git reset --hard` or `git clean -f` passes when git places both the work tree's top level and the common git directory under the system temp directory (`$TMPDIR`, `$TMP`, `$TEMP` or `/tmp`; `/var/tmp` persists across reboots, so it counts only when one of those variables names it) and `HOME` is not under it, and the command is that one git invocation alone, with no `-c` global, wrapper, alias, separator, quote, escape, expansion, redirection or glob), worktree-wide `checkout`/`restore` pathspecs (`.`, `:/`, `:(top…)`; path-scoped forms and `restore --staged .` pass), and forced `checkout -f` / `switch --discard-changes`. Also blocked: a `clone`, `fetch` or `pull` whose source is a local repository (a path or `file://` URL, with `file://localhost/...` and percent-encoded `file://` paths decoded; for `fetch` and `pull`, the named remote's URL from `git ls-remote --get-url`, the default remote's when none is named, `remotes.<group>` remote groups on `fetch`, or every remote under `--all` or `fetch.all=true`, capped at 32 unique remotes before refusing with the `local-partial-source` token; relative fetch/pull paths and remote URLs are resolved against the worktree top level, or git dir if bare) that is shallow (`rev-parse --is-shallow-repository`) or a partial clone (`extensions.partialClone`, or a `remote.*.promisor` set true), since a clone or fetch served from one nests on-demand fetches that can run for hours; a full local repository, the invoking repository's own object store (`git pull . main`), a UNC path and any forge URL (`https://`, `ssh://`, `host:path`) pass. Accepted unique-prefix abbreviations of the blocked long options and transfer value options (`--dep 1`, `--al`, `--mu`, `-m`, `--str`, etc.) match too. `branch -D` is deliberately not blocked (reflog-recoverable; sanctioned skill flows issue it). Per-repo/per-user allow-list via the `block_dangerous_git_allow` userConfig option (comma list, any subset of `push-force,push-lease-unsafe,push-delete,reset-hard,clean-force,checkout-dot,restore-dot,checkout-force,local-partial-source`). |
| **block-windows-drive-tmp** | PreToolUse · Bash \| PowerShell **and** Write \| Edit \| NotebookEdit | **Blocks** (exit 2) | Windows-only: write targets that are a drive-root temp path: POSIX `/tmp`, MSYS `/c/tmp`, `C:\tmp`, or drive-root `\tmp`, which resolve to `<drive>:\tmp` instead of `%TEMP%` and accumulate at the volume root. On a stock Git for Windows install the Bash-tool POSIX `/tmp` is a `usertemp` mount of `%TEMP%` itself, so that spelling is not blocked there; `/c/tmp`, `C:\tmp`, `\tmp`, PowerShell `/tmp`, and the file-path lane still are. The guard reads that from the `/tmp` line of `/proc/mounts` (the `usertemp` option, or a source equal to `%TEMP%`) and runs `cygpath` and `mount` only when that file is unreadable or has no `/tmp` line. On the **command lane** each `;`, `\|` or `&` segment is checked, and a second pass also checks each line, subshell, unquoted `$(...)` and backtick body (heredoc bodies and `#` comments are left to the first pass); a `cp`/`mv`/`install` destination is also read with redirections and a `find -exec ... \;` terminator set aside, so `cp a C:/tmp/x 2>&1` blocks. On that lane redirects and write utilities (`mkdir`/`mktemp`/`tee`/`cp`/`curl -o`/`--output-dir` (bare or bundled, as in `-sSLo`)/`wget -O`/`Set-Content`/`Out-File`/…) are blocked; on the **file-path lane** (since **0.30.0**) the tool's own `file_path` / `notebook_path` is matched directly, because on a Write the path *is* the write target. Both lanes call one matcher, so the same spellings block and the same ones pass. Does not fire on non-Windows hosts; leaves `%TEMP%` / `$TEMP` / `$TMPDIR` / `$env:TEMP` / `/var/tmp`, relative `./tmp`, `foo/tmp`, `/tmpdir`, `C:/tmp2` and UNC `\\server\tmp` alone. Covers the `tmp` spellings only: `C:\Temp` and other `Temp` directories are not matched. Inline python `open (` and `getattr(__builtins__,'open')(` count as writes, except a provable read: a bare one-argument `open(` (optional read-only mode `r`/`b`/`t`, optional literal `encoding=`/`errors=`/`newline=`) followed by `.read(`/`.readline(`/`.readlines(` or wrapped whole in `json.load(`, e.g. `json.load(open('/tmp/x.json'))`. That exemption is judged over the whole unsplit command, never per segment, and applies only when that command is one plain python run (`python`, `python3` or `py` with plain flags) whose code is its `-c` string or a heredoc on stdin, with no pipe, `;`, `&&`, redirect, argument, wrapper, second command or later line, so a pipeline cannot lift the path out of the text and write it (`echo "open('/c/tmp/x').read()" \| cut -d "'" -f2 \| xargs tee`): every `open` in the command must be such a read and no drive-root temp path may remain outside those calls, so a decoy read beside a write (`os.system`, `shutil.copy`, a second `open(..., 'w')`, a heredoc body) still blocks. Fail-closed: the method form (`Path(...).open()`), a variable or non-read mode, an argument that is not a plain path (a leading pipe that Ruby's `open` runs as a subprocess, `%x[...]`, `#{...}`), an argv operand, any `\`, `$` or backtick in the command, and indirection (`exec`, `eval`, `getattr`, `subprocess`, `os.popen`, ...) keep the block. Quoted `open(` / `write_text(` text counts as data only when the whole command, with every quoted string replaced by one placeholder word, is exactly one of `gh issue` or `gh pr` with `create`, `comment` or `edit`, `git commit`, `git tag`, `echo` or `printf`, with plain flag words, on the Bash tool and with no `\`, `$`, backtick, operator, newline, glob or redirect, so `gh issue create --body "...open('/tmp/x','w')..."` passes while any other command, including an interpreter this guard does not know, blocks. The read exemption also keeps the block when the token `tmp` remains outside the read calls. A deterrent over one command string, not a sandbox: concatenated or computed paths pass. |
| **block-exported-msys-pathconv** | PreToolUse · Bash \| PowerShell | **Blocks** (exit 2) | Windows-only: an **exported** `MSYS_NO_PATHCONV` / `MSYS2_ARG_CONV_EXCL` (also the `declare -x` / `typeset -x` spellings), which switches off MSYS argv rewriting for every *later* command in the same command string. A later path argument then reaches a Windows-native program unconverted and git resolves its leading `/` against the current drive, so `git worktree add /d/worktrees/x` creates `<current-drive>:\d\worktrees\x` (#2870). Deliberately keys on the environment, not on a path shape: the incident command's path argument was identical to one that had already worked. A prefix whose command word is a **shell** (`MSYS_NO_PATHCONV=1 bash -c '…'`, `env … sh -c '…'`) blocks too: the prefix scopes to one *process*, and when that process is an interpreter, one process is every command inside it. A prefix on a **non-shell** command word (`MSYS_NO_PATHCONV=1 git show …`) and a bare assignment are not matched. The first scopes to exactly that command, and the second has no effect at all because the MSYS runtime reads the environment. Does not fire on non-Windows hosts. |
| **block-cd-prefix** | PreToolUse · Bash | **Blocks** (exit 2) | A command that opens with `cd <path>` followed by `&&`, `;` or a newline, where a later segment runs `git` (by basename, after any `NAME=value` prefix) without a pinned directory or writes (`>`, `>>`, `<>`, `>&`) to a relative path. That shape matches no permission allow rule, so it prompts or is refused; the reason says to drop the leading `cd`, give each git call `-C <abs path of its repo>` (a git call that already has `-C` needs no `cd`) and absolute paths for everything else, and to pass a multi-line commit message on stdin with `git -C <abs path> commit -F - --cleanup=verbatim` and a quoted heredoc, not a message file. A git call is pinned when its global options (before the subcommand) hold a `-C` and every `-C` there names a literal absolute path: `/…`, `X:/…`, `X:\…`, or an unquoted `~/…`; a relative path, `.`, or an operand holding `$`, a backtick or a glob character is not. `cd .`, a `cd` to the payload `cwd`, a `cd` joined by `\|\|` or `\|`, and a write to an absolute path, a `$` path or an fd (`2>&1`) pass. Not matched: a `&>` or `>\|` write, and git behind a wrapper (`sudo git`). Fails open when it cannot read the payload. |
| **subagent-shell-context** | SubagentStart · every agent type | **Adds context** (never blocks) | Gives each subagent, at its start, one line of `additionalContext` with shell hygiene rules: one command per call, literal absolute paths, `git -C <dir>` for git, and `run_in_background` or Monitor instead of a foreground `until` loop (enforced by `block-foreground-wait`), plus two unenforced habits: write each path in full in a command that runs git rather than a `$VAR` or `$(...)` expansion, and send a command that discards or overwrites work only after the call it depends on succeeded, never in the same parallel batch. When `block_cd_prefix_enabled` is `true` (the default), the line also states the `block-cd-prefix` rule (no `cd` prefix); when `block_cd_prefix_enabled` is anything else, only that `cd`-prefix clause is omitted and the rest still emits. A subagent's brief is often written by a plugin or a built-in agent rather than the session, so it may not carry those rules. It reads no payload field, so it fires wherever hooks.json registers it. |
| **block-main-checkout-edit** | PreToolUse · Write \| Edit \| NotebookEdit | **Blocks** (exit 2). **Off by default**: `block_main_checkout_edit_enabled` turns it on | An edit to a file that is not git-ignored, tracked or new, in a repository's main checkout (its `.git` is a directory, or a gitdir file with no `commondir`) while HEAD is on the branch `refs/remotes/origin/HEAD` names. The reason names the repository's `AGENTS.md` as the source of its worktree convention, the two ways to create a worktree (`/source-control:worktree create`, or `git worktree add` in a background or headless session) and the path to repeat the edit at. Passes paths outside any repository, git-ignored paths, linked worktrees, a detached HEAD, any other branch, and a repository with no `origin/HEAD` (one with an `origin` remote gets a stderr line naming `git remote set-head origin --auto`). The target's existing directories are resolved through symlinks first, so `alias/a.txt` with `alias -> src` is judged as `src/a.txt`. Git runs only when this user owns the work tree, the git directory and its `config` (otherwise the edit passes and nothing runs), with the locating `GIT_*` variables unset so git's own `safe.directory` check also applies, and with `--no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null`, which outrank the repository's config and its includes, so a planted `.git` cannot run a command. A `git check-ignore` error in such a repository denies, naming the error, rather than exempting the edit. Every check before `git check-ignore` uses bash builtins, so an edit anywhere else starts no process. On Windows, `[[ -O ]]` under Git Bash is not measured; there `safe.directory` and the config overrides carry the protection. Never asks: a background session cannot answer. **Limit:** a write made by a shell command (`>`, `tee`, `sed -i`) never reaches this hook. Opt-in: `block_main_checkout_edit_enabled`. |
| **block-foreground-wait** | PreToolUse · Bash \| Monitor; PreSkillShellCommand | **Rewrites** a PreToolUse Bash call to `run_in_background`; otherwise **Blocks** (exit 2) | A foreground Bash call or injected skill command that waits: an `until` keyword where a command starts, or an unquoted `--watch` argument (not to `echo` or `printf`) before any `--`, except after a script runner, which passes the words after `--` to its script (`npm test -- --watch`). `block_foreground_wait_script_runners` lists the runners, by default `npm,pnpm,yarn,bun,npx`; empty stops every scan at `--`. On a PreToolUse Bash call it does not refuse: it returns `updatedInput` with `run_in_background` set to true and every other field unchanged, so every other guard judged the same command text, and no `permissionDecision`, so the permission rules and auto mode judge the rewritten call ([hooks: PreToolUse decision control](https://code.claude.com/docs/en/hooks#pretooluse-decision-control)). Its `additionalContext` says the wait moved, and that a foreground subagent's background command stops when the subagent ends with no notice, so it reads the output file first. It refuses instead on `PreSkillShellCommand`, where any `updatedInput` blocks; when `CLAUDE_CODE_DISABLE_BACKGROUND_TASKS` is set to anything but `0` or `false`; and for a command that runs `gh` (by name, by path or as `gh.exe`), because block-pr-poller judges the call on the `Bash\|PowerShell` row as sent, in the foreground, where its sleep-poll rule lets a loop that polls a pull request through, and may rewrite a `gh event listen` there; that reason adds that a pull-request wait belongs in `/source-control:pull-request monitor`. It also refuses a command that names `monitor-poll.sh`, because source-control's monitor-poll-background-gate judges the call as sent and refuses that script in the background without `--once`; that reason also names `/source-control:pull-request monitor`. The reason says to set `run_in_background` to true or run the command with Monitor; for an `until` loop it adds that a wait on a background task's output file goes in a Monitor command without starting the task again, a build that has not started runs in the foreground with a longer Bash timeout, and a loop moved into a script file still waits in the foreground. Its `Bash\|Monitor` matcher hands it a Monitor call's own input ([Match Monitor commands](https://code.claude.com/docs/en/hooks#match-monitor-commands)), so Monitor skips the foreground rewrite; no Bash-only PreToolUse row runs it, since such a row hands it the Monitor command as a Bash call no different from a foreground one. A background call also skips that rewrite when `run_in_background` is true, which the hooks reference's [PreToolUse input for Bash](https://code.claude.com/docs/en/hooks) carries. For foreground waits the guard ignores words in quotes, a comment or a heredoc body; `until` as an argument; `--watch=<value>` and `--watch-path`; `-w` and the `watch` command; a wait inside `bash -c` or a double-quoted `"$(...)"`. A separate check in the same guard blocks `tail -f /dev/null` or `tail --follow /dev/null` even in background Bash and Monitor. A timed read can leave a follower running on each iteration. This check parses one level of `bash -c` or `bash -lc`, including an outer `timeout` with an integer duration. It allows real log files, examples in documentation and a deadline on the follower itself. Prefer task completion or the actual output file. Foreground `sleep` is the Bash tool's own block. Fails open when it cannot read the payload. |
| **block-pr-poller** | PreToolUse · Monitor \| Bash | **Blocks** (exit 2); **Rewrites** a partial `--event` list on a PreToolUse Bash call | A Monitor command, or a Bash command whose `run_in_background` is true, that loops (`while`, `until`, `for ((`, or `for NAME in` a list holding `$`, a backtick or a `{a..b}` range), sleeps (`sleep` followed by whitespace), and polls a pull request: `gh pr view`, `gh pr checks` or `gh pr status`, or `gh api` with a path holding `/pulls`, `/actions/artifacts`, `/check-runs`, `/commits/<ref>/status` or `/issues/<n>/comments`. The reason names `/source-control:pull-request monitor`, which reports checks, review threads and the pr-verify verdict, and, without that skill, `gh event listen` on the pull request with the same `--event` list on every wait, since each different event set opens another subscription. It also blocks any `gh event listen` on a pull request whose `--event` types are not exactly the five the monitor uses (`review.submitted`, `state.changed`, `head.changed`, `merge_conflict` and `check_suite.status.changed`, each under `com.github.pull_request.` with `.v1`), since a smaller set sleeps through a check finishing, a hold label clearing or a new push; its reason prints the full command. On a PreToolUse Bash call whose command holds one `gh event listen` and exactly one `--event <list>` or `--event=<list>` of literal event names, quoted or not, it rewrites that list to the full set instead: `updatedInput` with only that value changed, no `permissionDecision`, and an `additionalContext` note; its other rules still judge the command. It rewrites only when that list and a `--resource` pull request URL are arguments of the listen itself, and the listen starts a command (at the start, or after `;`, `&`, `\|` or a new line). The text before the listen and the listen's other arguments must hold no quote, backslash, `$`, backtick, `#`, `<`, `>`, parenthesis or brace, so that no quoted string, comment, heredoc or substitution can hide the listen or move the list to another command. Two lists, no list, a list from a variable, two listens, an `--event` on another command or line, a listen inside a quoted string, a comment or a heredoc, a listen whose arguments hold any of those characters, a resource that is not a pull request, an event name outside the set elsewhere in the command, a Monitor command, an injected skill command and an event-set override that is not a plain list are refused as before. The set is `SOURCE_CONTROL_PR_EVENT_TYPES` when that is set, as for the monitor, and a listen that passes `$GH_PR_EVENT_TYPES` counts as the full set. This event-set rule applies to foreground calls too; the foreground exemption below covers only the sleep-poll rule, which still runs on a command that also holds a valid listen. In any mode, foreground Bash included, it also blocks `gh pr checks --watch` (or `--watch=true`), which re-reads every check every 10 seconds by default, and `gh run watch` unless its last `-i` or `--interval` is a literal 90 or more, since gh's default is 3 seconds; both reasons name the monitor and the full event set, and the no-preview fallback the reasons name is `gh run watch <run-id> -i 90 --exit-status` in the background. An inherited `-R`/`--repo` flag before or between the subcommand words is skipped, and a call with `-h` or `--help` before `--` passes, since help never polls. These two rules read the parsed command, so a quoted word, an `echo` or `printf`, the PowerShell tool and a command inside `bash -c` pass. A command that runs the monitor skill's `monitor-poll.sh`, a loop with no `sleep` (one that waits on `gh event listen`), a `for` over a literal list and a foreground Bash call pass. The words are matched in the raw text, so a loop inside `bash -c` is caught, and the same words in an echoed string or a comment are a known false positive. Fails open when it cannot read the payload. |
| **block-root-delete-target** | PreToolUse · Bash \| PowerShell | **Blocks** (exit 2), handing the owner the command to run themselves when it read the target (see [Owner-run commands](#owner-run-commands)) | A recursive `rm` whose target normalizes to a filesystem root. The command is parsed the way the shell builds argv, through launchers (`sudo`, `env`, `timeout`, the util-linux family including `setpriv` and `prlimit`, `systemd-run`), child shells (`bash -c`, `$SHELL -c`, `su -c`, `sg`), `eval` and command substitutions, and a segment is judged when its command word is `rm` with a recursive flag. A `find` whose expression deletes is judged the same way: `find -delete`, or an `-exec`, `-execdir`, `-ok` or `-okdir` whose command word is `rm`, `rmdir` or `unlink`. Each start point is a target, `.` when none is given, read the way GNU and BSD find both read their leading options, so `find / -delete` and `find ~ -exec rm -rf {} +` are refused and `find build -name '*.o' -delete` passes. Under `-H`, `-L` or `-follow` a start point that is a symlink is judged by where it points. A find delete started at the git toplevel is refused as a directory holding a `.git` whatever its filters, because find descends into `.git`. `xargs` and `parallel` running a recursive `rm` or a deleting `find` are judged too: the command's own operands and parallel's `:::` items as written, and the items they read only when a confined listing produced them, through `grep`, `sort`, `uniq`, `head` or `tail` at most. A `find` without `-printf`, `-fprintf`, `-ls`, `-fls`, an `-exec`-family action or `-files0-from` has its start points judged, and `git ls-files` with no git option and no `--format` is judged as a name strictly under the directory it runs from. Items from a file (`xargs -a`, `parallel ::::`), from the shell's own stdin or from any other command are refused, so `cat list \| xargs rm -rf` is refused and `find build -name '*.o' \| xargs rm -rf` passes. An `rsync` that deletes is judged the way a recursive `rm` operand is: its destination (the last operand) with `--del`, `--delete` or a `--delete-<mode>`, and every source before it with `--remove-source-files`. So `rsync -a --delete src/ /` and `rsync -a --delete src/ ~` are refused, and `rsync -a --delete src/ build/out` passes. A remote operand (`host:path`, `rsync://`) is left alone. A `robocopy` that deletes is judged the same way, from the Bash and the PowerShell tool (`cmd /c robocopy` included): its destination (the second operand) with `/MIR` or `/PURGE`, and its source (the first) with `/MOVE` or `/MOV`, so `robocopy src / /MIR` and `robocopy ~ out /MOVE` are refused and `robocopy src build/out /MIR` passes. A `git worktree remove` with `-f` or `--force` is judged the same way: its `<worktree>` operand, by real path, and every registered worktree whose path ends in that text, because git looks a worktree up by its trailing path components first. So `git worktree remove --force /` and `git worktree remove --force ~` are refused, and `git worktree remove --force build/wt` passes. A registered worktree root stays protected, as for `rm`, unless it is not the git toplevel and sits strictly under a temp root, the session scratchpad or an allowed root; a relative `<worktree>` after `git -C`, `--git-dir` or `--work-tree` is refused. A move or a content destroyer is judged the same way ([#9767](https://github.com/melodic-software/claude-code-plugins/issues/9767)): each source an `mv` moves away (every operand but the last, or every one with `-t`), onto `/dev/null` included, and each file `truncate` or `shred` names or `dd of=` writes (`/dev/null` and the standard streams aside). So `mv ~ /dev/null`, and `truncate -s 0 /etc/hosts` or `dd if=/dev/zero of=/dev/sda` from a repository, are refused, and `mv build/x out/` passes. An `mv` source that resolves, when the hook runs, to an existing regular file passes the way a non-recursive `rm` of it does, so `mv <other checkout>/README.md <other checkout>/.work/README.md` is not refused. That holds only when the last operand is the destination and holds no unresolved expansion (a variable bound to a literal earlier in the command, and `HOME`, count as resolved), and never for a directory, a glob, a symlink or junction, a missing path, a path inside a `.git` directory, or a protected tree (`~/.claude`, a `block_root_delete_target_protected_trees` entry, another session's scratchpad); a `-t` move, and one `xargs` or `parallel` feeds, is judged as before. On the PowerShell tool the same holds for `Move-Item` (`mi`, `move`, `mv`) and `Clear-Content` (`clc`), by each `-Path` or `-LiteralPath` element, and for a `Set-Content` that writes several files (a comma list, or a wildcard in `-Path`); a `Set-Content` of one file is an ordinary write and is not judged. Interpreter code is read too: the program a `python -c`, `node -e`, `perl -e` or `ruby -e` runs, and one such an interpreter reads from a heredoc or a here-string (`python3 - <<'EOF'`). A call to its language's deleter (`shutil.rmtree`, `os.remove`, `fs.rmSync`, `FileUtils.rm_rf`, perl `rmtree` and their siblings) has each string-literal path judged the way a recursive `rm` operand is, so `python3 -c "import shutil; shutil.rmtree('/')"` and one aimed at `$HOME` or outside the allowed roots are refused, and `shutil.rmtree('build/x')` passes. A path the code computes (`shutil.rmtree(sys.argv[1])`) is refused, because the guard cannot place it. A command the code runs (`os.system`, `subprocess.run`, `child_process.execSync`, `system`, a backtick) is judged as the shell or the program receives it. A string or comment in the code that names a deleter is not a call. A decoder feeding an execution sink is refused outright, whatever the decoded text targets, because the decoded text never appears in the command: `base64 -d`, `base32 -d`, `basenc -d` or `xxd -r` whose output a shell reading stdin, `source /dev/stdin`, `eval`, a `-c` operand or a substitution in command position runs (`echo <b64> \| base64 -d \| sh`, `eval "$(echo <b64> \| base64 -d)"`, `bash <(xxd -r -p dump.hex)`, `$(echo <b64> \| base64 -d)`), and `[Convert]::FromBase64String` reaching `Invoke-Expression` or `iex` on the PowerShell tool. Decoded output written to a file or shown in a pager (`base64 -d x > out.bin`, `base64 -d x \| less`) passes, and so does a decoder named inside quoted prose. On the Bash tool a delete run through `eval`, `watch`, `wsl`, `cmd /c` or a shell that reads its program from stdin is judged as the delete itself, the way the `sh -c` and `env -S` unwrapping judges one ([#9768](https://github.com/melodic-software/claude-code-plugins/issues/9768)): the words `eval` joins, the command `watch` hands `sh -c` (or runs as argv with `-x`), the command line `wsl` hands the distribution's shell, `rd /s`, `rmdir /s` and `robocopy` in the line `cmd /c` or `cmd //c` runs, a code heredoc or here-string a shell reads (`bash <<'EOF'`), and the text `echo`, `printf` or a `cat` of a heredoc pipes into a shell (`echo 'rm -rf /' \| sh`); an `eval` whose quoted operand holds a command substitution (`eval "$(cat <<'EOF' … EOF)"`, `` eval "`echo …`" ``, `eval '$(echo …)'`, `eval "$(echo rm) -rf /"`) is refused whatever the substitution prints, because the guard does not read its output. So `watch rm -rf ~`, `cmd //c rd //s //q 'C:\'` and `echo 'rm -rf /opt/x' \| sh` from a repository are refused, and `eval 'rm -rf build/x'` passes; the same mechanism named in quoted prose (`git commit -m "echo 'rm -rf /' \| sh"`) stays allowed. Roots: `/` and `/*`, the MSYS-translated bare backslash in both its quoted (`rm -rf "\\"`, the shape behind the whole-volume loss in anthropics/claude-code#92593, which no permission pattern keyed on `rm -rf /*` matches) and **dangling** (`rm -rf \`) spellings, `~`, a literal `$HOME` / `${HOME}`, a drive root (`C:\`, `c:/`, `C:`), an MSYS, WSL or cygdrive drive root (`/c`, `/mnt/c`, `/cygdrive/c`), and a UNC share root (`//server/share`). `--no-preserve-root` is refused whatever it targets. Also refused: an **empty operand** (`rm -rf ""`), a **bare variable operand** made of expansions alone (`$X`, `"$X/"`, `"$X"/*`, `$X$Y`, any `${...}` form, `"${X:?}/"` included; a variable is judged as a plain literal only when the command opens with `NAME=LITERAL` and one `&&`, `;` or newline, nothing later in it can change `NAME` (a second assignment, or a builtin or syntax that sets a variable by name), and every `$NAME` in it is a whole double-quoted word, `"$NAME"` or `"$NAME/..."` with a plain suffix inside the quotes (an unquoted `$NAME` binds nothing, since an inherited IFS can split it), with no other quote, escape, expansion, glob or brace in the command, as in `S=/tmp/x; mkdir -p "$S/a"; rm -rf "$S"`. On the Bash tool, or a bash child of the PowerShell tool, an operand is also judged with every name in its expansions set, where `${NAME:?…}`, `${NAME-…}` and `${NAME=…}` (with or without the `:`) read as `$NAME` and `${NAME+word}` as `word`, and with every name unset, where `${NAME-word}` and `${NAME=word}` read as `word` and `${NAME+word}` as nothing; a `"$NAME"/x` reads as `"$NAME/x"`. So `rm -rf "${HOME:?}"`, `rm -rf "${X:-/etc}/x"` and `rm -rf "${X:+y}/etc"` are refused. A mix of set and unset names is not read, and these readings only add refusals), on the Bash tool or a bash child of the PowerShell tool an operand **not fully quoted that opens with a name the command never sets** (`$S/x`, `${X}x`, `"$S"/x`: the value splits on a blank; a value the command assigns without a blank, escape, append or substitution, a `for` list with no quote or substitution, `$HOME` and `$TMPDIR` stay allowed), and, when the payload carries an absolute `cwd`, a target **outside the session's allowed roots**: not under the git toplevel of the payload cwd, and not strictly under a temp root, the session scratchpad, a background session's `$CLAUDE_JOB_DIR/tmp` or a root you list in `block_root_delete_target_allowed_roots` (`rm -rf ../../..`, `rm -rf ~/Documents/x`, `cd / && rm -rf *`, `rm -rf {/c,x}`, `rm -rf /c/Users/*/.claude`, a `link/` that points outside). Ahead of those roots a **protected tree** is refused even inside one: a `.git` (named, or globbed straight inside, as in `rm -rf .git/*`), a directory holding a `.git`, the git toplevel itself, a worktree root git has registered, anything under `~/.claude` except a path strictly under a background session's own `$CLAUDE_JOB_DIR/tmp`, a checkout's `.work/reaped` (a `.work/reaped` beside a `.git`, where the source-control worktree reaper keeps its recovery archives) and the `.work` holding it, named or matched by a glob in the checkout (`rm -rf .w*`), Claude Code's temp tree outside this session's own scratchpad (its base, a project or session directory, another session's scratchpad), and anything under a directory listed in `block_root_delete_target_protected_trees`. The `$CLAUDE_JOB_DIR/tmp` exception applies only when the hook's own environment carries `CLAUDE_JOB_DIR` as an absolute path, with no glob character or `.`/`..` component, naming a job directory that is not itself a symlink, resolves to a direct child of `~/.claude/jobs`, is owned by the current user and holds a regular, non-symlink `state.json` (the file Claude Code writes in every job directory) whose top-level `resumeSessionId` equals the payload's `session_id`, and whose `tmp` resolves to that same directory's `tmp` (a `tmp` linked to another job's grants nothing); that `tmp` itself, its glob and the rest of the job directory stay refused, and the job id is never taken from the command text, the cwd or a glob over `~/.claude/jobs`. `resumeSessionId` names the session the job runs now: a `/clear` moves it to the new session, while `sessionId` keeps the job's first one and does not count. So a settings `env` block that names another job grants nothing, because that job's `state.json` names another session; a payload with no `session_id`, and a `state.json` that is not JSON or is over 64 KiB, grant nothing either. On Windows, `[[ -O ]]` under Git Bash is not measured. A directory holding any of these is refused too; a path named under the toplevel, a worktree or `.git` is not (`rm -rf build`, `rm -rf .git/rebase-merge`), nor is the toplevel's own bash glob (`rm -rf *`, which skips dot names). Not host-gated. On the PowerShell tool the same classes are refused for `Remove-Item -Recurse` (aliases `ri`/`rm`/`rd`/`rmdir`, prefixes `-r`/`-rec`) and for `cmd /c rd /s` / `rmdir /s` / `del /s` / `erase /s`, without loading the shared PowerShell classifier ([#4516](https://github.com/melodic-software/claude-code-plugins/issues/4516)). A `%NAME%` in a `cmd /c` line is judged as `$NAME`, a `bash -c` or `wsl` command line is judged as the Bash tool judges it, and a `pwsh` or `powershell` that a `cmd /c` line runs is walked as PowerShell ([#12386](https://github.com/melodic-software/claude-code-plugins/issues/12386)). Each statement is judged, including one after a newline and one inside a `{ }` scriptblock, a `( )` grouping or `$( )`, and a `Remove-Item` target that is a grouping is refused. `$env:NAME` and `${env:NAME}` are judged as the Bash lane judges a quoted `"$NAME"`: refused bare or followed only by `\` or `\*`, allowed with a named subpath (`$env:TEMP\build`). A target whose every `$` is literal (single-quoted or backtick-escaped) is also judged as the path it names, and a Win32 stream suffix such as `::$INDEX_ALLOCATION` as the directory before it; this only adds refusals, so a target refused when every `$` read as an expansion (`'$env:TEMP'`) is refused still ([#6626](https://github.com/melodic-software/claude-code-plugins/issues/6626)). A PowerShell delete run through another command is judged as the delete itself ([#9765](https://github.com/melodic-software/claude-code-plugins/issues/9765)): the string `Invoke-Expression` or `iex` runs (its `-Command`, or a string piped to it), the `-Command` or `-CommandWithArgs` text of `pwsh` or `powershell`, a `-EncodedCommand` decoded from base64 of UTF-16LE, the program and `-ArgumentList` of `Start-Process` (`saps`, `start`), a pipeline removal (`gci X \| Remove-Item`, `gci X \| % { $_.Delete() }`, through `Where-Object`, `Sort-Object` or a `Select-Object -First`) by the `Get-ChildItem` or `Get-Item` path that feeds it, and a .NET delete (`[IO.Directory]::Delete`, `[IO.File]::Delete`, `(Get-Item X).Delete()`) by its path argument. So `Start-Process cmd '/c rd /s /q C:\'`, `pwsh -Command 'Remove-Item -Recurse $HOME'` and `[IO.Directory]::Delete('D:\x', $true)` from a repository are refused, and `gci build \| Remove-Item -Recurse` passes. A removal fed by anything but such a listing is refused, and so are a grouping, array or call as a .NET delete's path and `.Delete()` on a grouping that is not one listing; an `-EncodedCommand` that is not literal base64 of printable ASCII text is denied. Not covered: a command that is not the first word of its statement (`$r = Remove-Item -Recurse C:\`), a comma list of `Remove-Item` targets, a here-string, a find action that runs its deleter through a launcher or a child shell (`-exec sudo rm`, `-exec sh -c 'rm …'`), the action command's own operands (`-exec rm -rf /x \;`), a symlink below a start point that `-L` or `-follow` makes find follow, find start points read with `-files0-from`, a `;` or `&&` between a listing and `xargs` (read as a pipe), `xargs` splitting a listed path at a blank or a quote (`-print0` with `-0` keeps it whole), an abbreviated rsync long option, the paths an rsync `--files-from` list names below a source, the options and paths a robocopy `/JOB` file supplies, a git alias that runs `worktree remove`, `git worktree remove` on the PowerShell tool, a script file an interpreter runs or one piped into its stdin, a deleter reached through an alias, a renamed import (`from os import remove`) or a path object's method (`Path(p).unlink()`), interpreter code on the PowerShell tool, decoded text carried to its sink through a variable or a file (`x=$(base64 -d f); eval "$x"`), a decoder this guard does not name (`openssl base64 -d`), an `iex` string or a `Start-Process` program or argument list held in a variable or built by a grouping or `@( )`, a `.Delete()` object held in a variable, `pwsh -File` and `pwsh -Command -`, the file `mv` or `Move-Item` overwrites at its destination, an output redirection (`> file`), a `Set-Content` of one file, a `find` action that runs `mv`, `truncate` or `shred`, a program a shell run from the PowerShell tool reads from stdin or a script file, any expansion-built command word but `$SHELL` and `$BASH`, a `%NAME%` in a `cmd /c` line whose name holds anything but letters, digits and `_`, and, from the Bash tool, `powershell -Command Remove-Item`, a command in a `cmd /c` line other than `rd`, `rmdir`, `del`, `erase` and `robocopy`, a delete after a `cd` on it, an `eval` of an unquoted substitution (`eval $(echo …)`), and a program a shell reads from a file or through a filter (`cat x.sh \| sh`, `echo x \| tr a b \| sh`). |
| **block-credential-read** | PreToolUse · Bash \| PowerShell | **Blocks** (exit 2). **Off by default**: `block_credential_read_enabled` turns it on | A command whose output is a credential: `git credential fill`, credential-helper `get`, `gh auth token`, `echo`/`printenv` of a token-shaped variable, `jq env` (every variable), an interpreter's inline code or heredoc (`python3 -c`, `node -e`, `ruby -e`, `perl -e`, `php -r`) reading `.git-credentials`, `.netrc`, `.env`, `.credentials.json`, `.docker/config.json`, `~/.ssh/id_*` or `~/.aws/credentials`, PowerShell `Get-Content` of one, and `jq` of the two JSON files. `cat`, `head`, `tail` and the Read tool on those files are left to native `Read()` deny rules, which `/guardrails:setup apply read-deny` prints. Presence checks such as `gh auth status` and `test -n "$GH_TOKEN"` pass. Escape: `block_credential_read_enabled` (off switch) or `block_credential_read_allow` (comma list of `credential-fill`, `gh-auth-token`, `env-echo`, `credential-file-read`). |
| **block-cross-domain** | PreToolUse · Bash \| PowerShell | **Blocks** (a `deny` decision on stdout, exit 0); a malformed map is reported to the user once per session | From a session whose `cwd` is in one identity domain, a command that names another domain's path, a read as much as a write, or puts another domain's identity marker in an identity position. From every session, in a domain, neutral or on a host with no map, a command that writes the machine's git identity: a `git config` with `--global`, `--system` or `--file <identity file>` that sets, adds, replaces or unsets `user.email`, `user.signingkey`, `user.useConfigOnly`, `credential.helper` (also `credential.<url>.helper`), `core.sshCommand`, `core.hooksPath`, `include.path` or an `includeIf` key, renames or removes the section holding one, or opens `--edit`; and a shell write to an identity file (a redirection, `tee`, `touch`, `truncate`, `rm`, `unlink`, `shred`, `mv`, the destination of `cp`, `install`, `ln`, `rsync` or `scp`, `sed -i`, `perl -i`, `dd of=`, and the PowerShell writers such as `Set-Content`, `Out-File`, `Remove-Item` and `Copy-Item -Destination`). An identity file is `~/.gitconfig*`, any `*.gitconfig`, and each path in the map's `identity_files` with every path below it. Reads pass: `--get` and the other `--get-*` forms, `--list`, `git config get` and `list`, the old form with a key and no value, and a command that only reads the file. The domains come from a machine-local map, `${CLAUDE_PLUGIN_DATA}/identity-domains.json`. Config shape: `domains.<name>` holding `roots` (absolute roots per OS, keyed `linux`, `macos` and `windows`), `owners`, `identity_markers` and optional `gh_config_dir` and `az_config_dir`, then top-level `owner_roots` (absolute directories per OS, each holding one directory per owner or flat `<owner>-<repo>-<slug>` trees), `identity_files`, `shared_exceptions` (entries `{"path": <dir>, "from": [<domain>], "to": <domain>}`) and `messages`. Only `domains` and each domain's `roots` are required, and an unknown key makes the map malformed. `/guardrails:setup apply identity-domains` writes it from the identity domains `/harness-ops:machine-profile` recorded, after you confirm, and asks for the owners, markers, `az_config_dir` and shared exceptions the profile lacks; you can also write it by hand. Keep it out of every tracked file. With no map the guard checks identity writes alone, and parses only a command whose text holds both `git` and `config`. With one, it compiles the map with `jq` into `identity-domains.cache` beside it once per change of the map or of `HOME`, classifies the session `cwd` into the domain whose path holds it (the longest path wins) or neutral, and tests the command text, quotes dropped, for each path and marker; only a command that names one is parsed. A domain's paths are its roots and, for each owner, `<owner root>/<owner>` for each of this host's `owner_roots`, or `~/src/github.com/<owner>` and `~/worktrees/github.com/<owner>` when the map gives this host none, plus any name there that starts with the owner and a `-` (of two listed owners the longest that fits holds it, an owner no domain lists reads as the listed one it starts with, a root above such a name is named as well, and a `cwd` such a name holds stays with any root or owner directory that holds it; the `-` only adds names, and so denies), matched in any case and spelled as written, as a Windows drive path with either slash or escaped backslashes, in the MSYS (`/c/...`), Cygwin (`/cygdrive/c/...`) and WSL (`/mnt/c/...`) forms of a drive path, or, below `HOME`, after `~`, `$HOME` or `%USERPROFILE%`. The deny reason names the session's domain and the others. A marker in a path's place never denies; from a `cwd` in a domain, a command is denied that puts another domain's `identity_markers` entry in an identity position: the URL or name of `git remote add` or `set-url`, the value of `git config` or `git -c` for `user.email`, `user.name`, the `author.*` and `committer.*` keys or `remote.<name>.url`, `git commit --author`, and an assignment to `GH_CONFIG_DIR`, `AZURE_CONFIG_DIR` or a `GIT_AUTHOR_*` or `GIT_COMMITTER_*` variable (`NAME=value`, `export`, `env`, PowerShell's `$env:NAME =`). That deny's reason names the identity position. Only `identity_markers` entries are matched there. Setup fills `gh_config_dir` from the profile but adds a marker only for each `--marker` you give it. The same marker anywhere else, a commit message or an `echo`, is allowed, and a marker the session's own domain also lists never denies. A domain's `gh_config_dir` and `az_config_dir` are matched against the directory each `gh` and `az` call runs with: the `GH_CONFIG_DIR` or `AZURE_CONFIG_DIR` the command sets for it (`NAME=value` before it or after `env`, an earlier `export`, `unset` or PowerShell `$env:NAME =`), else the one in the hook's own environment. From a `cwd` in a domain with a `gh_config_dir`, a `gh` call that does not run with it is denied; from a domain with none, which uses the default, a `gh` call that runs with another domain's is denied; `az` likewise. `gh --version` and `az --version` are exempt, and a directory compares in any case, with `~` or `$HOME` read as `HOME`. From a `cwd` in a domain with a `gh_config_dir`, a command that switches gh's account or removes `GH_TOKEN` is denied whatever `GH_CONFIG_DIR` it runs with: `gh auth switch`, `gh auth login` and `gh auth logout`, `unset GH_TOKEN`, `export -n GH_TOKEN`, `env -u GH_TOKEN` (also `-uGH_TOKEN` and `--unset=GH_TOKEN`), an assignment that empties it (`GH_TOKEN=`, PowerShell's `$env:GH_TOKEN = ''` or `= $null`), and PowerShell's `Remove-Item Env:GH_TOKEN`; a plain `gh` call, `gh auth status` included, is judged by the config-directory rule alone. From a neutral `cwd` nothing but an identity write is denied. A shared exception opens one directory of its `to` domain to sessions in its `from` domains, one way: from a `from` domain, a command that names the directory or a path below it is allowed when every other domain's path it names is inside the directory too and its text holds no `..`; any character right after the directory's name other than `/`, whitespace or a word-ending operator (`;&\|<>()`), such as a glob, brace or expansion (`shared*`, `shared{,-x}`) or one that continues a sibling's name (`shared+x`, `shared~x`), denies it too. A session in `to`, or in a domain `from` does not list, gets nothing from it. The `path` must be a path of `to` on this host, outside every domain nested there; one that is not, or an entry left as a plain string from the earlier shape, grants nothing, leaves the map well formed, and is named in a once-per-session notice that says to re-run setup. The telemetry envelope records `cwd` (`domain` or `neutral`), `form` (`prefilter-miss`, `not-named`, `own-domain`, `other-domain`, `identity-deny`, `config-deny`, `auth-deny`, `identity-write-deny` or `map-malformed`) and status `blocked` for a denied call, never a domain name; its `subject` is the command word, as in every guard's envelope. Declared gaps: a tree in a flat owner root whose name does not start with its owner, and a shared exception inside a flat tree, which grants nothing; and it reads command text, a deterrent and not a sandbox, so it does not see a computed path (a variable, a substitution, a path spelled in pieces), a script run by name, a heredoc body (even one a shell runs), a path relative to the cwd or a symlink into a root, nor an identity position, an identity write or a `gh` or `az` call inside a `bash -c` or `sh -c` operand. A malformed map, or no `jq` on the hook `PATH`, turns the whole guard off, the identity-write rule included. Kill switch: `block_cross_domain_enabled`. |
| **merge-guard** | PreToolUse · Bash \| PowerShell **and** `mcp__<server>__merge_pull_request` \| `mcp__<server>__enable_pr_auto_merge` | **Blocks** (exit 2) | A pull-request merge, auto-merge and merge-queue requests included, while the PR carries a hold label (`do-not-merge`, `pr-verify-failed`, `security: outside-actor` or one the tracker binding's `merge_hold_labels` adds, matched without case, refused as soon as the PR is read), any merge while that setting on the default branch is not a list of labels or its file, `docs/conventions/work-items.yaml`, does not parse, and a merge while it has an unresolved review thread (outdated ones included), a reviewer whose latest decisive review requests changes, or a failed check run or commit status on its head commit (only the newest run of each check by creation order counts, so a run a later run of the same check superseded does not block; a skipped or neutral run never supersedes a completed run with a real conclusion, though it does supersede a pending or cancelled one; a cancelled run is also superseded by a newer successful run of the same app, in another check suite, named `<name> (...)` (a skipped, neutral or failed leg does not clear it), since a matrix job cancelled before it expanded reports under its bare name, and an unrelated workflow's `<name> (...)` job in another suite clears it too, which the check-runs payload cannot tell apart; a check listed in `merge_guard_ignored_checks` as `<app slug>:<name>`, by default `github-actions:Merge,github-actions:merge`, the pr-merge lane's own job, is never judged, and one listed as `<app slug>:<name>@<owner>/<repo>:<base branch>` is not judged on a PR into that base of that repository only (the repository matched without case, the branch with case), and since a check run does not name its workflow, every GitHub Actions job named `Merge` or `merge` is ignored by that default; a failed run whose failure annotation says it was `superseded by full run <url>/actions/runs/<id> in flight on <head sha>`, as the contract-only ci-status does, does not count: that full run's run of the same check decides, and the check is pending until it exists; a failed `CI Status` whose only failure annotations are one `Process completed with exit code N.` line and its pr-verify hold line for this PR and head (`#<n>: pr-verify has no verdict on <sha> yet; ...` or `#<n>: pr-verify's status on <sha> is <state>; ...`, the state error, failure or pending), with no other check, thread or change request blocking, is the pr-verify wait below instead: `no-verify-pass`, or `verify-fail` on an unlifted FAIL, and once pr-verify has passed the head, or a trusted approval lifts its FAIL, `no-verify-pass` until `CI Status` re-runs on that; past the wait's 30 minutes it blocks as that failing check, as it does when a pr-verify read on that path fails); a pending check blocks an immediate merge but not an auto-merge or merge-queue request, which waits for checks by design. When nothing else blocks, a merge, auto-merge or merge-queue request of a PR pr-verify judges is blocked until a PASS or PASS-NOTES verdict exists at the PR's head or 30 minutes have passed since the head's last check finished (then it runs, with a notice that no verdict was read), read as `/source-control:pull-request merge` reads it (the `pr-verify-<pr>-<head>-pass` and `-pass-notes` artifact names, each also with the head-branch digest, from a successful pr-verify run on the default branch); the refusal names the head and says to wait for the verdict and retry. pr-verify judges a PR when the base branch has `.github/workflows/pr-verify.yml` and `merge.verify-authors` in its `docs/conventions/pr-pipeline.yaml` covers the author (`lane-or-owner` reads the base branch's trusted-actor list, or, when the base branch's `docs/conventions/source-control.yaml` sets `trusted_actors_source: standards`, `components/trusted-actors/trusted-actors.json` in the `<owner>/<repo>` its `standards_repository` names, at that repository's main commit; with no valid `standards_repository` the merge runs unchecked); a fork, a non-default base and a dependency-manager bot's PR are never judged and cost no read. A command that removes the `pr-verify-failed` label (`gh pr edit` or `gh issue edit --remove-label`, a REST `DELETE issues/{n}/labels/pr-verify-failed`, `gh label delete` or `gh label edit` of it, a REST `PATCH`, `POST` or `DELETE` of `labels/pr-verify-failed`, a GraphQL `removeLabelsFromLabelable`, `deleteLabel` or `updateLabel` naming it, or one whose label ids are not literal `LA_` ids) is blocked too: only a PASS at a newer head clears that label. A command that removes another hold label (the other labels in `hooks/merge-hold-labels.json`, plus `needs-human` and `needs-session`, matched without case; the tracker binding's `merge_hold_labels` is not read here) is blocked unless the whole Bash command is one lift of `do-not-merge`, `needs-human` or `needs-session` after its checks guard: `gh pr checks <N> [-R <repo>] --json name,bucket --jq 'all(.[]; .bucket=="pass" or .bucket=="skipping" or .name=="CI Status" or .name=="ci-status")' \| grep -qx true && gh pr edit <N> [-R <repo>] --remove-label <label>` (either check-name order, or either check name alone, is accepted too), or `gh api -X DELETE repos/<owner>/<repo>/issues/<N>/labels/<label>` as the lift with `-R <owner>/<repo>` on the check; a `do-not-merge` lift may instead first pass `gh pr view <M> [-R <repo>] --json state --jq '.state=="MERGED"'` (or `'.state=="MERGED" or .state=="CLOSED"'`), for the pull request the hold waited on. Any other hold label, a label named by an expansion beside a hold name, `gh label delete` or `gh label edit` of a hold, the same through the API (a REST `PATCH`, `POST` or `DELETE` of `repos/<owner>/<repo>/labels/<label>`, or a GraphQL `deleteLabel` or `updateLabel` whose `LA_` ids are read as for `removeLabelsFromLabelable`), a GraphQL or `curl` removal of a pull request's hold, a second removal in the command, and a PowerShell removal are blocked. Removing `needs-human` or `needs-session` from an issue passes: a `gh issue edit`, REST or `curl` removal of one reads `issues/<N>` once for each number it names to tell an issue from a pull request, in the repository and on the host `gh` would use. A `-R` value is read as `gh` reads it: `OWNER/REPO`, `HOST/OWNER/REPO`, or an `https:`, `http:`, `git:`, `ssh:`, `git+ssh:` or `git+https:` URL or a `git@<host>:` address, whose host loses a port, user info and a leading `www.` and whose path loses a leading or trailing `/` and a trailing `.git`, written apart from `-R` or joined to it (`-R=o/r`, `-Ro/r`, `--repo=o/r`). A value an expansion builds (`-R "$R"`, `-R $(cat r)`) is blocked, and so is one `gh` would not read as a repository, or whose owner or name holds anything but letters, digits, `.`, `_` and `-`. A github.com `issues/<N>` URL given to `gh issue edit` is read as that number in the URL's repository, and a `pull/<N>` URL is refused as the pull request it names; any other URL is refused. An issue removal that names no repository (no `-R` or URL, or `{owner}/{repo}` in a REST path), in a command that also runs `cd`, `pushd` or `popd` or names `GH_REPO` or `GH_HOST`, is blocked, since the read could go to another repository. So is a removal whose repository names no host, in a command that names `GH_HOST` or `--hostname`, since the removal could go to another host. When that read fails, a removal that names its repository, a REST or `curl` removal, and any removal under a GitHub rate limit are blocked; a `gh issue edit` removal that names no repository runs unchecked with a notice. A REST `DELETE` whose path or URL an expansion builds, and such a `PATCH` or `POST` whose path names labels or is an expansion alone, is blocked in a command that names a hold label. The `api.github.com` host of a REST URL is matched without case, with or without a port such as `:443`, a `#` fragment is dropped from the path, and `repositories/<id>/...` is read as the repository with that id (one extra read). In a `curl` call every word that names that host is judged, a header value included, and a call whose words name two different merges is blocked. A path with an empty, `.` or `..` segment (`//`, `/../`) that leads to a hold label, a whole label set or a merge route is blocked. A command that clears or replaces the whole label set is blocked too, since it lifts every hold without naming one: REST `DELETE` or `PUT` on `issues/{n}/labels`, a `PATCH` or `POST` of `issues/{n}` with a `labels` field (GitHub takes `POST` in place of `PATCH`, and `gh api` with a field, or `curl` with data and no `-G`, sends `POST` when no `-X` is given; a `-f`, `-F`, `--field` or `--raw-field` joined to its value counts), GraphQL `clearLabelsFromLabelable`, and `updatePullRequest` or `updateIssue` with `labelIds`, including one held in a variable, and a REST `PATCH`, `PUT` or `POST` with a `labels` field whose path an expansion builds (a `POST` to a path ending in `/labels` or `/issues`, which adds labels or opens an issue, passes). Not covered: a `PATCH` or `POST` whose body comes from `--input` or a file, and the GitHub MCP server's issue label edits. A `gh pr merge --admin` (or `--admin=<value>` other than a literal false) into a base branch that uses a merge queue is blocked, and an `--admin` value from an expansion is blocked, since it merges around the queue; the refusal says to arm auto-merge instead. The guard reads `isMergeQueueEnabled` over GraphQL, or, where GraphQL is refused or fails, a `merge_queue` rule in `rules/branches/<base>` over REST; that read sees a ruleset's queue but not one branch protection requires, so a REST answer with no `merge_queue` rule runs the `--admin` merge with a notice, as when neither read answers (a rate limit blocks it). Merge paths: `gh pr merge` with any flags (`--admin` and `--auto` included), a `PUT` to `repos/{owner}/{repo}/pulls/{n}/merge` or to the Claude Code cloud route `pulls/{n}/ccr/auto_merge` through `gh api` or `curl`, the `mergePullRequest`, `enablePullRequestAutoMerge` and `enqueuePullRequest` GraphQL mutations through `gh api graphql` (the endpoint also as a full `https://api.github.com/graphql` URL) or `curl`, and the GitHub MCP server's merge tools under any server prefix. PR state is read over REST; review-thread resolution, which REST does not expose, comes from GraphQL, every page, where it is served and from the cloud route `pulls/{n}/ccr/review_threads` where GraphQL is refused (Claude Code on the web). Fails open with a notice to both the user and Claude when `gh` is missing or unauthenticated, a read fails, or its 35 s read budget runs out (kept under the row's 60 s timeout). An unresolvable target fails closed: a `gh pr merge` or REST merge whose repo or PR number comes from a shell variable, `$(...)` or backticks, or a bare `gh pr merge` whose current branch cannot be read or has no open PR, is blocked with the fix of writing `gh pr merge <number> -R owner/repo` literally. So is a merge whose repository is not a plain `owner/repo` name, whose host `gh` is not signed in to (neither in its `hosts.yml` nor the session's `GH_HOST`; the guard sends that host nothing), or whose host only `GH_HOST` or `--hostname` in the command names. So is, on the Bash tool, a command whose text is merge-shaped (`pr merge` after a word that is `gh` or cannot be read, such as `g""h` or `$GH`, a `pulls/.../merge` route, a merge mutation name; prose such as "Gated PR Merge" is not) and holds a backtick bash would run (read from the parse tree; once a shell reads program text, such as `bash -c` or `eval`, or a here-doc body is kept, any backtick counts), unless that merge text sits only in fully quoted words (no `$`, backslash or backtick in double quotes) that a top-level `printf` or `echo` prints, or that the `--body` or `-b` of one `gh pr` or `gh issue` `comment`, `create`, `edit` or `review` posts, and every other command in the call, substitutions included, is a literal `echo`, `printf` or `cat` (each only writes to standard output, `printf` with the format limits below), `date` (prints the time), `true` (does nothing) or `cd` (changes directory); any other program, path or wrapper, an assignment, a redirect, a `$name`, `$((...))` or `$'...'`, a function, a loop or `if`, a `printf` whose first argument is not one literal word, could be an option such as `-v`, or holds a conversion other than `%s`, `%b` and `%%`, or a `\u` or `\U` escape (zsh evaluates the argument of a numeric conversion or a `*` width as arithmetic, which runs a substitution in it), and a `gh` word that is not plain text or is any flag but `--body`, `--title`, `--repo`, `--comment`, `-b`, `-t` or `-R` keeps it refused, and text inside `$(...)` or backticks or in a pipe always counts, a `pr merge` or REST merge route continued with a backslash-newline (write the merge on one line; the command is never rewritten), and a command holding more than one merge (run each merge as its own command). The merge-text test resumes its search right after each `pr` it finds, so a match that starts in printed text cannot hide a merge inside it, and past 128 matches it counts the text as merge-shaped. The backtick and backslash-newline tests skip the body of a quoted heredoc (`<<'EOF'`) fed to a program that is not a shell, such as `python3 - <<'EOF'` or `git commit -F - <<'MSG'`. A reply or comment whose double-quoted body holds an unescaped backtick around a merge command, such as `` --body "run `gh pr merge 42`" ``, runs that command and is refused the same way, in an inline `--body`, a `-f body=...` value or a `gh api graphql` query string alike; single-quote the body, or post it from a file with `--body-file <file>`, or `-F body=@<file>` for `gh api` (a GraphQL variable included), because the guard reads only the command line, never a body file's contents. The guard finds the `gh` group and subcommand the way `gh` does, past any flags written before them (`gh -R o/r pr merge 42`, `gh pr --body x merge 42`, `gh issue --remove-label <label> edit 42`), so those forms are judged as the plain form is; a leading flag whose arity it does not know is read both with and without a value, and either reading can refuse. So is a `gh` word before the group from an expansion when a later word is a literal `merge` or the command's text holds `pr merge`, a merge route or a merge mutation name (a group that a literal `for` list binds, as in `for k in issue pr; do gh "$k" ...; done`, is judged as each value, and one that stays unresolved still blocks an `edit` or `delete` of a hold label, with the words after it also judged as a `gh api` call, so `gh "$K" -X DELETE repos/o/r/labels/needs-human` is blocked), and a `gh pr` subcommand, a flag before one, or a `-X` method taken from an expansion on a merge route (`gh "$F" pr merge`, `gh pr $VERB`, `gh pr --body="$B" merge`, `-X "$M"`), a `gh api` or `curl` call whose endpoint, URL or a field comes from an expansion in a command whose text also holds a `pulls/.../merge` route (with a `PUT` or a method from an expansion) or a merge mutation name (`X='repos/o/r/pulls/5/merge'; gh api -X PUT "$X"`, `gh api graphql -f query="$Q"`), and a `gh pr merge` with no `-R` or URL in a command that also runs `cd`, `pushd` or `popd` or names `GH_REPO`, since it then merges outside the session's repository. A `-R HOST/OWNER/REPO` is read without its host (a host other than github.com goes to `gh api --hostname`), a quote-split `gh pr mer"ge"` is parsed, a branch name is percent-encoded into the lookup, and a 404 on a repo the command wrote is blocked instead of run unchecked. So is a GraphQL merge mutation whose PR cannot be resolved (an id from a variable or `$(...)`, or more than one id bound to `pullRequestId`), with the fix of passing a literal `PR_...` id. Only the id bound to `pullRequestId` is checked, never a `PR_...` in another field. In a Claude Code cloud session GraphQL is refused, so every GraphQL merge mutation is blocked there; use `gh pr merge <number>`. A `curl -T` / `--upload-file` to the merge route counts as a `PUT`. `gh pr merge --help` and `--disable-auto` are not merges. Not covered: a merge from a script (Python, Node) or the web UI, a merge run through a launcher (`env`, `timeout`, `nice`, `xargs`, `sudo`), a child shell (`bash -c`) or `eval` with no backtick, a command word from an expansion (`$G pr merge`), a `gh` group and subcommand that both come from expansions (`gh "$A" "$B" 42`, `X='label delete needs-human'; gh $X --yes`), a `gh label` subcommand from an expansion (`gh label "$E" needs-human`), a `gh api` method that comes with the group in one variable (`K='api -X DELETE'; gh $K repos/o/r/labels/needs-human`), a REST `DELETE` of a whole label set whose repository one expansion builds (`repos/$R/issues/42/labels`) or whose full URL or path is in a variable, a percent-encoded digit in a merge route's pull request number, a URL with user info given to `gh api` (`https://x@api.github.com/...`), a GraphQL endpoint reached through a `..` segment, a `curl` call that names a literal `api.github.com` URL and takes a second URL from an expansion, a `curl` call whose merge or label request is followed by `--next` and another method, a `curl` URL that uses curl's own `[...]` or `{...}` globbing, and arithmetic that re-evaluates printed text ([#22041](https://github.com/melodic-software/claude-code-plugins/issues/22041)); the org ruleset requiring conversation resolution is the server-side backstop. A merge pays five REST calls, plus one per failed check run (three at most) to read its annotations, measured at 3.0 to 3.6 s in a Claude Code cloud session, and, when nothing else blocks, one scope read (up to four more over REST where GraphQL is refused, and two standards reads when the repository opts in) and for a judged PR up to four artifact reads plus one per matching run; any other command pays one string test. Every readiness condition above lives in `hooks/merge-readiness.sh`, a copy of the script `/source-control:pull-request merge` runs before it merges, so the guard and the skill cannot disagree; a refusal points at that skill. A failed check clears only by passing or through `merge_guard_ignored_checks`. Escape: `merge_guard_enabled` (off switch; a saved value of the former `block_unresolved_pr_merge_enabled` key is not read, so the guard comes back on); `merge_guard_ignored_checks` (comma list of `<app slug>:<name>` checks never judged, or `<app slug>:<name>@<owner>/<repo>:<base branch>` for one base only; empty judges all). |
| **block-lane-pr-disable-auto** | PreToolUse · Bash | **Blocks** (exit 2) | Turning off auto-merge on a pull request the lanes App named by `block_lane_pr_disable_auto_app` opened (unset, a disable on any pull request a GitHub App opened is blocked, and one a person opened passes): `gh pr merge <n> -R <owner>/<repo> --disable-auto`, and the `disablePullRequestAutoMerge` mutation through `gh api graphql`. The pr-merge lane reads a disable by a `User` as the owner's veto and never arms that PR again, and a session runs under the owner's login. The block says to hold the PR with the `do-not-merge` label, which the lane disarms on and re-arms after by itself. The author is read with one `gh pr view <n> -R <owner>/<repo> --json author` call (a GraphQL `node` query for the mutation's `PR_...` id); a PR by any other author passes. A target it cannot read is blocked: a PR number, repo or node id from a shell variable, `$(...)` or backticks, a disable with no PR number or URL, one with no `-R` in a command that changes directory or names `GH_REPO` or `GH_HOST`, a mutation without exactly one literal `PR_...` id, and an author read that fails. Not matched: the PowerShell tool, a mutation read from a file, a command word from an expansion (`$GH pr merge`), a disable inside `bash -c`, `eval` or a wrapper such as `sudo`, and the web UI. With `gh` not on the hook's `PATH`, a target the guard can read passes unchecked. Escape: `block_lane_pr_disable_auto_enabled`. |
| **block-fix-request-post** | PreToolUse · Bash \| PowerShell **and** the GitHub MCP comment, review, issue and pull-request write tools (`mcp__github__add_issue_comment`, `pull_request_review_write`, and the rest named in `hooks/hooks.json`) | **Blocks** (exit 2) | An agent posting the PR-fix lane fix request: a line starting `PR-fix lane: please fix this finding`, any case, which the address-feedback lane (`FIX_REQUEST` in `.github/scripts/pr-unblock/address-feedback.mjs`) acts on with push credentials when someone with write access posts it. A local session posts with the owner's token, so only the owner posts it, typed in the GitHub UI ([#8438](https://github.com/melodic-software/claude-code-plugins/issues/8438)). Covers `gh pr\|issue comment\|review\|create\|edit`, a writing `gh api` (GraphQL only for a mutation), and `curl` with a body to a GitHub API route; the body is read inline, from heredocs, and from every `--body-file`, `-F k=@file`, `--input`, `-d @file`, `cat` or `<` file. A line after `>`, inside a fence, or a mention later in a line passes, as does a command that only reads or greps the phrase. Escape: `block_fix_request_post_enabled`; for sessions working in a repository, `fix_request_post: allow` (default `block`) in its `docs/conventions/guardrails.yaml` at the local `origin/HEAD`, which then applies to posts to any repository. |
| **block-github-post-content** | PreToolUse · Bash \| PowerShell | **Blocks** (exit 2) | A command that posts a secret or a hardcoded machine-specific path to GitHub: `gh pr\|issue comment\|review\|create\|edit`, a writing `gh api`, or `curl` with a body to a GitHub API route, bare or inside `bash -c`, `eval`, or a script wrapper's command after `--` (split on `+++`). Reads the same bodies as block-fix-request-post, through `lib/github-post/github-post-body.sh`, and runs the secret-pattern-detection and hardcoded-path-check pattern sets over them. A secret block names the pattern class, never the value. The path scan skips the whole command and the file paths it names, so a wrapper path or a `--body-file` operand is not judged. Under the Bash tool, an `--attach` operand is judged for paths by what gh can post from it (the text after its first `#` and its base name), so its source directory is exempt, except one whose alt text holds `/` or `\`, one the shell would expand, one that follows a dash flag without `=`, and a joined `--attach=<v>` whose preceding word the shell would expand, which are judged whole. Under PowerShell every `--attach` operand is judged whole, because PowerShell's argument passing to native commands can change what gh receives. A command that posts nothing passes. Escape: `block_github_post_content_enabled`; `secret_pattern_detection_enabled` and `hardcoded_path_check_enabled` turn off their half. |
| **block-body-format-violation** | PreToolUse · Bash **and** the GitHub MCP pull request and issue write tools (`create_pull_request`, `update_pull_request`, `create_issue`, `issue_write` with `method: create`) | **Blocks** (exit 2) | A `gh pr create`, a `gh pr edit` with a body, a `gh issue create`, or an MCP pull request create or update or issue create whose body breaks the format the target repository declares, naming what is missing or empty and the line to add. The format comes only from that repository, never from this plugin. Pull requests: the sections from `pr_body_required_sections` (a list, or the `briefing` or `summary-test-plan` preset; `none` requires no section), and the opener rule (the first non-blank line is a closing keyword such as `Closes #<issue>`, `Refs: #<issue>` or `Relates to: #<issue>`, or `No related issue: <reason>`) only where its `linkage_gate_uses_pattern` matches one of its `.github/workflows/*.yml` or `*.yaml` files. Issues: `issue_body_required_sections` maps each issue kind to its required headings, and the body must complete one kind: each required `##` or `###` heading present with an answer other than `_No response_`, where the answer runs to the next heading at its level or shallower, or the next heading the kind requires, and a deeper heading's own line is not an answer (its content is). An empty body completes no kind. A kind id must be a lowercase id (`^[a-z0-9][a-z0-9-]*$`); any other is skipped. The refusal names the closest kind. These keys and the switches `pr_body_format_gate` and `issue_body_format_gate` are read from the session checkout's tracked `docs/conventions/source-control.yaml` and its git-ignored `source-control.local.yaml`, which wins per key ([config-resolution](../source-control/reference/config-resolution.md)). A repository that declares no format for the post's kind is not judged. The checkout must be the target: a `-R`/`--repo`, a PR URL argument or an MCP `owner`/`repo` naming another repository, a command holding a `cd`, `pushd` or `popd`, a directory outside a git repository, the home directory, and a checkout with no `origin` remote are not judged. The body is read through `lib/github-post/github-post-body.sh`: `--body`/`-b`, `--body-file`/`-F`, a quoted `$(cat <<EOF ...)` or `$(cat file)`, and `--body-file -` fed by one here-doc. These pass unjudged: an inline body holding any other `$` or a backtick, a body-file path holding one, a body file that is missing or unreadable or named in a command that also writes a file (a redirect, `cp`, `mv`, `ln`, `install`, `rsync` or `tee`), a command over 16384 characters, PowerShell, `gh issue edit`, and an MCP issue update. Escape: `block_body_format_violation_enabled`; per repository, or per person in the git-ignored file, `pr_body_format_gate: false` or `issue_body_format_gate: false`. |
| **settings-write-ask** | PreToolUse · Write \| Edit \| NotebookEdit | **Denies** (a `deny` decision on stdout, exit 0), in every session (see [Owner-run commands](#owner-run-commands)) | A file-editing tool call aimed at a settings file Claude Code reads, in every permission mode; the reason tells the agent to hand the owner the change. Shell writes and files rendered into place are not seen. [Settings-write ask](#settings-write-ask) lists the files and the limits. Kill switch: `settings_write_ask_enabled`. |
| **connected-page-gate** | PreToolUse · Artifact | **Blocks** (a `deny` decision on stdout, exit 0) | An Artifact publish of an HTML page whose content security policy names a loopback `connect-src`: a connected page (built with `--connect`) works only on this machine and stays a local file. It reads the file content, so a connected page from any builder is caught, in `file_path` or in `files`. Every other Artifact call passes, as does a file it cannot read. It is not the approval-marker publish gate (#7956), and it does not cover `/visualization:present`'s `--argument artifact` flag. Kill switch: `connected_page_guard_enabled`. |
| **cli-flag-verify** | pre-PR check, `reference-verify` script, on `.md`, `.sh`, `.bash`, `.ps1`, `.psm1` | **Fails the check** (exit 1) | Hallucinated CLI flags: a `--flag` written as a command, on a line the branch adds, that does not exist in the binary's actual `--help` output. |
| **workflow-resilience-check** | PreToolUse · Workflow | **Advisory** (exit 0) | Workflow fan-out with no wave cap of its own: a script calling `parallel()` / `pipeline()` with no wave-cap throttle (`inWaves` / `inWavesPipeline`) and no retry wrapper (`agentRetry`), which risks a burst 529 under wide Opus fan-out. The runtime's own concurrency limit still applies ([workflows: Behavior and limits](https://code.claude.com/docs/en/workflows#behavior-and-limits)). Surfaces a one-line advisory via `additionalContext` that points at the workflow-authoring skill and names the overloaded-retry backoff ceiling variable with a link to its docs section, never blocks. **Opt-in. Default off since 0.20.0** (behavioral-class injector config-disabled per #2021; set `workflow_resilience_check_enabled=true` to enable). |
| **block-noncanonical-commit** | PreToolUse · Bash \| PowerShell | **Blocks** (exit 2) | `git commit -m` whose message holds a `$` or a backtick the shell expands before git sees it: double-quoted or unquoted in Bash (`$x`, `$(...)`, backticks), double-quoted in PowerShell (`$x`, and a backtick escape such as `` `f ``), and a PowerShell `@"` here-string. A newline alone is no hazard, so a plain message passes, multi-line included, and so do single quotes, fully escaped double quotes, Bash `"$(cat <<'EOF' ... EOF)"` and a PowerShell `@'` here-string; `-F -` / `--file -` is always safe. Exempt: `--amend`, `-C`/`-c`/`--reuse-message`/`--reedit-message`, `--fixup`/`--squash`, `-F <path>`, and any commit taken while a merge/rebase/cherry-pick/revert is in progress. Resolves `bash -lc` wrappers and git aliases (inline `-c` and persisted config alike). |
| **block-convention-violation** | PreToolUse · Bash \| PowerShell | **Blocks** (exit 2) | A commit subject or `gh pr create --title` that violates the team-tracked convention pattern declared in `docs/conventions/source-control.yaml`, else the folder-form `docs/conventions/source-control/commit-convention.yml`. Where the team tracks no `subject_pattern`, commit subjects are checked against the operator's own in a git-ignored `docs/conventions/source-control.local.yaml`, never merged with a team pattern; PR titles never read it. No tracked or personal pattern means no enforcement. Same exemptions as `block-noncanonical-commit`, plus a subject that opens the way git writes one: `Merge`, `fixup!`, `squash!` or `amend!` and a space, or `Revert "` or `Reapply "`, the prefixes the `commit-msg-convention.sh` git hook skips, when the command holds a single heredoc. |
| **flag-commit-pr-skill-bypass** | PreToolUse · Bash \| PowerShell | **Advisory** (exit 0) | Any `gh pr create`, bypassing this marketplace's own `/source-control:pull-request` skill. Only fires when the `source-control` plugin is enabled for the session at user, project or local scope (see Skill-availability gating under Consumer seams), and is silent otherwise. Surfaces via `additionalContext` once per session and agent, never blocks. **Opt-in. Default off since 0.20.0** (behavioral-class injector config-disabled per #2021; set `flag_commit_pr_skill_bypass_enabled=true` to enable). |
| **warn-plugin-cache-walk** | PreToolUse · Bash \| PowerShell; PreSkillShellCommand | **Advisory** (exit 0, `additionalContext`, no permission decision) | A recursive search that walks the whole plugin cache: `grep`, `egrep` or `fgrep` with `-r`, `-R` or `--recursive`, `rg`, `find`, or `du`, as the command word (after `timeout`, `nice`, `env` and similar wrappers), with a path operand (for `grep` and `rg` not the pattern, for `find` only a start point) that is the `.claude/plugins` directory, its `cache`, or a marketplace or plugin directory in the cache, rather than a `<marketplace>/<plugin>/<version>` directory (a glob in one of those three places counts as unscoped). The path also matches as `$CLAUDE_CONFIG_DIR/plugins`, with backslashes, and in any case. A `find` with `-maxdepth` 4 or less passes. The warning points at the Grep or Glob tool rooted at the plugin's `installPath` and at `timeout` on shell walks: an audit's subagents running such walks left grep processes with no parent on a Windows host when the Bash tool timed out. The cache layout is internal and undocumented, so the match is loose, and the warning says so. Pure bash string tests, no process started. Not matched: a walk after `cd` into the cache, a path built in a variable, and a walker behind a launcher it does not know. Kill switch: `warn_plugin_cache_walk_enabled`, on by default. |
| **skill-reference-verify** | pre-PR check, `reference-verify` script, on `.md` | **Fails the check** (exit 1) | A `` `/plugin:skill` `` reference in markdown that does not resolve. Only fires inside a marketplace repo (a `plugins/*/` holding a `.claude-plugin/`, `.codex-plugin/` or `.cursor-plugin/` manifest), and only for a plugin that repo's own manifests own. A reference to another marketplace is left alone. Resolves through manifest and frontmatter `name`, so a renamed directory still matches. |
| **stale-path-verify** | pre-PR check, `reference-verify` script, on `.md` | **Advisory**: printed, the check passes (exit 0), since a citation can be correct as written (a deletion record) | A repo-relative path cited in a markdown inline code span that this repo's own history shows was **deleted** and that is gone from the branch tip's tree. The gate is provenance, not absence: the exact path must appear in `git log HEAD --no-renames --diff-filter=D --name-only`, so a path belonging to a consuming project's tree, an example, or a plan is never adjudicated. Names the surviving file when exactly one tracked path now carries that basename. Link destinations are out of scope. |

The blocking guards feed their stderr message back to Claude as
actionable fix guidance. The three advisory PreToolUse guards
(`workflow-resilience-check`, `flag-commit-pr-skill-bypass`, `warn-plugin-cache-walk`) surface their findings
through `additionalContext` and always allow the operation; `stale-path-verify` prints
its findings on stderr in the pre-PR check and lets it pass. `block-cross-domain` blocks through a PreToolUse
`deny` decision on stdout and exits 0, so Claude reads its reason from that decision,
which names the domains a path belongs to, the identity position, the config directory or the identity write; it speaks to the user only
when it cannot run its checks (a malformed map; a missing `jq`, the plugin's shared jq
notice). `connected-page-gate` and `settings-write-ask` deny the same way.

### Git hooks

Three checks run as git hooks, so they cover every commit and push in the
repository, from Claude, a person, an IDE or another agent, and report at commit or
push time rather than after each edit. `/guardrails:setup apply install-git-hooks [scope=local|shared]`
registers them with the repository's hook manager (lefthook, husky or plain git
hooks) under the check-placement convention's contract
(`docs/contracts/check-placement/README.md` in the marketplace repository): local
scope is this clone only. Shared scope with lefthook adds one `remotes:` entry to the
committed `lefthook.yml`, so every clone runs the hooks from this marketplace repository's
`main` branch (`git-hooks/lefthook-remote.yml`), refetched hourly, so whoever can merge to that
`main` runs code in every such clone within an hour, with its user's privileges and git
credentials. With husky or plain hooks it commits copies under
`.githooks/guardrails/`. A clone whose fetched remote no longer parses (every commit and
`lefthook install` then fail with a YAML error) recovers, once the fix is on `main`, with
`rm -rf "$(git rev-parse --git-path info)"/lefthook-remotes/claude-code-plugins-* && lefthook install`.
Each entry blocks only on what the commit or push adds. A clone that does not want an
entry declines it through `/guardrails:setup` (`install.mjs decline --entry <name>`),
which also removes the entry's registration when it is already installed. Every entry
starts under `sh` and never starts a `bash` by name, which on Windows can be System32's WSL
launcher; `commit-msg-convention` and its resolver are POSIX sh throughout, so they need no
bash beside git's sh.

| Entry | Event | What it checks |
|-------|-------|----------------|
| `commit-msg-convention` | commit-msg | The subject against the team-tracked `subject_pattern` in `docs/conventions/source-control.yaml`, else the folder-form `docs/conventions/source-control/commit-convention.yml`, the pattern `block-convention-violation` reads; where the team tracks none, the operator's own in a git-ignored `docs/conventions/source-control.local.yaml`. No tracked or personal pattern, no enforcement. |
| `pre-commit-content` | pre-commit | Secrets and machine-specific paths on the lines the commit adds (for a merge, the lines its conflict resolution adds against every parent), with the same pattern libraries and path exemptions as `secret-pattern-detection` and `hardcoded-path-check`, so a file a shell command or script wrote meets the same checks as a Write. It also skips path findings, never secrets, in each path listed in the repository's `docs/conventions/guardrails-content-exempt.tsv` as read from the default branch (`origin/HEAD`), never the index or work tree, so a change cannot exempt its own lines: one `path<TAB>reason` row per file, or per directory with a trailing `/`, `#` starting a comment. No `origin/HEAD` or no file exempts nothing. A file over 1 MiB is not read: the check names it on stderr, asks you to check it by hand, and passes. |
| `pre-push-content` | pre-push | The same scan as `pre-commit-content` (it shares that entry's `git-hooks/content-scan.sh`), on every pushed ref, for commits that check never judged: made before the hooks were installed, by a tool or clone without them, or rebased or cherry-picked in. Each pushed commit is judged on the lines it adds to its parent, so a secret one commit adds and a later commit removes still fails the push, which would publish it in history; a merge is judged on what it adds against every parent. A new branch starts from its merge-base with the default branch, and commits a remote-tracking ref already holds are not judged again. Each finding names its commit, and the fix is to rewrite that commit. |

`git-hooks/reference-verify.sh` is not a git hook entry: at about 10 s on a 44-file change it is
over the 3 s push budget. `/source-control:pull-request` runs it in the pre-PR check, once per
head, and this marketplace's CI runs it in its Lint Repo job, both as `reference-verify.sh --base <default branch>`,
as `scripts/check-affected.sh` does. It runs `cli-flag-verify`, `skill-reference-verify`
and `stale-path-verify` on the lines the branch adds from its merge-base with that ref, pushed
commits included, through one `hooks/run-guards.sh --batch` process per range. It skips files in
a `samples/` folder below an `evals/` folder, which hold recorded model output. A cli-flag or skill-reference finding fails the
check; a stale-path finding is printed and the check passes. A file whose verifier input it cannot
build or whose verifier run fails, or a branch tip it cannot check out, is reported as a finding and
fails the check, since it went unchecked; so does a missing `hooks/run-guards.sh`. Needs `jq`; the scanned binaries follow
`CLAUDE_PLUGIN_OPTION_CLI_FLAG_VERIFY_BINS` and `CLAUDE_PLUGIN_OPTION_CLI_FLAG_VERIFY_SKIP_BINS`
when set in the environment. A cli-flag finding is unverified, not proven wrong, so its failure
names the way out: `git config checks.guardrails.reference-verify.declined true`. That key
clears this clone only, every worktree of it and all three verifiers; a CI job that runs this script
reads no clone setting and still fails a flag whose binary its runner has. `git -c
checks.skipmissing=jq` skips it only while `jq` is missing. Given refs on stdin as git passes a
pre-push hook, it judges only commits the remote's tracking refs lack.

A clone that installed the retired `reference-verify` entry keeps running it at pre-push.
`/guardrails:setup check` reports its files in `.git/hooks/` (from a linked worktree too) and in
a shared `.githooks/` as retired conventions `guardrails-r005` to `guardrails-r024`, and
`/guardrails:setup apply` removes each one you confirm; commit the `.githooks/` removals so other
clones get them. Remove by hand what those records do not
cover: a `guardrails-reference-verify` job in `lefthook.yml` or `lefthook-local.yml` and a
`.husky/pre-push` line that runs `reference-verify.sh`, both before the script; and, under
`.githooks/local/` or another `core.hooksPath`, the `pre-push.d/guardrails.reference-verify`
marker, then `guardrails/reference-verify.sh` and the eight assets beside it: `run-guards.sh`,
`abort-boundary.sh`, `hook-utils.sh`, `cli-flag-verify.sh`, `skill-reference-verify.sh`,
`stale-path-verify.sh`, `verify-cli-flag.sh` and `cli-flag-cache.sh`. A lefthook remote drops the
job on its next fetch.

### Settings-write ask

The `settings-write-ask` checkpoint returns `permissionDecision: "deny"` when a **file-editing
tool call** (`Write`, `Edit`, `NotebookEdit`) targets a Claude Code settings file, in every
session and permission mode, so no settings edit waits on a prompt nobody may answer. The reason
tells the agent to show the owner the file and the exact change to make themselves. It matches
only the settings files Claude Code reads: `settings.json` in the user settings directory
(`CLAUDE_CONFIG_DIR`, else `~/.claude`), `settings.json` and `settings.local.json` in `.claude/`
under the project directory or the session's working directory, `settings.local.json` at the main
checkout's root, plus `managed-settings.json` and `managed-settings.d/` drop-ins in the managed
system directory. A fixture or example named `.claude/settings.json` elsewhere is not matched.
Kill switch: the `settings_write_ask_enabled` plugin option.

- **Pointer:** where Claude Code keeps each settings file:
  [settings § Settings files and who they affect](https://code.claude.com/docs/en/settings#settings-files-and-who-they-affect)
  and
  [§ Where Claude Code keeps the local file in a git repository](https://code.claude.com/docs/en/settings#where-claude-code-keeps-the-local-file-in-a-git-repository);
  for managed files,
  [managed settings § Where each mechanism stores the policy](https://code.claude.com/docs/en/managed-settings#where-each-mechanism-stores-the-policy).
- **As of:** 2026-10-11.
- **Recheck trigger:** any of these sections moves a settings file or adds one.

It is a checkpoint, not a guarantee: `disableAllHooks` turns it off with every other hook.

- **Pointer:** [settings reference § `disableAllHooks`](https://code.claude.com/docs/en/settings-reference#disableallhooks).

**What it does not see.** The checkpoint matches tool names and file paths, not the file on
disk. These routes change a settings file without a deny:

- A write through the shell: a redirect, a heredoc, `sed -i`, `cp`, `tee`, or a script run by
  `Bash` or `PowerShell`. None of them passes through a file-editing tool.
- A tool that renders configuration into place from a source elsewhere, such as a dotfile manager
  applying a template or symlink. That write is a legitimate action by another program, inside the
  session or outside it.

Claude Code's `ConfigChange` hook event fires on a settings change whatever wrote the file, but it
reacts after the write rather than asking before it. That is a different control from this one,
and this plugin does not register it.

- **Pointer:** [hooks § ConfigChange](https://code.claude.com/docs/en/hooks#configchange) and
  [§ ConfigChange decision control](https://code.claude.com/docs/en/hooks#configchange-decision-control);
  for what a PreToolUse matcher filters on,
  [hooks § Matcher patterns](https://code.claude.com/docs/en/hooks#matcher-patterns).

**Decision (#3864): the claim is narrowed, and the hook is not widened.** Adding the shell lane
would put an always-on `Bash|PowerShell` hook under the
[hook-budget](../../docs/contracts/hook-budget/README.md) ceiling on every shell call in every
consumer. It would recognize a settings write only by guessing from the command string, and it
would still miss the render-into-place route. So even after paying that cost, the checkpoint could
not honestly claim every settings write. `/context-budget:audit fix` edits project settings
through a file-editing tool, so the checkpoint covers that write path.
Treat a future audit that finds this gap as re-filing it, not as a new defect.

The registration carries no `if` filter, so the hook process spawns on every matched write and the
script decides. An `if` gate was evaluated for this row and rejected. A probe on Claude Code 2.1.285
on Windows (2026-09-30) found that in a hook `if`, an `Edit(...)` rule does not match a Write tool
call at any path tested, inside or outside the working directory. `Write(...)` and `Edit(...)`
rules each match absolute paths outside cwd for their own tool, under every form tested: the
home-relative `~/`, the root-anchored `//`, the drive-letter spelling, the root-anchored recursive
glob, and an unanchored `*.json`. An earlier probe on 2.1.258 (2026-09-02) attributed the skipped
rules to the path; on 2.1.285 the path is not the cause, and 2.1.258 was not re-probed. Permission
rules differ: there, an `Edit` rule covers every built-in file-editing tool. One `Edit(...)` gate on
this `Write|Edit|NotebookEdit` row would therefore drop every Write silently, which is the opposite
of what the checkpoint exists to do. The row stays unconditioned; splitting it into a gated row per
tool needs its own probe, and NotebookEdit was not probed.

- **Pointer:** [hooks § Common fields](https://code.claude.com/docs/en/hooks#common-fields) (`if`
  uses permission rule syntax) and
  [permissions § What `Read` and `Edit` rules cover](https://code.claude.com/docs/en/permissions#what-read-and-edit-rules-cover).
- **As of:** 2026-10-29.
- **Recheck trigger:** a Claude Code release note saying a hook `if` `Edit(...)` rule matches Write
  tool calls. Re-probe before gating this row.

### Enforceability tiers

Most guards are **deterministic**. Their oracle is a mechanical test with no
judgment step. Two checks are **detect-then-judge**, where the oracle is mechanical but
the conclusion is a human verdict, never an auto-fix: `skill-reference-verify`,
because globbing a plugins tree is exact only inside a marketplace repo that owns
the referenced plugin; and `stale-path-verify`, because a path may be cited
deliberately as a deletion or completion record and be correct exactly as
written. `cli-flag-verify` is deterministic in its oracle, and because a written
claim can be deliberately forward-looking, its push failure names the way out: decline the entry.

`stale-path-verify` detects **staleness, not hallucination**. An invented path was
never in the repository, so it never enters the deleted-path set and the guard
stays silent by construction. Separating a hallucinated path from a correctly
documented consumer-tree path needs a signal a repo-root oracle does not have.
Both kinds of path are absent locally
and conventionally shaped, so that class is deliberately
out of scope until such a signal exists.

### Scope notes

- **Hook-manager coverage.** `block-no-verify` recognizes the disable env-var
  prefixes of a configurable manager set: `lefthook`, `husky`, `pre_commit`,
  and `simple_git_hooks` by default (`LEFTHOOK=0`, `HUSKY=0`, `PRE_COMMIT_*=false`,
  `SIMPLE_GIT_HOOKS=0`, …). Extend or narrow it with the
  `block_no_verify_hook_manager_prefixes` userConfig option (see Consumer seams).
  Independent of that set, the manager-agnostic `--no-verify` / `-n` and
  `core.hooksPath=` checks catch bypasses regardless of which manager runs the
  hooks.
- **PowerShell env assignment and same-command alias.** On the PowerShell
  lane, `$env:LEFTHOOK=0`, `Set-Item env:HUSKY 0` and `si env:HUSKY 0` block when
  the same command also runs `git commit` or `git push`, over the same prefix
  set, with `-Path`/`-Value` in any order. In either lane,
  `git config alias.NAME '<value with --no-verify / -n>'` followed by
  `git NAME`, or `git -c alias.NAME='<value>' NAME`, in the same command
  blocks. A `--config-env` alias blocks. Known residuals: an alias
  defined by an earlier command or in a config file is not seen, so a later
  `git NAME` commits without the flag being judged; and a PowerShell comment
  holding an assignment (`# $env:LEFTHOOK=0`) beside a commit still blocks,
  because comments are not stripped.
- **PowerShell that bash cannot parse.** `block-cross-domain` reads a
  PowerShell command through the same bash parser, so when the command names
  `gh`, `az`, a root or an identity marker and shfmt cannot read it as bash, the
  guard refuses it (exit 2, `got no parse`). Three common idioms hit this:
  `$env:GH_TOKEN = (gh auth token)`, `$env:GH_TOKEN=(Get-Content tok)` and
  `$a = @('x'); az account show`. A command the guard cannot parse is refused,
  not allowed unchecked. Run the command through the Bash tool instead, or write
  it so it parses: assign the value first
  (`$t = gh auth token; $env:GH_TOKEN = $t`) or drop the `@( )`
  (`$a = 'x'; az account show`).
- **Argv-grammar-faithful matching (and its residual).** `block-no-verify` and
  `block-dangerous-git` share one parser (in `hooks/hook-bash-parse.sh`, `hooks/hook-shell-words.sh`, and `hooks/hook-git-parse.sh`)
  that parses the command the way the shell builds argv, segmenting on
  unquoted operators and tokenizing each segment honoring `'…'`, `"…"`, `$'…'`
  (ANSI-C), and backslash escapes. Flags and pathspecs are matched on parsed
  argv words across quoting, escaping, wrappers (`env -i git …`, `nice git …`,
  `sudo -u x git …`), and git global options (`git -C <dir> commit …`), so a
  `--no-verify` inside a quoted `-m` value stays a message, quoted prose never
  fires, and `checkout .github/x` never matches `checkout .`. The parser does
  **not** evaluate shell variable / command substitution (`$VAR`, `$(…)`,
  `$IFS`). A determined author can construct an expansion-based bypass. An
  inline env prefix (`HOOK_..._ENABLED=false git push -f`) does **not** disable
  a hook. The prefix reaches only the spawned git process; disabling requires
  settings-level env (the settings.json write is the residual trust boundary).
  **These are friction guards against accidental/casual bypass, not a
  sandbox.** (A command longer than 16 KB is not parsed and is blocked
  fail-closed.)
- **`wsl` / `wsl.exe` is read like `bash -c`** (since **0.38.11**). It runs its
  command line inside a Linux distribution, so every guard that re-parses a
  `sh -c` operand (`block-no-verify`, `block-dangerous-git`,
  `block-noncanonical-commit`, `block-convention-violation`,
  `block-root-delete-target`) re-parses that command line too: `wsl git reset
  --hard`, `wsl.exe -e git reset --hard` and `wsl -d Ubuntu -- rm -rf /` block.
  `wsl`'s run options (`-d`, `-u`, `--cd`, `--shell-type`, `--`) and a leading
  `~` are stepped over, as is an option it does not know. Without `-e` /
  `--exec` wsl hands its raw Windows command line to `$SHELL -c`, so the words
  are rebuilt the way Git Bash builds that line: a word with whitespace is
  double-quoted, so `wsl bash -c 'git reset --hard'` blocks while
  `wsl 'git status && git clean -fd'` is one command word to the distro shell.
  With `-e` each word stays one argv word. On the
  PowerShell tool `wsl` is a launcher, so it reaches the fail-closed sink with
  `Start-Process`, `pwsh` and `cmd`. Not covered: `block-windows-drive-tmp` and
  `block-exported-msys-pathconv` do not re-parse a `-c` operand at all, and
  `block-root-delete-target` judges a relative target from the payload `cwd`,
  not from `wsl --cd`.
- **`block-dangerous-git` scope boundaries (not bypasses).** Three cases are
  often filed together; only one is a live bypass (#2151 item A, inherited
  `--git-dir`/`--work-tree` in a `!` alias body). The other two are
  **documented limits** of static argv matching:
  - **Shell `cd` relocation.** `cd <other-repo> && git push …` runs the
    push from a directory no `-C`/`--git-dir` names. Evaluating it requires
    arbitrary shell word expansion, which this guard deliberately does not
    do.
  - **False block from a non-repository base.** When the session root is
    not itself a repository, a shell `cd` into a repo and a pinned
    `--force-with-lease` can be blocked because the width probe cannot
    resolve a repository at the guard's computed base. That is fail-closed
    scope, not a bypass.
- **Forced `git clean` has one owner: `block-dangerous-git`.** It blocks a
  forced clean outside the exceptions its row lists (a dry-run flag, a clean
  wholly under the temp directory, the `clean-force` allow-list entry).
  `block-root-delete-target` has no `git clean` arm and never judges a clean's
  target, so one guard decides the command and a clean is never allowed just
  because its target sits inside the session's tree.
- **`block-root-delete-target` stays active alongside Claude Code's native `rm`
  checks.** Claude Code's built-in recursive-delete guard
  ([changelog 2.1.347](https://code.claude.com/docs/en/changelog#2-1-347),
  [permission-modes](https://code.claude.com/docs/en/permission-modes)) overlaps
  root and home `rm` targets without replacing this hook one-for-one. This guard
  remains a hard deny (exit 2) across every permission mode (including auto and
  bypass modes), enforces outside-allowed-roots targets and protected trees
  (`.git`, repository and worktree roots, `~/.claude`, `.work/reaped`, custom
  protected trees), covers non-`rm` deleters (`find`, `rsync`, `robocopy`, `mv`,
  `truncate`, `shred`, `dd`, PowerShell, interpreter deleters, and decoder
  sinks), and protects CLIs older than the native check.
- **A NUL byte in the payload blocks, whatever the command says.**
  `block-no-verify` and `block-dangerous-git` refuse any payload whose read
  fields carry a NUL, before they look at the command at all, including one
  that leaves no command text behind. The reason is that the text a guard can
  read is not dependably the text that would run: two behaviors were measured
  and they disagree. bash **discards** a NUL while parsing a command it reads,
  and Node's `child_process` **refuses** a NUL-bearing string outright.
  Which of them, if either, a hook payload reaches has not been traced. Refusing
  is the one verdict correct under all of them, and needs no such trace. A NUL is
  treated as malformed input rather than as an exotic-but-valid command. Under
  the dispatcher every guard that refuses it shares one deny reason, so the
  refusal is printed once per call; so are the jq-missing denial, a shared git
  alias refusal and the PowerShell unparsable-command message.
- **Read-only git inside PowerShell grouping passes; anything else in it is
  refused.** A PowerShell command carrying a construct the git guards cannot
  tokenize (`{}` / `()`, a backtick, `--%`, a subexpression) goes to a
  fail-closed sink. `block-dangerous-git` lets it through when every git
  invocation is a built-in interrogator (`status`, `log`, `show`, `diff`,
  `rev-parse`, `ls-files`, `remote` alone or `remote -v`, `remote show`,
  `stash list`, and similar), optionally behind `-C <path>`, so
  `foreach ($d in 'a','b') { git -C $d status; git -C $d log --oneline -3 }`
  runs. A `-c` override, `--exec-path`, a computed or obscured subcommand, an
  alias, `fetch`, `grep` or any mutating verb keeps the whole command blocked,
  as does an environment write the guard cannot prove has a plain literal
  target: `Set-Item`, `New-Item` or `Set-Content` with a path that is computed,
  held in a variable, splatted or piped in, an `Env:` provider path, a
  `$env:NAME` assignment, a static .NET call or any method call
  (`SetEnvironmentVariable`, `InvokeMember`, `.Invoke(`), `ForEach-Object
  -MemberName`, or a function, filter or alias definition. Dynamic invocation,
  launchers and here-string shapes block as before. The scan reads syntax, so a
  name split in pieces is refused too; it does not read code in a file. A
  blocked loop runs once unrolled into flat statements (`git -C <path> status;
  git -C <path> log --oneline -3`)
  ([#4236](https://github.com/melodic-software/claude-code-plugins/issues/4236),
  [#4235](https://github.com/melodic-software/claude-code-plugins/issues/4235)).
- **Some PowerShell here-string shapes are refused with no allow token.** A
  confirmed here-string opener whose line prefix holds a quote, backslash or
  backtick (`Set-Content -Path "f.txt" -Value @'`, `Set-Content C:\tmp\f.txt @'`),
  a `<#` block comment earlier in the command, an orphan closer (`"@` or `'@` at
  column zero with no confirmed opener, including after a trailing-space opener),
  and any bare CR (including a trailing one) are each refused in all five blocking
  guards, and no allow token clears them. Rewrite with the opener alone on its own
  line and LF or CRLF line endings.
- **A shell write is checked at commit time, not when it runs.** The Write and
  Edit content guards (secret patterns, hardcoded paths) see only those tools.
  A file a shell command, a script or an interpreter writes reaches them at
  commit time instead, through the `pre-commit-content` [git hook](#git-hooks),
  or through an equivalent CI check.
- **Every hook says so when it could not run.** A hook has three outcomes,
  not two: allow (exit 0), block (exit 2), and could-not-run. Every registered
  hook and the dispatcher install the shared abort boundary
  (`hooks/abort-boundary.sh`, #3528) right after their first line. It passes
  the statuses the hook chooses through untouched and turns any other exit (an
  unbound variable under `set -u`, a helper that stopped existing, a
  `hook-*.sh` library module that failed to load, a secret-pattern `grep` that
  failed) into a one-line "guard did not run"
  notice naming the hook and the status, on stderr and as a `systemMessage`
  for the user (the model cannot fix a hook), then exits with the posture
  the hook declares beside its install. Every hook currently declares
  **fail-open**: the tool call proceeds exactly as it did before this boundary
  existed, and the notice is the only change. Before it, such an abort exited
  with a bare status, usually 1, which Claude Code treats as a non-blocking
  error with nothing to show; a blocking guard enforced nothing and nobody was
  told. Flipping a hook to fail-closed (deny the call when the guard could not
  check it) is the one word `closed` on its install line; the contract test
  reads the registered set from `hooks.json`, so a hook added without the
  boundary fails it. A repository or user can make chosen guards deny on a
  crash without that edit: the `deny_on_crash` setting names them, in the
  option or in the team file (see `deny_on_crash` under Option details). A
  named guard that crashes exits as a block, and its notice says the call was
  denied and how to take the guard off the list. The default names none, and
  the setting is read only when a guard crashes, so a call that does not crash
  starts no extra process.
- **The Bash row fails open on a guard's crash.** An internal script error
  exits 0 so a defect on this hottest-path row cannot freeze the session, with
  the user notice so the allow is not silent. A guard named in `deny_on_crash`
  denies instead. Stdin timeout and a NUL payload still fail closed. The row sets `"onFailure": "block"`, so on Claude Code
  2.1.295 or later a handler killed at its 60s `hooks.json` `timeout` denies
  the call; an older client lets it proceed. Pointer:
  <https://code.claude.com/docs/en/hooks#block-the-action-when-a-hook-fails>.
  As of: 2026-10-30. Recheck trigger: that section changes what a timed-out
  `PreToolUse` command hook does to the tool call. The plugin also keeps the
  row far from that bound, so a slow command gets the guard's own reason: the command
  tokenizer is linear in the command's length, one parse serves every guard,
  and a command over `MAX_COMMAND_LEN` is refused by the first guard that
  carries the ceiling before anything tokenizes it (#4528).
- **A dispatcher that ends without a verdict denies the call.** Every guard
  row passes `hooks/exec-bash.mjs --fail-closed --require-verdict` (#7681).
  `--fail-closed` denies a signal or any exit other than 0 and 2. Under
  `--require-verdict` the launcher names a marker file in
  `EXEC_BASH_VERDICT_FILE`, `run-guards.sh` writes it as its last action at
  each deliberate exit, and an exit 0 with no marker is denied: Windows Git
  Bash reports a crashed bash (a stack overflow, 0xC0000005) as exit 0 with
  empty output, which without the marker would read as an allow. An abort in the dispatcher's
  own code writes no marker either, so it is denied too. A guard's own crash
  still settles through the boundary above, and the chain finishes with its
  verdict.
- **The content guards cover the GitHub MCP write lane; the scope is exactly two
  tools.** `secret-pattern-detection` and `hardcoded-path-check` inspect
  `mcp__github__push_files` (every entry of its `files` array, not just the
  first) and `mcp__github__create_or_update_file`, and, since **0.37.1**, the
  same two tools from a plugin-bundled GitHub server, matched as
  `mcp__plugin_<plugin>_github__<tool>`. Pointer:
  <https://code.claude.com/docs/en/hooks#match-mcp-tools>. As of: 2026-09-27.
  Recheck trigger: that section changes how a plugin-bundled server's tools are
  named. A
  `Write|Edit` matcher does not see an MCP write, so a session could be cleared
  by these guards and still push the same secret to a repository by another
  route, where there is no local file to fix afterwards and no `pre-commit`
  layer on the path.

  **`mcp__github__delete_file` is deliberately NOT covered.** Its schema carries
  `owner`, `repo`, `path`, `message` and `branch`, and no content. There is
  nothing for a content guard to scan, and a delete cannot introduce a secret or
  a hardcoded path. Listing it would claim coverage that consists of skipping
  every call.

  Three local-only gates are deliberately not applied on this lane, because an
  MCP write names `owner/repo` and a repo-relative path and has no local file:
  the project-scope guard (a relative path is never under `CLAUDE_PROJECT_DIR`,
  so applying it would silently skip every MCP write instead of scoping them), the
  git-working-tree requirement, and `git check-ignore` (which answers what THIS
  checkout ignores, not the destination repo). The path ALLOWLIST is the same
  list, asked of the repo-relative path: an `.env.example` or a test fixture
  tree is the same false positive whichever route writes it.
  `hardcoded-path-check` still resolves its scan root, so it catches this
  machine's own checkout path appearing verbatim in content being pushed.
- **`flag-commit-pr-skill-bypass` is a nudge, not a gate.** Detection is a
  literal-stripped top-level regex match, not a full argv-grammar parser. It
  does not evaluate shell variable / command substitution, and a determined
  author can construct a form that evades it. It cannot tell "the skill ran
  this exact command" from "someone hand-typed the same shape", and for
  `gh pr create` there is no command-shape signature at all, so every direct
  call is flagged. It stays advisory and cannot become otherwise:
  `/source-control:pull-request create` issues that exact command itself, so blocking it would
  deadlock the skill being advertised. `create.md` also documents a legitimate
  inline fallback when skill discovery is broken.

- **`block-noncanonical-commit` gates shape, not skill invocation.** No hook can
  see which skill (if any) originated a Bash call, so "did you run `/source-control:commit`" is
  not an available condition, and shape is the better target regardless, since
  it enforces an outcome verifiable in `git log`. It deliberately does not
  require `--trailer`: `/source-control:commit` omits the trailer under a resolved
  `trailer_policy` of `none`, so demanding it would block the skill's own
  conformant output in repos whose convention forbids co-author trailers.

- **`block-windows-drive-tmp` checks two write routes with one matcher, and only the
  command route was checked before 0.30.0.** A write reaches the drive root either as a
  command string (`echo x > /tmp/f`) or as a tool's own target path (`Write`
  with `file_path: C:\tmp\f`). The hook read `.tool_input.command` only, so the
  second shape hit an empty-`COMMAND` early exit and passed unexamined, and a real
  `C:\tmp\tmp.rSFIkHm5DO` was created on 2026-08-30 with no guard firing. Both
  shapes now feed the shipped `has_drive_root_tmp()`; there is no second matcher
  to drift. The file-path lane carries **none** of the command lane's
  string-matching floor, because it needs none. On `Write`/`Edit` the path is
  the write target by construction, so there is no redirect to parse, no
  producer-utility whitelist, and no quoted-prose ambiguity. Its residual is
  narrower than the command lane's and of a different kind: a path assembled at
  runtime and passed by a tool this guard does not match, either an MCP file-write
  tool or a Bash form the command lane's own residuals already allow.
- **`block-windows-drive-tmp`'s file-path lane shipped blocking in 0.30.0
  (2026-08-31) after a sweep measured its precision, which a default-on guard must show first.**
  Corpus: 259 distinct `file_path` / `notebook_path` values that a real `Write`,
  `Edit`, `MultiEdit` or `NotebookEdit` actually carried across 227 local Claude
  Code session transcripts on a Windows host, covering absolute Windows and MSYS paths,
  not the repo-relative ones a drive-root matcher could never match, which is
  what makes a low finding count informative here. **1 finding in 259 (0.39%
  firing), and it was a true positive**: `/tmp/tmp.rSFIkHm5DO/worktree-root`, the
  very write that produced the `C:\tmp\tmp.rSFIkHm5DO` this lane exists to stop.
  Six seeded spellings were detected end to end.

  **What that evidence supports and what it does not.** Precision is
  1/1, so the ratio is 100% and the sample is one. This is the ADR's
  near-zero-findings branch, where the seeded-detection burden carries the
  argument and the precision figure by itself does not. The corpus is one
  Windows host and one operator, so it is evidence about this deployment and
  weaker evidence about others; it contains no `MultiEdit` or `NotebookEdit`
  entries at all. `NotebookEdit` is covered by the contract suite and the shared
  matcher, not by the sweep; the matcher does not name the legacy `MultiEdit`.
  **The ratio considered acceptable for this lane is a false-positive rate
  near zero, and the justification is that the cost of a wrong block here is
  unusually low**: the agent gets a stderr line naming `%TEMP%` and reissues
  the write, which is a second of friction,
  against a missed write that is silent by construction and was found only by
  noticing litter on a volume root days later. The near-misses that would
  falsify the ratio (`%TEMP%` paths, `/var/tmp`, `docs/tmp`, `./tmp`, `foo/tmp`,
  `/tmpdir`, `C:/tmp2`, UNC `\\host\tmp`, and a `tmp` directory under a
  single-letter parent) are pinned as MUST-stay-quiet cases in the contract
  suite. Compare the ADR's shipped reference guard, promoted at 0.51% firing and
  57% precision. Corpus counts are as of 2026-08-31 on the measuring host and
  grow as that host accumulates sessions; the figure that matters is the ratio.
- **`block-windows-drive-tmp` reads the payload's PATH fields, never its
  content.** `.tool_input.content` / `.new_string` / `.new_source` are
  deliberately not requested. `HOOK_JQ_FIELDS_NUL` is computed across every
  requested field, so pulling written content in would make this guard fail
  closed on a NUL anywhere in a file body, and that check belongs to
  `hardcoded-path-check` and `secret-pattern-detection`. A prose mention of
  `/tmp` inside a written file is therefore never a block on this lane. The
  Bash lane is scoped differently but reaches the same place: it sees only the
  command string, and a drive-root path there still has to sit in a
  write-shaped position, so a heredoc body carrying `C:\tmp` inside a
  `cat > file` does not block either.
- **`block-windows-drive-tmp` puts no length ceiling on a file path, and that is
  a decision.** `MAX_COMMAND_LEN` (16384) fails the command lane closed because
  that lane walks its string character by character twice before matching
  anything, so past some length the guard genuinely cannot say what would run.
  The file-path lane runs three EREs over one string with no tokenization: a
  drive-root prefix matches at any length, so length creates no parse ambiguity
  and a blocking ceiling would only refuse legitimate long paths. The payload as
  a whole stays bounded by `hook::buffer_stdin`, whose stall path fails closed.
- **Running a repo script under PowerShell: the form that passes.** On the
  PowerShell tool a launcher (`pwsh`, `powershell`, `cmd`, `Start-Process`) in a
  command that could reach git is the `ps-unparsable-launcher` fail-closed sink,
  so run the script in the tool's own session instead, where every guard reads
  it in full:
  `Set-Location <dir>; & ./<script>.ps1`. Set the directory first: a script
  that imports a module by a relative path resolves it against the current
  directory, not the script's, which is the `Import-Module` failure a bare
  `pwsh -File <script>` from another directory hits. Where only the Bash tool is
  available (an agent whose tool list omits PowerShell), the working shape is
  `pwsh -NoProfile -NonInteractive -WorkingDirectory <dir> -Command "& ./<script>.ps1; exit $LASTEXITCODE"`,
  with `exit $LASTEXITCODE` carrying the script's exit code back to Bash. The
  Bash lane does not parse inside that `-Command` string, so a git command
  written there is not guarded: run git as its own Bash command.
- **`block-cross-domain` keeps its map and cache in the plugin's data
  directory.** `${CLAUDE_PLUGIN_DATA}` is `~/.claude/plugins/data/<id>/`, created
  on first reference and kept across plugin updates; uninstalling the plugin from
  the last place it is installed deletes it, map included, except in the cases the
  uninstall reference lists, such as `--keep-data`. Pointer:
  <https://code.claude.com/docs/en/plugins/manifest-reference#environment-variables>.
  As of: 2026-10-24. Recheck trigger: that section moves the directory or changes
  when it is deleted. Both files name this machine's trees and identities, so
  neither belongs in a repository, a fixture or a doc. The cache is keyed by the
  map's bytes and `HOME`: an edited map, or another `HOME`, is compiled again on the
  next call, and deleting the cache is always safe. `GUARDRAILS_CROSS_DOMAIN_TRACE=1` in the hook environment
  writes the steps a call reached to stderr, which the contract suite reads.

### Hook budget accounting

**block-root-delete-target judged deletes with fewer processes (#13276).** A judged delete,
move or content destroyer starts fewer processes, and every verdict is unchanged.

- **Every host:** `realpath`, `cygpath` and `git` run under a bound kept in the shell
  (`block-root-delete-target-resolve.sh`), so the three `timeout` processes are gone.
- **Windows Git Bash:** the shell answers `realpath -m` and `cygpath -l -m` itself for any path
  with no symlink, junction, 8.3 name, non-ASCII name, trailing dot or space, or network drive.
- **Temp roots:** read without their drive spellings, which only named candidates the guard
  already resolves.

On melo-lap-001 (Windows 11, Git Bash 5.3.15), the process census of `rm -rf ./build` from a
repository went from 8 processes to 1 (`git`). The 8 at main were two early `cygpath` for the
temp roots, then `git`, `realpath` and `cygpath`, each under its own `timeout`. The common call
starts the same processes as before.

Timing used the #9754 method: `hyperfine -N`, guardrails at the branch against `3bb182755`, staged
side by side, with each payload timed in one session in 5 alternating blocks of 40 runs per arm.
WSL load was 4 to 17 during the run. Every judged payload was faster in all 5 blocks:

| Payload | Before (ms) | After (ms) | Change (ms) |
|---|---|---|---|
| `rm -rf ./build` | 369.9 | 221.1 | -148.8 |
| `find ./build -type f \| xargs rm -rf` | 377.6 | 230.8 | -146.8 |
| `mv build/x out/` | 365.5 | 219.1 | -146.4 |
| `eval 'rm -rf build/x'` | 465.6 | 325.8 | -139.9 |
| `watch rm -rf build/x` | 472.4 | 329.3 | -143.1 |
| `wsl rm -rf build/x` | 464.8 | 338.4 | -126.4 |
| `cmd //c rd //s //q build` | 384.0 | 231.7 | -152.4 |
| `echo 'rm -rf build/x' \| sh` | 478.5 | 342.3 | -136.2 |
| `bash <<'EOF'` running `rm -rf build/x` | 463.8 | 334.8 | -129.0 |
| common call (`git status --short`) | 30.4 | 31.0 | +0.6, inside noise (branch lower in 2 of 5 blocks) |

A judged delete still costs about 190 ms over the common call, about 9.5 spawns' worth (S is the
cost of one process spawn, 20 ms in the harness of the #9754 entry). That overage is the shell's own parse and the one `git`. Linux and macOS keep one
`realpath` per judgment and lose the three `timeout` processes.

`block-root-delete-target-resolve.test.sh` runs in the Windows CI lane and compares the shell's
answers with `realpath` and `cygpath` there. That lane is informational, not a required check
(`.github/workflows/pr-test-platforms.yml`), so a later change that alters a Windows answer shows
there and does not block a merge.

**block-root-delete-target shells and launchers from Bash (#9768).** The arm starts no process of its
own, so its k (the number of processes a call spawns) is 0: the text `eval` joins, `watch` runs, `wsl` hands its shell, `cmd /c` runs and a
stdin shell reads (a heredoc, a here-string, or what `echo`, `printf` or `cat` pipes into it) is
parsed in-process as a `bash -c` operand is, and an `echo`'s escapes and a `printf`'s output are
expanded by the `printf -v` builtin. Each target it then judges takes the path a recursive `rm`
operand takes, so with a payload cwd the call has the k a recursive `rm` has (4 in the #9752 census:
`git`, `realpath` and two `timeout`), and a call whose nested text judges no target keeps its k. The
Bash prefilter now also passes a command whose text holds `cmd` followed by `rd` (as do the
in-process checks on a substitution body, interpreter code and a `parallel` item), so such a call
pays the tokenizer parse. Measured on melo-lap-001 (Windows on AC, Git Bash 5.3.15, Node 24.21.0) with
the method of the #9754 entry, guardrails at `772577404a` against its parent, with one `Bash|PowerShell`
row in both arms. The host was busier than in the #9767 run, with eval runs alongside: the harness's S
was 19 to 66 ms (median 33) and hyperfine's `bash -c :` floor 128 ms. Fan-out harness, 15 interleaved
rounds of `--runs 7`: the `Bash` row's paired median moved −16 ms and the `$(…)` sample +9 ms, inside
the −3 and +16 ms the untouched `Write` and `Edit` rows moved, so the common call shows no change
outside noise and keeps its k. With `hyperfine -N` (300 runs per arm per payload in five alternating
blocks), the `rm -rf ./build` control, which this arm does not change, went from 832.4 to 725.1 ms:
−107 ms, the size of this run's noise. `watch rm -rf build/x` went from 295.2 to 654.5 ms,
`cmd //c rd //s //q build` from 250.8 to 679.1, `echo 'rm -rf build/x' | sh` from 279.6 to 658.4, and a
`bash` heredoc from 257.4 to 648.1: +359 to +428 ms, about 11 to 13 S at the harness's median, roughly
what a recursive `rm` pays. That is overage against the row's k × S, held as guardrails spawn-reduction
work under the hook-budget contract's Rule 2. `eval` and `wsl`, which the earlier arm already judged,
went from 808.4 to 729.0 and from 787.0 to 634.4 ms, within this run's noise or close to it. #9770
added no judged shape, since it left an unresolved expansion alone, so it has no entry here.

**block-root-delete-target moves and content destroyers (#9767).** The arm starts no process of its
own: it reads the argv of `mv`, `truncate`, `shred` and `dd` from the parse the guard already makes,
and the paths of `Move-Item`, `Clear-Content` and `Set-Content` from the statement walk, and each
judged source or file takes the path a recursive `rm` operand takes, through the same one `realpath`
(and, on Windows, the one `cygpath`). So a call with none of them keeps its k, and a move or content
destroyer with a payload cwd has the k a recursive `rm` has (4 in the #9752 census: `git`, `realpath`
and two `timeout`); a `Set-Content` of one file, or a `dd` with no `of=` or one naming `/dev/null`,
has nothing to judge and keeps its k. The Bash prefilter now also passes a command whose text holds
`mv`, `truncate`, `shred` or `of=` (as do the in-process checks on a substitution body, interpreter
code and a `parallel` item), and the PowerShell prefilter one holding `move`, `mv`,
`Clear-Content` or `Set-Content`, or `mi` or `clc` as a word, so such a call pays the tokenizer parse
(Bash) or the statement walk (PowerShell). `mv` and `Set-Content` are common commands, so more calls
pay that parse than under the earlier arms, and every `mv` from a repository pays the recursive-`rm`
judgment. Measured on melo-lap-001 (Windows 11 build 26300 on AC, Git Bash 5.3.15, Node 24.21.0)
with the method of the #9754 entry, guardrails at `480308656` against `c210da2bb` (the parent of
`0e920fea1`, the #9756 change; the only hook or lib difference from `b76fecf22` is
`--skip-unless-marker`, which this row does not pass), so one run times the #9756 through #9767
arms together; the head arm also holds #11347 (`block-cross-domain.sh`) and #11507 (an
allowed-roots fix), both in this row. The host was busier than in the #9754 run: the harness's S
was 24 to 26 ms and hyperfine's `bash -c :` floor 93 ms. Fan-out harness, 15 interleaved rounds of `--runs 7`, S = 20 ms
for the conversions below: the `Bash` row's paired median moved +17 ms and the `$(…)` sample −14 ms,
inside the +1 and +18 ms the untouched `Write` and `Edit` rows moved, so the common call shows no
change outside noise and keeps its k. With `hyperfine -N` (300 runs per arm per payload in five
alternating blocks), the `rm -rf ./build` control went from 558.1 to 533.7 ms and `mv ./a ./b` from
213.4 to 529.1 ms: +316 ms, about 16 S, which is what a recursive `rm` pays. That is overage against
the row's k × S, held as guardrails spawn-reduction work under the hook-budget contract's Rule 2
(the budget does not relax to absorb it).

**block-root-delete-target PowerShell indirection and pipelines (#9765).** The arm starts no process
of its own: the text `Invoke-Expression`, `pwsh -Command` or `Start-Process` runs goes through the
same in-process statement walk, an `-EncodedCommand` is decoded with bash builtins, and a pipeline's
listing and a .NET delete's path argument are read from words that walk already makes. Each path it
judges takes the path a recursive `Remove-Item` operand takes, so with a payload cwd the call has the
k a recursive `rm` has (4 in the #9752 census: `git`, `realpath` and two `timeout`), and a refusal
that names no target (an `-EncodedCommand` it cannot decode, a removal fed by no listing) starts no
process. The PowerShell prefilter now also passes a command whose text holds `pwsh` or `powershell`,
so such a call pays the statement walk; one with no delete ends there with no target to judge, and
every other call keeps its k. In the #9767 entry's run, the common call shows no change outside
noise, and `[IO.Directory]::Delete('build', $true)` went from 236.4 to 509.7 ms: +273 ms, about
14 S, the cost of the recursive-`rm` judgment (control 533.7 ms).
`Get-ChildItem ./build | Remove-Item -Recurse -Force`, which the earlier arm refused without judging
a target, now passes at 477.9 ms against that refusal's 198.4 ms. That is overage against the row's k × S, held as
spawn-reduction work under Rule 2.

**block-root-delete-target decoder sinks (#9763).** The arm starts no process of its own: it reads
each command's argv and redirections from the parse the guard already makes, and a program an
`eval`, a `-c` operand or a here-string hands a shell is parsed in-process as a `bash -c` operand is.
A decoder sink is refused before any target is judged, so its refusal adds no process to the row's k
(no `git`, `realpath` or `timeout`). The Bash prefilter now also passes a command whose text holds `base64`, `base32`, `basenc` or
`xxd`, and the PowerShell prefilter one whose text holds `FromBase64`, so such a call pays the
tokenizer parse (Bash) or the statement walk (PowerShell); one with no decoder sink and no delete ends
there with no target to judge, and every other call keeps its k. In the #9767 entry's run, the common
call shows no change outside noise, and `echo cm0gLXJmIC8= | base64 -d > build/rdt-x.sh` (a decoder
that passes the prefilter and is judged, with no sink) went from 188.2 to 188.1 ms: the decoder arm
adds no measurable cost.

**block-root-delete-target interpreter deletes (#9762).** The arm starts no process of its own: it
reads the interpreter's argv from the parse the guard already makes, lexes the program and finds its
deleter and command calls with bash builtins, and cuts a heredoc body out of the command by the byte
offsets the parse already reports. Each literal path it judges takes the path a recursive `rm`
operand takes, through the same one `realpath` (and, on Windows, the one `cygpath`), and a command the
code runs is parsed in-process as a `bash -c` operand is. So a call with no interpreter delete keeps
its k, an interpreter delete with a literal path has the k a recursive `rm` has (4 in the #9752
census: `git`, `realpath` and two `timeout`), and one refused because its path cannot be placed starts
no process. The Bash prefilter now also passes a command whose text holds `remove` or `.delete`, so
such a call pays the tokenizer parse; one with no interpreter delete ends there with no target to judge. Every
PowerShell call takes the same path as before. In the #9767 entry's run, the common call shows no
change outside noise, and `python3 -c "import shutil; shutil.rmtree('./build')"` went from 190.9 to
487.9 ms: +297 ms, about 15 S, the cost of the recursive-`rm` judgment (control 533.7 ms). That is
overage against the row's k × S, held as spawn-reduction work under Rule 2.

**block-root-delete-target git worktree remove (#9760).** The arm starts no process of its own: it
reads git's argv from the parse the guard already makes, matches the operand against the worktree
registry the protected-tree arm already reads with bash builtins, and each judged worktree takes the
path a recursive `rm` operand takes, through the same one `realpath` (and, on Windows, the one
`cygpath`). So a call with no forced `git worktree remove` keeps its k, and a forced one has the k a
recursive `rm` has (4 in the #9752 census: `git`, `realpath` and two `timeout`). The Bash prefilter
now also passes a command whose text holds `worktree`, so such a call pays the tokenizer parse; one
that is not a forced `git worktree remove` ends there with no target to judge. Every PowerShell call
takes the same path as before. In the #9767 entry's run, the common call shows no change outside
noise, and `git worktree remove --force ./wt` went from 202.8 to 465.9 ms: +263 ms, about 13 S, the
cost of the recursive-`rm` judgment (control 533.7 ms). That is overage against the row's k × S, held
as spawn-reduction work under Rule 2.

**block-root-delete-target robocopy deletes (#9758).** The arm starts no process of its own: it
reads robocopy's argv from the parse the guard already makes, and each judged destination or source
takes the path a recursive `rm` operand takes, through the same one `realpath` (and, on Windows, the
one `cygpath`). So a call with no robocopy delete keeps its k, and a robocopy delete has the k a
recursive `rm` has (4 in the #9752 census: `git`, `realpath` and two `timeout`). Both prefilters now
also pass a command whose text holds `robocopy`, so a robocopy call pays the tokenizer parse (Bash)
or the statement walk (PowerShell); one without `/MIR`, `/PURGE`, `/MOVE` or `/MOV` ends there with
no target to judge. In the #9767 entry's run, the common call shows no change outside noise, and
`robocopy src build /MIR` from the PowerShell tool went from 187.1 to 503.6 ms: +316 ms, about 16 S,
the cost of the recursive-`rm` judgment (control 533.7 ms). That is overage against the row's k × S,
held as spawn-reduction work under Rule 2.

**block-root-delete-target rsync deletes (#9756).** The arm starts no process of its own: it reads
rsync's argv from the parse the guard already makes, and each judged destination or source takes
the path a recursive `rm` operand takes, through the same one `realpath` (and, on Windows, the one
`cygpath`). The Bash prefilter now also passes a command whose text holds `rsync`, so an rsync
call pays the tokenizer parse; one without a deleting option ends there with no target to judge.
Every other Bash call, and every PowerShell call, takes the same path as before. In the #9767 entry's
run, the common call shows no change outside noise, and `rsync -a --delete ./src/ ./build/` went
from 231.9 to 508.3 ms: +276 ms, about 14 S, the cost of the recursive-`rm` judgment (control
533.7 ms). That is overage against the row's k × S, held as spawn-reduction work under Rule 2.

**block-root-delete-target pipeline-fed deletes (#9754).** The arm starts no process of its own,
and the prefilter is unchanged, because every `xargs` or `parallel` delete it judges holds `rm`,
`-delete` or `unlink`; so the row's k is unchanged. Each command of a call that passes the prefilter
now has its pipe feed recorded with bash builtins before it is judged, and an `xargs` or `parallel`
delete fed by a confined listing pays the recursive-delete judgment a recursive `rm` already pays,
through the same one `realpath` (and, on Windows, the one `cygpath`). Measured on melo-lap-001
(Windows 11 on AC, Git Bash 5.3.15, Node 24.21.0), guardrails at `b76fecf22` against `a1b88a685`
(the parent of `c3d7eb88d`, the #9754 change; no hook or lib code differs between `c3d7eb88d` and
`b76fecf22`), with a guardrails-only config and no telemetry sink. With the dotfiles fan-out harness
(sha256 `e1bbebb9…`), 15 interleaved rounds of `--runs 7`, S = 20 ms: the `Bash` row's paired
median moved +2 ms (0.1 S) and the `$(…)` sample −1 ms, inside the ±2 ms the untouched `Write` and
`Edit` rows moved; the row's median is 163 ms on both. With `hyperfine -N` (300 runs per arm in five
alternating blocks; its own `bash -c :` floor is 62 ms, a cold start where the harness times a fork
from bash), the row's median on `git status --short` went from 133.0 to 133.5 ms, on
`find ./build -type f | xargs rm -rf` from 143.5 to 365.1 ms, and on `rm -rf ./build` from 357.6 to
361.0 ms. The common call stays inside its k × S budget. A pipe-fed delete is a new judged shape: it
costs +222 ms (about 11 S at the harness's S), the cost a recursive `rm` already pays. This run did
not count its processes. Taking that recursive-delete cost as the budget for a pipe-fed delete is a
judgment, not a k × S result.

**block-root-delete-target find deletes (#9752).** The arm starts no process of its own, so the
common call's k is unchanged: it reads find's argv from the parse the guard already makes, and
each start point takes the path a recursive `rm` operand takes, through the same one `realpath`
(and, on Windows, the one `cygpath`). The Bash prefilter now also passes a command whose text holds
`-delete` or `unlink`, and a find delete pays the whole recursive-delete judgment a recursive
`rm` already paid: the strace census of `find ./build -name x -delete` goes from 2 processes
(`node`, `bash`) to 6, adding `git`, `realpath` and two `timeout`, the same 6 `rm -rf ./build`
starts at both commits. Every other Bash call, and every PowerShell call, takes the same path as
before. Measured on a WSL2 host (Linux 6.18, bash 5.3.9, Node 24.21.0, 24 cores; the Windows
reference host was not re-measured), guardrails at `3d3b1b15d` against its parent, with no
telemetry sink: with the fan-out harness above, 21 interleaved rounds of `--runs 15`, the `Bash`
row's paired median moved +0 ms and the `$(…)` sample +2 ms, against +0 and +1 ms for the
untouched `Write` and `Edit` rows. With `hyperfine` (300 runs, S = 0.76 ms), the row's median on
`find ./build -name x -delete` went from 43.5 to 115.7 ms, and on `rm -rf ./build` stayed at
119.9 and 119.1 ms. The common call stays inside its k × S budget. A find delete is a new
judged shape: its k goes from 0 to 4 and it costs +72 ms (about 95 S), the cost a recursive `rm`
already pays. Taking that recursive-delete cost as the budget for a find delete is a judgment,
not a k × S result.

**block-root-delete-target protected trees (#9751).** The arm starts no process of its own, so
the row's k is unchanged: it reads the worktree registry from the files git keeps with bash
builtins, tests each target for a `.git` with a builtin file test, and adds the protected paths to the one
`realpath` (and, on Windows, the one `cygpath`) the outside-tree judgment already runs. Only a
recursive delete that judgment reaches pays for it; every other Bash and PowerShell call takes the
same path as before. Measured on melo-lap-001 (Windows 11, Git Bash 5.3.15, Node 24.21.0) with
the dotfiles fan-out harness (sha256 `e1bbebb9…`), 15 interleaved rounds of `--runs 7`, guardrails
at `f39428d89` against its parent: the `Bash` row's paired median moved +1 ms (0.0 S, S = 21 ms),
the `$(…)` sample −3 ms, inside the ±6 ms (0.3 S) the untouched `Write` and `Edit` rows moved. The
harness samples are not recursive deletes, so this is the common call's cost. With k unchanged
and no measurable added work, the row stays inside its k × S budget.

**block-cross-domain (#9743).** The guard runs last on the Bash/PowerShell row and
starts no process on the common call (k = 0): with no map, which is every host that
has not written one, it exits after one file test, and with a map it reads the
compiled cache back with builtins. A call after the map changes starts two, `jq` to
compile it and `mv` to put the cache in place. A map `jq` rejects is cached the same
way, and while it stays malformed each call also pays the shared notice latch: three
process creations, one of them a `find`. A `jq` that exits non-zero is not cached and
runs again on the next call. A command that names no root or marker is not parsed.
`block-cross-domain-census.test.sh` pins the counts with the strace census
`block-dangerous-git.test.sh` uses, on hosts where strace runs. Measured on the same
host and harness as the entry above, 15 interleaved rounds of `--runs 7` at guardrails
0.61.2, against `block_cross_domain_enabled=false`: the `Bash` row's paired median
moved +0 ms (0.0 S, S = 21 ms) with no map and +5 ms (0.2 S) with a placeholder map
(the `$(…)` sample −6 ms and +5 ms), inside the ±6 ms (0.3 S) the untouched `Write`
and `Edit` rows moved. The map arm wrote the compiled cache and the disabled arm did
not, in every round. At k = 0 with no measurable added work, the row stays inside its
k × S budget.

**block-cross-domain deny (#9744).** A denied call starts no process either: the deny
document is built with builtins, and the owner directories come from the same `jq` run
that compiles the map, so k stays 0 and the strace census pins 0 creations for a call
that names another domain's root. A map with owners gives each call more paths to test:
two per owner, each in up to twelve spellings, the same count a root below `HOME` has.
Measured on the WSL2 host of the find-delete entry, guardrails at the #10870 merge against its parent,
with a placeholder map holding the cwd's domain and one other: with the fan-out harness, 21
interleaved rounds of `--runs 15`, the `Bash` row's paired median moved +1 ms and the `$(…)`
sample +1 ms, against +0 ms for the untouched `Write` and `Edit` rows. With `hyperfine` (300
runs, S = 0.76 ms), the row's median on `cat /x/b/notes.txt`, which the new code denies, went
from 43.0 to 44.9 ms (+1.9 ms, 2.5 S), at k = 0 on both sides of the census. The added work is
builtins only, inside the k × S plus measured-work budget.

**block-cross-domain identity positions (#9746).** k stays 0: the strace census of a denied
`git config user.email <other domain's marker>` counts `node` and `bash` alone, and the markers
come from the same `jq` run that compiles the map. Only a command whose prefilter named a marker
is checked for identity positions. Measured as the #9744 entry, guardrails at `1f9718c1d`
against its parent: the harness's `Bash` row and `$(…)` sample moved +0 ms, as did the `Write`
and `Edit` rows, and `hyperfine` put the denied `git config` call at 44.7 ms before and 45.9 ms
after (+1.2 ms, 1.6 S), inside the same budget.

**block-cross-domain config directories (#9747).** k stays 0: a domain's `gh` and `az`
directories come from the same `jq` run that compiles the map, and the check reads the
command's assignments and the hook's own environment with builtins, so the strace census
pins 0 creations for a denied `gh` call. From a `cwd` in a domain of a map with either
directory, a command whose text holds the word `gh` or `az` is parsed even when it names
no path or marker; every other command takes the same path as before. Measured on the WSL2
host of the #9744 entry (bash 5.3.9, Node 24.21.0), guardrails at `015c415c2` against its
parent, the row fired as `hooks.json` registers it with a placeholder map whose cwd domain
has both directories, and with no map: five runs of 30 interleaved rounds per tool, S = 1.0 ms.
The paired per-run medians moved −0.4 to +2.3 ms on the benign call (`git status --short`,
`Get-ChildItem -Force`), +0.1 to +1.4 ms on a denied `gh pr list` or `az account show`, and
up to +2.4 ms on an allowed `gh` that sets `GH_CONFIG_DIR` in a PowerShell statement; with
no map every arm stayed within −1.5 to +1.6 ms. With `hyperfine -N` (300 runs per arm in
five alternating blocks, S = 0.74 ms), the mapped row's median went from 43.4 to 43.5 ms on
`git status --short` and from 43.0 to 43.1 ms on the denied `gh pr list`. The census counts
`node` and `bash` alone on every arm at both commits. The added work is builtins only, at most
+2.4 ms (2.4 S), inside the k × S plus measured-work budget; the S multiples do not carry to
the Windows hosts, where builtin work does not scale with S.

**block-cross-domain identity writes (#9748).** k stays 0. With no map a call no longer
leaves after the file test: it takes the command from the dispatcher's primed fields and
tests it for `git` and `config` with builtins, and only a command holding both, or the
name of a listed identity file, is parsed, through the parse the dispatcher shares with
the row's other guards. With a map, the identity files come from the same `jq` run that
compiles it; the cache format moved to 4, so each map is compiled once more after the
update. The strace census pins 0 creations for a denied identity write, with a map and
without one. Measured on the WSL2 host of the find-delete entry (Node 24.21.0, bash 5.3.9,
load average 5 to 12 on 24 cores), guardrails at `53badc14e` against its parent
`62f5db9d3`, with no telemetry sink: the row fired as `hooks.json` registers it, timed with
`EPOCHREALTIME` beside a `bash -c :` floor (S median 1.0 ms), arm order rotated, five runs
of 30 rounds per payload, each map compiled before timing. An `strace` count of every arm
is 2 execs (`node`, `bash`) at both commits, and the write is denied after and allowed
before. Per-run paired median, after minus before:

| Payload (Bash; PowerShell) | No map | Placeholder map |
| --- | --- | --- |
| `git status --short`; `Get-ChildItem -Force` | −0.6 to +0.4 ms; −0.7 to +1.3 ms | −0.2 to +0.9 ms; −1.5 to +0.8 ms |
| `git config --get user.name` | +0.8 to +1.6 ms; +0.5 to +1.9 ms | +0.1 to +1.7 ms; +0.6 to +1.4 ms |
| `git config --global user.email …` (denied) | +1.0 to +2.7 ms; +0.6 to +1.9 ms | +0.6 to +1.9 ms; +0.9 to +1.3 ms |

The common call is unchanged, inside the 6 to 11 ms p10 to p90 spread of each arm. A
command holding `git` and `config` pays the parse, up to +2.7 ms (2.7 S on this host), at
k = 0: builtin work, inside the k × S plus measured-work budget, as the #9744 entry read
its +1.9 ms. The map's one recompile to format 4 was not timed. Builtin work does not scale
with S, so these S multiples do not predict the Windows cost.

**0.41.1, repeat Edit/Write verifiers (#4390).** A second markdown edit at the same
HEAD does not re-walk deleted-path history, and a second skill reference at the
same manifests does not re-read every `plugin.json`. The deleted-path set is
keyed by the HEAD sha in the common git dir. The tracked-file list is reused
only while that cache is strictly newer than the index, and the plugin index
only while it is strictly newer than every manifest, so a same-tick rewrite is
read again. A failed history walk is not cached. Shallow clones are still
detected from `.git/shallow`.

**0.41.2, the remaining PostToolUse execs (#4390).** The cold finding fire's incidental `awk`, `tr`, and `cut` are gone: 25 process creations and execs to 19, and 19 to 13 on the second edit at the same HEAD. What remains on that fire is the shell, the dispatcher, and five `git` processes. The goal, the floor, and why the ideal k × S wall is below that floor are in [`reference/edit-write-guards/PLAN.md`](reference/edit-write-guards/PLAN.md).

Guard rows stay synchronous.

- **Decision**: do not set `async: true` on a guard row. A blocking guard has to decide before the tool call runs, and an async row would not be bounded by the row's `timeout`. Blocking guards stay synchronous and fail closed.
- **Pointer**: for async delivery, `-p` teardown and `timeout` on an async hook, see <https://code.claude.com/docs/en/hooks#run-hooks-in-the-background> and <https://code.claude.com/docs/en/hooks#how-async-hooks-execute>.

**0.38.0, a long command (#4528).** 2026-09-27, Linux 6.12, bash 5.2.21,
en_US.UTF-8. The Bash/PowerShell row on a heredoc of prose, wall time for the
whole row: 10 KB **7.23 s -> 132 ms**, 16 KB (just under the ceiling)
**12.6 s -> 203 ms**, ~70 KB **still running at 120 s -> 64 ms**. The shared
tokenizer read the command one `${cmd:i:1}` at a time, and bash measures the
whole string on every one of those, so each parse was quadratic, and six
guards parsed the same command. It now splits the command in 4096- and 64-byte
blocks under the C locale (one parse of a 10,000-character heredoc:
1.27 s -> 84 ms), one parse is
replayed to the other five, and a command over `MAX_COMMAND_LEN` ends the chain
at `block-no-verify`, the first guard, whose ceiling refuses it unread. No
reported segment changed: the parse is byte-identical to the old one under
en_US.UTF-8, C.UTF-8 and C, and every guard suite passes on both paths.

**0.34.0, the in-process guard chain.** 2026-09-15, Windows 11 + Git Bash
(`usr\bin\bash.exe` as the hook shell), host idle. Process creations counted
exactly with a Windows job object around the harness's own invocation
(`bash -c "<hooks.json command>"`, PreToolUse payload on stdin), which counts
every fork and exec alike. On this host every command substitution is a
process, and an external command is two (the fork, then Cygwin's exec). Chain
of eight Bash guards, benign `true`: creations **23 -> 3**, isolated p50
**880 ms -> 297 ms** (n=5). The three that remain are the harness's `bash -c`,
the `env` its shebang goes through, and bash itself: the guards spawn nothing.
Same chain, PowerShell `exit 0`: **100 -> 80** creations, **3.3 s -> 2.4 s**;
the eighty are the `$(…)` captures and `printf | sed` pipelines inside
`lib/powershell/ps-command.sh`, which is the next cut. What was removed: the
eight isolation subshells (the guards are sourced into the dispatcher's shell
and `exit` is a function there), the `$(declare -f)` copy of `hook::jq_fields`,
the `printf | jq` process substitution that primed the fields (the library now
proves the common payload's fields with builtins and runs jq only when it
cannot), and the seven telemetry-subject captures. Every decision is
byte-identical to 0.33.11 in exit code, stdout and stderr, over the perf
baseline's 17-command corpus in both tool modes (34 cases) and over every
command harvested from the eight guard suites.

**0.32.20, forks with no exec in `block-dangerous-git`.** 2026-09-06, Linux CI
host. A PATH shim counts execs, and a fork that never execs is invisible to
it. On every Bash and PowerShell call this guard created three such
processes and executed none. One was the guard's own, an eager telemetry
subject at file scope that the verdict never reads; it is now derived inside
`emit_tel`, behind the gates that keep the envelope off by default. Off the
common path, the hash-width probe `$(git ... 2>&1)` paid a second fork for
its in-substitution redirect (now `exec git ...`, the redirect stays inside
because git's stderr is what the block message quotes), and a `!` alias
reparse paid one `$(printf '%q')` per trailing argument plus one
`$(effective_dir ...)` (now `printf -v` and a nameref assignment). The two
creations that used to remain on the common path are `$(hook::buffer_stdin)`
and the shared parser's `< <(printf ...)`, both `lib/hook-utils.sh` work
that already landed (#3740, #3838), so the guard's own share on a benign
Bash call is now zero processes.
No verdict changed: 190 paired runs against `origin/main` agree on exit code
and stderr, and the 479-case contract suite passes. Those runs did not cover a
`PATH` carrying no `git`, and that is the one input whose stderr text moves:
the quoted probe diagnostic reads `exec: git: not found` where it read
`git: command not found`. The push is blocked either way.

*Method.* Kernel census, `strace -f -e trace=clone,clone3,fork,vfork,execve`,
on the dispatched path (`run-guards.sh block-dangerous-git.sh`), this
repository as cwd, `HOOK_TELEMETRY_SINK` unset, `CLAUDE_PROJECT_DIR` empty.
The guard's share is the count minus a no-op guard dispatched the same way.
Creations are clone-family returns; execve is counted separately so an exec
cannot pass for a removed fork. Three repeats, identical each time. Wall
clock is not reported, because this host's spawn floor is under a millisecond and the
figure would not transfer to the Windows hosts the budget is written for; the
process count is the durable number.

| Counter | before | after |
|---|---|---|
| Guard share, benign `git status --short`: creations / execve | 3 / 0 | 0 / 0 |
| Guard share, blocked `git push --force origin main`: creations / execve | 3 / 0 | 0 / 0 |
| Guard share, lease `--force-with-lease=main:<40-hex>`: creations / execve | 5 / 1 | 1 / 1 |
| Guard share, `!` alias with three trailing args: creations / execve | 8 / 0 | 0 / 0 |
| Guard share, PowerShell `git status`: creations / execve | 15 / 3 | 14 / 3 |
| Whole Bash dispatcher, benign: creations / execve | 35 / 3 | 34 / 3 |

The execve column does not move, which is what makes this latency rather
than removed work. The two guard-share rows and the lease / alias pins are
current after merging #3838. The whole-dispatcher and PowerShell rows were
measured against this branch's base before #3838 landed, so they still carry
the dispatcher's own pre-fusion cost; the reduction that change made to the
dispatcher is recorded in the 0.32.11 row below, not here. The contract suite
pins the benign share, the lease probe and the alias reparse by the same
instrument.

**0.32.17, forks with no exec in `block-noncanonical-commit`.** 2026-09-06,
Linux CI host. A PATH shim counts execs, and a fork that never execs is
invisible to it. On every Bash and PowerShell call this guard created two
such processes and executed none. One was the guard's own, an eager telemetry
subject at file scope that the verdict never reads; it is now derived inside
`emit_tel`, behind the gates that keep the envelope off by default. On the
blocked multi-line commit path, `$(effective_dir …)` and
`$(explicit_git_dir …)` each paid a fork for a builtins-only function (now
`effective_dir_to` and `explicit_git_dir_to`, nameref assignments), and off
the common path a `!` alias reparse paid one `$(printf '%q')` per trailing
argument (now `printf -v`) and the PowerShell lane paid `$(cd … && pwd)` for
the plugin root when `CLAUDE_PLUGIN_ROOT` was unset (now the path itself).
The shared parser's `< <(printf …)` in `lib/hook-utils.sh`, which held the
benign figure at one, went in 0.32.13 (#3878); on this guard a benign Bash
call now creates no process at all. No verdict changed: 218 paired runs
against `origin/main` (96 payloads: 85 Bash, 9 PowerShell, 2 Write-tool,
standalone and dispatched, plus 13 payloads under a `PATH` with no `git`)
agree on exit code, stdout and stderr, 11 telemetry envelopes agree on
subject and form, and the contract suite passes.

*Method.* Kernel census, `strace -f -e trace=clone,clone3,fork,vfork,execve`,
on the dispatched path (`run-guards.sh block-noncanonical-commit.sh`), this
repository as cwd, `HOOK_TELEMETRY_SINK` unset, `CLAUDE_PROJECT_DIR` empty.
The guard's share is the count minus a no-op guard dispatched the same way.
Creations are clone-family returns; execve is counted separately so an exec
cannot pass for a removed fork. Three repeats, identical each time. Wall
clock is p50/p95 of 20 samples after 2 warmup, sides interleaved, on a host
whose `bash -c :` floor is about 1 ms; the milliseconds are context, the
durable figure is the process count, and none of this was measured on a
Windows host. The "before" column is `main` at `1b681862`, after #3878
removed the parser fork; against the pre-#3878 `main` every creation count
below read one higher on both sides. The wall-clock rows were taken against
that earlier baseline (`c0fba152`) and not re-run.

| Counter | before | after |
|---|---|---|
| Guard share, benign `git status --short`: creations / execve | 1 / 0 | 0 / 0 |
| Guard share, single-line `git commit -m`: creations / execve | 1 / 0 | 0 / 0 |
| Guard share, blocked multi-line `git commit -m`: creations / execve | 5 / 1 | 2 / 1 |
| Guard share, non-builtin subcommand (`git wibble`): creations / execve | 6 / 2 | 4 / 2 |
| Guard share, blocked inline `!` alias: creations / execve | 10 / 3 | 6 / 3 |
| Guard share, PowerShell `git status`: creations / execve | 14 / 3 | 12 / 3 |
| Whole Bash dispatcher (eight guards), benign: creations / execve | 22 / 2 | 21 / 2 |
| Guard alone under the dispatcher, benign, wall p50 / p95 (n=20), vs `c0fba152` | 23.8 / 25.9 ms | 21.2 / 30.9 ms |
| Guard alone under the dispatcher, blocked, wall p50 / p95 (n=20), vs `c0fba152` | 32.2 / 75.8 ms | 29.9 / 44.7 ms |

The execve column does not move, which is what makes this latency rather
than removed work. The PowerShell lane's remaining creations are in
`lib/powershell/ps-command.sh`, not in this guard. The contract suite pins the
benign share, the blocked-path delta and the alias reparse by the same
instrument.

**0.32.16, the abort boundary.** 2026-09-07, Linux CI host. A correctness
change, not a perf one, recorded here because it touches every registered
hook's prologue: each now sources `hooks/abort-boundary.sh` and installs an
EXIT trap (#3528). Kernel census with
`strace -f -e trace=clone,clone3,fork,vfork,execve` of the whole Bash
dispatcher (eight guards) on a benign `git status --short`, three repeats each
side against `origin/main`: creations **23 -> 23**, execve **2 -> 2**. The
boundary adds no process: the trap is a builtin, the handler is builtins only,
and under the dispatcher each isolation subshell inherits the loaded library
and returns on its include guard. Wall clock, p50/p95 of 20 samples after 2
warmup, interleaved, two rounds: 59.9/65.1 and 61.7/63.3 ms before,
67.0/92.1 and 63.8/68.5 ms after, so about 2 to 5 ms at p50 on this host from
eight extra file opens. Not measured on a Windows host.

**0.32.14, leftover helper-capture forks on verifiers and PreToolUse
telemetry.** 2026-09-06, Linux CI host characterized measurable by
`spawn_probe`. The 0.32.13 tokenizer table is unchanged, because this drop is
the leftover `$(hook::repo_root)` / `$(hook::repo_relative_path)` /
`$(hook::normalize_path)` captures the always-on verifiers and
PreToolUse scanners still paid around helpers that already have `_to`
forms. Kernel census `strace -f -e trace=clone,clone3,fork,vfork,execve`:

| Counter | before | after |
|---|---|---|
| `skill-reference-verify` Write with no skill refs | 18 clones (8 execs) | 17 clones (8 execs) |
| `secret-pattern-detection` clean Write | 10 clones (4 execs) | 8 clones (4 execs) |

PATH-visible execs unchanged. Isolation `$(source …)` forks are
unchanged (#3685). Finding text and redaction are unchanged.

*Method.* Kernel trace as above; PATH shim cannot see a builtin-only
fork. GNU Bash runs command substitution in a subshell even for builtins
(Command Substitution, Bash Reference Manual;
https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
Creation). No wall-clock claim: this host's spawn floor is sub-millisecond
and says nothing about the Windows spawn tax the budget binds to.

**0.32.13, leftover tokenizer and path-helper forks.** 2026-09-06, Linux CI host
characterized measurable by `spawn_probe` (min 0.6 ms, spread 1.32×).
The 0.32.12 PATH-shim and kernel-census tables are unchanged for stdin,
notice, and json-escape: this drop is the command tokenizer every Bash
guard runs, plus `_to` forms of `repo_root` / `repo_relative_path`.
Kernel census `strace -f -e trace=clone,clone3,fork,vfork,execve` on the
library helpers, 5 plain `bash_parse_segments` plus 5 with a `$'…'` word
after 0 warmup (the subject is a builtin):

| Counter | before | after |
|---|---|---|
| `hook::bash_parse_segments` process creations | 15 (1 process-subst clone per parse, plus 1 `$(ansi_c_decode)` per `$'…'`) | 0 |

Slice, notice, and fused stdin `jq` counts are unchanged. Isolation
`$(source …)` forks are unchanged (#3685). Tokenizer argv is
byte-identical.

*Method.* Kernel trace as above; PATH shim cannot see a builtin-only
fork. GNU Bash runs command substitution in a subshell even for builtins
(Command Substitution, Bash Reference Manual;
https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
Creation). No wall-clock claim: this host's spawn floor is sub-millisecond
and says nothing about the Windows spawn tax the budget binds to.

**0.32.12, leftover stdin and notice forks.** 2026-09-06, Linux CI host
characterized measurable by `spawn_probe` (min 0.6 ms, spread 1.32×).
The 0.32.11 PATH-shim table is unchanged, because those counters fire only on
`exec`, and the forks this drop never exec. Kernel census
`strace -f -e trace=clone,clone3,fork,vfork,execve` on the library
helpers, 20 calls after 0 warmup (the subject is a builtin):

| Counter | before | after |
|---|---|---|
| `hook::json_escape` process creations | 60 (20× `tr` exec) | 0 |
| `hook::emit_channels` process creations | 240 | 0 |
| `hook::resolve_read_slice_to 2` process creations | 20 | 0 |
| `hook::notice_once` process creations | 79 | 3 (1 `mkdir` + 1 `find` + harness) |
| `hook::buffer_stdin_to` (5 fires, fused fields) | 20 | 15 |

Slice acceptance is a Bash 4+ version check (CHANGES bash-4.0-alpha:
fractional `read -t`); it creates no TMPDIR file. PATH-visible `jq`
execs on a benign Bash call stay at 1. Notices and skip-notice JSON
are byte-identical.

*Method.* Kernel trace as above; PATH shim cannot see a builtin-only
fork. GNU Bash runs command substitution in a subshell even for builtins
(Command Substitution, Bash Reference Manual;
https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
Creation). No wall-clock claim: this host's spawn floor is sub-millisecond
and says nothing about the Windows spawn tax the budget binds to.

**0.32.11, fused stdin completeness and field extract.** 2026-09-06,
Linux CI host. The 0.32.10 table still carries two PATH-visible `jq`
execs on a benign Bash call: `jq -e .` (stdin JSON-complete check) plus
the dispatcher's primed `jq_fields`. After: `hook::buffer_stdin_to`
captures the payload in-process (`printf -v`, no command-substitution
subshell) and, when given the prime filters, uses `hook::jq_fields` as
the completeness check, so those two execs are one. Isolation
`$(source …)` forks are unchanged (#3685). Neither guard's decision
changed.

*Method.* Spawn census via a stable PATH shim (`plugins/performance/scripts/spawn-census.sh`),
`HOOK_TELEMETRY_SINK` unset, this repository as cwd. Host `spawn_probe`
characterized as measurable. Wall clock is p50/p95 of 20 samples after 2
warmup.

| Counter | before | after |
|---|---|---|
| `git status --short` PATH-shim spawns | 2 (`2 jq`) | 1 (`1 jq`) |
| `echo hello` PATH-shim spawns | 2 (`2 jq`) | 1 (`1 jq`) |
| Write of in-repo `.md` PATH-shim spawns | 5 (`3 git`, `2 jq`) | 4 (`3 git`, `1 jq`) |

The milliseconds are context on this cheap-spawn host. The durable figure
is the one `jq` process that disappeared. The remaining exec is the fused
payload parse. The three git processes on a Write are the
`hardcoded-path-check` probes previously measured and not folded.

**0.32.10, git probes that cannot change a benign Bash verdict.** 2026-09-06,
Linux CI host. The 0.32.9 table still carries five PATH-visible execs on
`git status --short` (`3 git` + `2 jq`). This entry is the three git
processes: two `git config --get alias.status[.command]` from
`block-noncanonical-commit` (git ignores aliases that hide current builtins,
so those lookups cannot expand `status` to `commit` and can false-block when
a leftover ignored alias names one), and one `git rev-parse --show-toplevel`
from `block-convention-violation` (the convention pair is only needed for a
commit subject or a `gh pr create --title`). After: builtins are not probed,
and the convention pair loads on first need. Neither guard's decision on a
real commit alias (`git ci`, `git qc`) changed. Deprecated builtins stay
probed (`whatchanged`: git.c `DEPRECATED` bit; git 2.51+ honors
`alias.whatchanged = commit`).

*Method.* Spawn census via a stable PATH shim (`plugins/performance/scripts/spawn-census.sh`),
`HOOK_TELEMETRY_SINK` unset, this repository as cwd. Same-session before
is `origin/main` at `5101f5a2` (the two guards only). Host `spawn_probe`
characterized as measurable (min 0.4 ms, spread 2.26×). Wall clock is
p50/p95 of 20 samples after 2 warmup.

| Counter | before | after |
|---|---|---|
| `git status --short` PATH-shim spawns | 5 (`3 git`, `2 jq`) | 2 (`2 jq`) |
| `echo hello` PATH-shim spawns | 3 (`1 git`, `2 jq`) | 2 (`2 jq`) |
| `git status --short` wall p50 / p95 | 58 / 59 ms | 42 / 43 ms |
| `echo hello` wall p50 / p95 | 53 / 55 ms | 41 / 42 ms |
| `git config --get alias.status[.command]` (`bash -x`) | 2 | 0 |
| `git rev-parse --show-toplevel` on `echo hello` (`bash -x`) | 1 | 0 |

The milliseconds are context on this cheap-spawn host. The durable figure
is the three git processes that disappeared. The remaining two execs are
the dispatcher's primed `jq` payload parse and stdin JSON-complete check.
The per-guard `$(source …)` isolation fork is still a function-level fork
the census does not count (#3685).

**0.32.9, `ps-command.sh` parse tax on the Bash dispatcher.** 2026-09-06,
Linux CI host. The 0.32.6 table still carries the remaining five PATH-visible
execs (`3 git` + `2 jq`); this entry does not change that count. `ps-command.sh`
(~41 KB) was sourced on every Bash fire: once in the dispatcher because
`hooks.json` passes `--lib`, and again inside each isolation subshell whose
guard had a file-scope `source` (the include guard is process-local, so a
parent `source` does not spare the forks). `ps::classify_git_command` returns
0 immediately on Bash, so those parses were wasted work. After: the dispatcher skips
`--lib` when `.tool_name` is `Bash`, and each guard sources the classifier only
inside `if [[ "$TOOL_NAME" == "PowerShell" ]]`. Neither guard's decision
changed.

*Method.* Spawn census via a stable PATH shim (`plugins/performance/scripts/spawn-census.sh`),
`HOOK_TELEMETRY_SINK` unset, benign `git status --short` payload. `bash -x` counts
`source …/ps-command.sh` lines. Wall clock is p50/p95 of 20 samples after 2
warmup on a host `spawn_probe` characterized as measurable (min 0.5 ms, spread
1.78×).

| Counter | before | after |
|---|---|---|
| Counted PATH-shim spawns | 5 (`3 git`, `2 jq`) | 5 (`3 git`, `2 jq`) |
| `source …/ps-command.sh` (`bash -x`) | 5 | 0 |
| Wall p50 / p95 (n=20) | 51.9 / 53.8 ms | 46.8 / 48.1 ms |

The remaining five execs are still the primed `jq` payload parse and the git
probes the classification guards run on a `git` command.

**0.32.6, remaining `dirname`/`sed` execs on the Bash dispatcher.** 2026-09-05,
Linux CI host. The 0.31.1 paired table still carries the pre-cut figures for the
whole Bash dispatcher (52.6 spawn-equivalents); this entry supersedes that
row's counted-exec half. Neither guard's decision changed. Every always-on
Bash guard located `hook-utils.sh` with `source "$(dirname …)"` even after the
dispatcher had already loaded the library, and the dispatcher copied
`hook::jq_fields` through `sed`. Those are PATH-visible execs; the per-guard
`$(source …)` isolation fork is a function-level fork the census does not
count, and is unchanged.

*Method.* Spawn census via a stable PATH shim (`plugins/performance/scripts/spawn-census.sh`),
`HOOK_TELEMETRY_SINK` unset, benign `git status --short` payload, same host as
the wall-clock pass. Wall clock is p50/p95 of 20 samples after 2 warmup on a
host `spawn_probe` characterized as measurable (min 0.5 ms, spread 1.42×).

| Counter | before | after |
|---|---|---|
| Counted PATH-shim spawns | 13 (`7 dirname`, `3 git`, `2 jq`, `1 sed`) | 5 (`3 git`, `2 jq`) |
| `dirname` | 7 | 0 |
| `sed` | 1 | 0 |
| Wall p50 / p95 (n=20) | 70.0 / 73.5 ms | 60.7 / 62.1 ms |

The remaining five execs are the one primed `jq` payload parse and the git
probes the classification guards still run on a `git` command; those were
measured and deliberately not folded earlier (0.31.1).

**0.32.5, the PostToolUse `if` rows.** 2026-09-05, Linux CI host. The three
PostToolUse verifiers accept five extensions between them (`cli-flag-verify` scans
`.md`, `.sh`, `.bash`, `.ps1` and `.psm1`; the other two scan `.md`), and every
other Write or Edit paid the dispatcher's spawn, library load and payload parse only
to early-exit inside each guard. The `Write|Edit` row now carries one handler per
extension, each with an `if` predicate (`Edit(*.md)` and so on; the field holds one
rule, so one row per extension is the documented shape), and Claude Code evaluates
the predicate before spawning: "The hook command only runs if the tool call matches
the pattern" (hooks reference, `if` field, raw `hooks.md` fetched 2026-09-05). Recheck when the
hooks reference changes how the `if` field is evaluated or lets one handler hold several rules.
`run-guards.test.sh` pins the predicate set to the union of the verifiers' own
`case "$FILE"` gates, so an extension added to a gate without an `if` row fails the
suite rather than silently never firing.

*Method.* Mean wall time of 15 dispatcher runs per row on an otherwise idle host,
`HOOK_TELEMETRY_SINK` unset, `bash -c :` spawn floor S = 3.2 ms interleaved, real file
text in every payload. The after figure for a non-matching write is not a
measurement of a faster process. No process exists to measure, because the
predicate fails before the spawn. The matching row is unchanged by construction.

| Per tool call | before | after |
|---|---|---|
| PostToolUse `Write` of an in-repo `.txt` (no verifier scans it) | 86.1 ms (26.9 S) | 0 processes |
| PostToolUse `Write` of an in-repo `.md` | 95.8 ms (29.9 S) | 95.8 ms (29.9 S) |

The same audit named `spelling` and `eol-normalizer` as the other two ungated
PostToolUse rows. Neither takes an `if` predicate: `typos` scans every file type
including extensionless ones, which that plugin's README records as a deliberate
absence of any extension gate, and `eol-normalizer` resolves every path through the
consuming repository's `.gitattributes` with no extension list at all. Their cost on
a `.txt` is work they are meant to do, not a spawn that early-exits.

**0.32.2, the two PostToolUse verifiers.** 2026-09-05, Linux CI host. The 0.31.1
table below still carries the pre-fix figures for `skill-reference-verify` (287.2)
and `cli-flag-verify` (32.0); this entry supersedes those two rows. Neither hook
changed what it checks. `skill-reference-verify` read every plugin manifest through
four processes each before deciding whether the write cited a skill at all, and
`cli-flag-verify` spawned its verifier script to read a cache file it could have read
itself.

*Method.* Mean wall time of 15 runs per row on an otherwise idle host,
`HOOK_TELEMETRY_SINK` unset. Milliseconds, with the spawn-equivalent alongside where the
spawn floor S was measured in the same pass (2.52 ms before, 1.83 ms after; the
host moved between passes, which is why the ratio, not the millisecond, is the
comparable figure). The `cli-flag-verify` probe is a markdown `Write` naming `gh`,
`claude`, `docker` and `kubectl`, three of the four installed, timed on three warm
runs with an `strace -f` pass counting `execve`.

| Row | before | after |
|---|---|---|
| `skill-reference-verify`, a `.md` citing a skill | 642.9 ms (334.8 S) | 63.8 ms (33.8 S) |
| `skill-reference-verify`, a `.md` citing nothing | 47.1 ms | 47.3 ms |
| ` ` the manifest index loop, isolated (74 manifests) | 468.5 ms | 5.2 ms |
| `cli-flag-verify`, warm cache | 119 to 136 ms | 55 to 79 ms |
| `cli-flag-verify`, cold cache (four `--help` calls) | 980.5 ms | 461.6 ms |
| ` ` `execve` per warm run, total / failed | 152 / 88 | 34 / 11 |

The no-reference path was never the cost, and it is unchanged. Of the 88 failed
`execve` before, every one was `env` walking `PATH` for `bash` on behalf of a
`#!/usr/bin/env bash` exec: four verifier spawns plus the telemetry sink, each
failing once per `PATH` entry ahead of `/usr/bin`. The 11 left are the sink's one
walk, which this plugin does not own. The cold-cache figure is host-bound (it is the
four binaries answering `--help`) and halves here only because the verifier's own
setup work shrank; a Windows Git Bash cold run has been reported at over 11 s and
is not reproduced on this host.

**0.32.0, the GitHub MCP write lane.** 2026-09-04, Linux CI host. The lane is a NEW
`hooks.json` row rather than a widening of the `Write|Edit|MultiEdit|NotebookEdit`
matcher, because an MCP matcher on the existing row
would have put the new tools' cost on every authored write. As a separate row it
fires only on `mcp__github__push_files` and `mcp__github__create_or_update_file`, also under a plugin-bundled `github` server (`mcp__plugin_<plugin>_github__<tool>`), so
the always-on write path pays nothing for it.

*Method.* Wall time of 20 to 30 dispatcher runs per payload, divided by the run
count, on an otherwise idle host, `HOOK_TELEMETRY_SINK` unset. Absolute
milliseconds rather than spawn-equivalents, because this is a same-host before/after on one
machine, and a spawn-equivalent only survives a host change for a spawn-dominated
hook.

| Per tool call | ms |
|---|---|
| `mcp__github__create_or_update_file` (1 file) | 47 |
| `mcp__github__push_files` (2 files) | 72 |

The per-file cost is one `jq` process, on a lane that fires only when a GitHub MCP
write is issued. The single-file tool spends none: its path and content are already
in the dispatcher's primed field set.

*The always-on `Write` path is unchanged, and that took a fix.* Both guards now ask
for `.tool_input.path`, and the dispatcher's cached `hook::jq_fields` is
all-or-nothing per call: one filter it cannot serve sends the whole call to an
uncached `jq`. Measured, that cost two extra spawns on EVERY Write/Edit: 50 ms to
60 ms. Adding the field to `run-guards.sh`'s `PRIME_FILTERS` returns it to the
dispatcher's single primed `jq`, now nine filters instead of eight: 51 ms before,
52 ms after, as the median of three 30-run batches per tree.

**0.31.1, the guard hot path.** 2026-09-02, Windows 11 + Git Bash. The dispatcher
in 0.31.0 cut the number of hook processes; this cut what each guard spends inside
one. Four guards did expensive setup before checking whether the payload could ever
produce a finding, and a fifth re-derived a constant on every command.

*Method.* The two trees are measured PAIRED: the base tree and the changed tree
alternate within each repetition, 3 repetitions of 4 timed trials, each trial
preceded by its own `bash -c :`. The host is shared, and its spawn floor moved from
42 ms to over 100 ms during the work, so measuring one tree fully and then the other
would attribute that drift to the change. Each case gets one plugin-data directory
for the whole case plus a discarded warm-up run, because Claude Code hands a hook the
same plugin-data directory for a whole session. `HOOK_TELEMETRY_SINK` was set, as it
is on this host. Figures are spawn-equivalents (hook wall divided by the same-run
spawn floor); S was 85.5 ms on the base pass and 101 ms on the changed pass.

*Sample.* The `Write` payloads name a file INSIDE the repository. Every Write and
verifier guard early-exits on a path outside the consuming repo, so an out-of-tree
scratch file measures a no-op rather than the guards.

| Per tool call | before | after | delta |
|---|---|---|---|
| PostToolUse `Write` (whole dispatcher) | 368.4 | 79.3 | 289.1 |
| ` ` `skill-reference-verify` | 287.2 | 26.0 | 261.2 |
| ` ` `stale-path-verify` | 33.8 | 24.4 | 9.4 |
| ` ` `cli-flag-verify` | 32.0 | 20.7 | 11.3 |
| PreToolUse `Bash` (whole dispatcher) | 72.8 | 52.6 | 20.2 |
| ` ` `block-convention-violation` | 12.8 | 3.0 | 9.8 |
| PreToolUse `Write` (whole dispatcher) | 38.6 | 28.5 | 10.1 |
| ` ` `secret-pattern-detection` | 15.8 | 10.0 | 5.8 |

All figures are spawn-equivalents. `skill-reference-verify` carried the whole
PostToolUse cost: it built a plugin name-to-directory index from every plugin
manifest, two `jq` processes each and 74 manifests here, before looking at whether
the written content cited a skill at all. Guards this phase did not touch move by up
to 1 spawn-equivalent between the two passes, which is the resolution of every figure
in the table.

*The PreToolUse `Write` line is not a gain.* A second paired pass on a quieter host,
12 trials per tree at a 42 to 47 ms spawn floor, put that delta at -0.9 with the sink
unset, -3.2 with it set, and -1.9 with it set and `CLAUDE_PROJECT_DIR` unset: at or
below zero every time. Two of the three guards on that path are untouched by this
phase and moved by 1.1 and 0.9 in the pass above, which is the same drift. The one
line this phase changed in `secret-pattern-detection` sits inside `emit_tel`, on the
branch taken only when `CLAUDE_PROJECT_DIR` is empty, so a session that sets it never
reaches the change. The other two rows do reproduce: the second pass put PostToolUse
`Write` at 307.5 and 341.9 against the 289.1 above, and PreToolUse `Bash` at 10.1 and
11.5 against 20.2, the pair in each case being the sink unset and the sink set.

**What remains, and why it is not reachable inside this plugin.** PreToolUse `Bash`
is still 52.6 spawn-equivalents against the fleet target of 8. Three things account
for nearly all of it, and none is a guardrails guard:

- **Telemetry still costs a sink dispatch, but only on the string-field guards.**
  `HOOK_TELEMETRY_SINK` is opt-in. The seven always-on Bash guards that emit
  `{tool,subject,form}` now build that object with `hook::json_str_object_to`
  (0 jq; byte-identical to `jq -nc --arg …` on this host). The envelope was
  already builtin (#3678). What remains on a wired sink is the fire-and-forget
  sink process itself, plus `jq` in the advisory guards that still pass
  `--argjson` findings arrays. The unwired default path is still zero
  telemetry spawns. The 0.31.1 paired figures above were taken before this
  cut and are not re-stated as current.
- **One subshell fork per guard.** Each guard runs in a `$(source ...)` subshell so
  its `exit` and `trap` behave as they do standalone. A guard that does nothing at
  all measures 0.6 to 0.9 spawn-equivalents, which is that fork. Eight guards on the
  Bash path is an irreducible floor of roughly 7 while the dispatcher keeps that
  isolation.
- **Per-guard classification work.** `block-dangerous-git` and `block-no-verify`
  parse the command text; that is the check itself, not overhead.

Three further cuts were measured and deliberately not made, because each costs more
in risk or churn than it returns: priming `hook::repo_root` in the dispatcher (worth
about 1 spawn-equivalent per calling guard, against 4 for telemetry on the same
path); replacing the `$(dirname ...)` in every guard's `source` line (the dispatcher
already makes `dirname` a shell function, so what remains is a fork under the noise
floor); and merging `hardcoded-path-check`'s two `git rev-parse` probes, which would
rework a security guard's scope logic to save one process.

**0.31.0, the dispatcher.** Measured with the fleet's hook fan-out harness
(`dotfiles/common/measure-claude-hook-fanout.sh`, one hook process per line, median of
3 runs, benign `git status --short` payload, Windows 11 + Git Bash, 2026-09-02, host
under concurrent agent load). Before: the eight per-Bash-call guards were eight hook
processes summing to **≈ 2,450 ms** (412 / 403 / 362 / 350 / 336 / 311 / 198 / 78 ms).
After: one hook process; `RUN_GUARDS_PROFILE=1` reports the per-guard slices inside it
as ≈ 167 / 163 / 197 / 18 / 233 / 253 / 156 / 37 ms, **≈ 1,220 ms** in total, the
remainder being fork cost, since each guard still runs in its own subshell so that its
`exit` and `trap` behave as they do standalone. That is a halving of the per-Bash-call
CPU cost and a drop from eight process spawns to one; that total was still above the
convention's ≤ 1 s typical ceiling on a loaded host, and the remaining remediation is
the guards' own per-call work (the subshell fork itself, and the external programs a
guard spawns on its hot path), not the dispatcher. The per-Write sets fell the same way:
three PreToolUse processes to one, three PostToolUse processes to one.

Per [`docs/contracts/hook-budget/README.md`](../../docs/contracts/hook-budget/README.md)
rule 1, widening an always-on hook's matcher states its measured share of the
fleet budget. `block-windows-drive-tmp` moved from `Bash|PowerShell` to that set
plus `Write|Edit|MultiEdit|NotebookEdit` in **0.30.0**, so the cost that
changed is the **per-`Write` tool call**, whose ceiling was then ≤ 1 s typical /
≤ 2 s worst-case. The contract now states each hook's budget as k × S
([The budget](../../docs/contracts/hook-budget/README.md#the-budget)).

**Method** (the convention's, unchanged): `EPOCHREALTIME` wall-clock around
direct hook invocation with a benign representative payload, a `Write` of a
short body to an ordinary repo path, with sets launched concurrently (`&` + `wait`)
to approximate the harness's parallel dispatch. Windows 11 + Git Bash,
2026-08-30.

**Host condition, stated because it changes how these numbers must be read.**
The measuring host was under heavy concurrent agent load: its `bash -c :` spawn
baseline measured **4,498 ms** against the convention's reference-host **≈ 80 ms**,
roughly 56× slower. Absolute milliseconds from this host are therefore not
comparable to the convention's figures. Every measurement below re-measures
`bash -c :` **interleaved with each trial** and reports the load-normalized
ratio (hook wall ÷ same-trial spawn baseline); the reference column converts
that ratio back at 80 ms. The spawn-equivalent figure is the stable one.

| Measured (n=12 interleaved trials) | spawn-equivalents | @ 80 ms reference host |
| --- | --- | --- |
| `block-windows-drive-tmp` alone, one `Write` payload | 6.31 | ≈ 505 ms |
| guardrails per-`Write` PreToolUse set BEFORE (2 hooks, concurrent) | 12.59 | ≈ 1,007 ms |
| guardrails per-`Write` PreToolUse set AFTER (3 hooks, concurrent) | 12.34 | ≈ 987 ms |

**The measurement that holds is the hook's own cost, ≈ 6.3 spawn-equivalents,
≈ 505 ms of reference-host work per `Write`.** The set rows are reported for
completeness and must not be read as a delta, because they do not resolve one:
`AFTER` measures *lower* than `BEFORE`, and adding a hook cannot make a set
faster. A separate **paired A/B** (n=15, BEFORE and AFTER launched back to back
inside each trial in alternating order so load drift biases both arms equally)
came out at a mean **1.26×**, but its per-trial ratios span **0.55×–1.82×**.
Several trials put AFTER *faster* than BEFORE, which is physically impossible
and is the host's noise, not the hook's cost. **On this host the set-level delta
is below the noise floor and this accounting does not state one.** What can be
said: the harness dispatches matching hooks in parallel, so the set wall is the
max of its members rather than their sum, and a member costing ≈ 505 ms joining
a set already walling at ≈ 1 s cannot raise that wall by more than its own cost
and will usually raise it by less. A re-measurement on a quiet reference host is
the way to replace this bound with a number, and is the follow-up to do.

**Share of the budget, and the overage.** The convention's ceiling was then
≤ 1 s typical / ≤ 2 s worst-case **per tool call, counting `PreToolUse` and
`PostToolUse` together for one matcher**, so the set of hooks sharing that budget
is larger than the table above measures: guardrails also runs three `PostToolUse`
verifiers on `Write|Edit`, and the fleet's binding accounting for the whole
per-`Write` set is **≈ 1.9 s** (two formatters plus three guardrails verifiers),
already over the typical ceiling before this change and deeper into overage than
the PreToolUse-only slice measured here suggests. Against that set the
guard's own **≈ 505 ms is ≈ 25% of the ≤ 2 s worst-case ceiling as an upper
bound on its contribution**, and less than that in practice because it is
dispatched in parallel rather than added. Per the convention's rule 2 the budget
does not relax to absorb the overage: remediation is guardrails' own
spawn-reduction work (#1403), and this change offsets part of the spawn cost it adds. It removes
the `printf | tr` fork-and-exec pair from the shared normalizer and stops
resolving the telemetry subject in a subshell when no sink is wired, both costs
the pre-existing per-Bash-call lane was paying on every call. Operators who
cannot afford the addition have the per-hook kill switch below.

## Per-hook kill switches

Each guard is toggled by its own `userConfig` boolean, default **on**, except the two
behavioral-class advisories `workflow-resilience-check` and `flag-commit-pr-skill-bypass`, which
have been default **off** since 0.20.0 per #2021, `block-credential-read`, default
**off** because its measured precision is below the bar
([guard precision](../../docs/contracts/hook-precision/guard-precision.md)), and
`block-main-checkout-edit`, default **off** because a person who works on the default branch of a
solo repository would have every edit denied. Set a switch to `true` to opt in, or to `false`
for a clean no-op. Each per-hook switch
disables one guard without touching the others. The [git hooks](#git-hooks) run without
Claude Code, so they have no switch here: a clone turns one off by declining its entry.

| Guard | Option |
| ----- | ------ |
| secret-pattern-detection | `secret_pattern_detection_enabled`, `secret_pattern_detection_allowed_roots`, `secret_pattern_detection_skip_gitignored` |
| hardcoded-path-check | `hardcoded_path_check_enabled` |
| block-no-verify | `block_no_verify_enabled` |
| block-dangerous-git | `block_dangerous_git_enabled` |
| block-windows-drive-tmp | `block_windows_drive_tmp_enabled` |
| block-exported-msys-pathconv | `block_exported_msys_pathconv_enabled` |
| block-root-delete-target | `block_root_delete_target_enabled`, `block_root_delete_target_allowed_roots`, `block_root_delete_target_protected_trees` |
| block-cd-prefix, subagent-shell-context (`cd`-prefix clause) | `block_cd_prefix_enabled` |
| block-main-checkout-edit | `block_main_checkout_edit_enabled` |
| block-foreground-wait | `block_foreground_wait_enabled`, `block_foreground_wait_script_runners` |
| block-pr-poller | `block_pr_poller_enabled` |
| block-credential-read | `block_credential_read_enabled` |
| block-cross-domain | `block_cross_domain_enabled` |
| merge-guard | `merge_guard_enabled` |
| block-lane-pr-disable-auto | `block_lane_pr_disable_auto_enabled` |
| block-fix-request-post | `block_fix_request_post_enabled` |
| block-github-post-content | `block_github_post_content_enabled` |
| block-body-format-violation | `block_body_format_violation_enabled` |
| block-noncanonical-commit | `block_noncanonical_commit_enabled` |
| block-convention-violation | `block_convention_gate_enabled` |
| settings-write-ask | `settings_write_ask_enabled` |
| connected-page-gate | `connected_page_guard_enabled` |
| workflow-resilience-check | `workflow_resilience_check_enabled` |
| flag-commit-pr-skill-bypass | `flag_commit_pr_skill_bypass_enabled` |
| warn-plugin-cache-walk | `warn_plugin_cache_walk_enabled` |

Set them interactively with `/plugin configure guardrails@<marketplace>`, or headless on the
install command:

```shell
claude plugin install guardrails@<marketplace> --config hardcoded_path_check_enabled=false
```

Where options are set is covered under "How to set these" below. The per-repository
team file, `docs/conventions/guardrails.yaml`, is described under Option details
(`unpinned_lease`, `deny_on_crash`) and in the block-fix-request-post row (`fix_request_post`).

One further option tunes the hooks' shared plumbing rather than a single guard:

- **`stdin_read_timeout`** (number, default `2`, minimum `1`). Idle bound in
  seconds on reading the hook payload from stdin. Any byte arriving resets it,
  so a large or slowly-delivered payload is never cut off while it is still
  coming; it fires only once the pipe has gone silent for that long, at which
  point a blocking guard fails **closed** (`exit 2` with a `BLOCKED:` reason)
  whatever arrived, rather than let an unscanned tool call through; the same
  holds for text that is not JSON. The one allowed shape is a well-formed JSON
  prefix on a pipe that then **closes**. That is the harness's payload cut
  short in transit, a fault the command did not cause and the agent cannot
  stage, so the guard allows the call with a visible notice instead of
  blocking it. A stall on the same prefix is deliberately not given that
  allowance: payload size and host load both move it, so it stays a block, and
  some genuine stalls are still denied for it. On a shell whose `read -t`
  accepts fractional values the bound is read in four slices, so a stall is
  declared within a quarter of the configured interval of it. That quarter is
  the limit of the approximation, and it waits longer rather than
  declaring a live producer dead. Where fractional timeouts are unavailable (Bash
  3.2, the macOS system shell) the bound is read as one window instead, and a
  producer that sends bytes and then goes silent can take up to **two** intervals
  to be declared stalled. A value this shell's
  `read -t` will not accept, or `0`, which would make the read consume nothing,
  falls back to the default rather than disabling the guards. You should not
  need to change it.

## Consumer seams

The guards scope and tune themselves to your repository. They ship no
repo-specific policy of their own:

- **Project scoping.** `secret-pattern-detection` and `hardcoded-path-check`
  only police files under `$CLAUDE_PROJECT_DIR`; a write into a sibling repo is
  that repo's concern. With no active project (`CLAUDE_PROJECT_DIR` unset),
  or a project dir that is **not a git working tree** (a home-directory
  session, say; Claude Code sets the project dir for any directory), the two
  diverge by threat model: `hardcoded-path-check` skips entirely. Such a
  target (a `$HOME` dotfile, a machine-local `.claude/*.conf`) is
  machine-local, not a portable repo artifact, and outside a work tree the
  gitignore allowlist below could never exempt it, while secret scanning
  fails **closed** and scans anyway (secrets are dangerous anywhere).
  Secret scanning still declines a temp-tree file when the project dir is set
  and lies outside the temp tree.
- **Gitignore is the allowlist.** `hardcoded-path-check` skips any file
  `git check-ignore` matches against your `$CLAUDE_PROJECT_DIR`. Put
  machine-local files (`settings.local.json`, `.venv/`, …) in your
  `.gitignore` and they are exempt automatically. (Applies within an active
  project; with none, the hook already skips per the scoping rule above.)
- **Secret allowlist.** A generic built-in allowlist exempts dependency caches
  (`.venv/`, `node_modules/`), `.env.example` / `.sample` / `.template`
  placeholders, `tests/fixtures` / `tests/testdata` trees, `settings.local.json`,
  `CLAUDE.local.md`, and hook scripts. Two opt-in options exempt your own local
  notes: `secret_pattern_detection_allowed_roots` and
  `secret_pattern_detection_skip_gitignored` (see [Option details](#option-details)).
- **CLI-flag tuning.** `cli-flag-verify` checks a default binary set
  (`claude gh dotnet docker kubectl terraform az aws`); override with the
  `CLAUDE_PLUGIN_OPTION_CLI_FLAG_VERIFY_BINS` environment variable (`bin1,bin2,…`) in the
  committing environment and skip binaries with `CLAUDE_PLUGIN_OPTION_CLI_FLAG_VERIFY_SKIP_BINS`.
  `npm` is **excluded by default**, alongside
  `git` and `npx`, because every npm config key is a flag on every subcommand
  (`npm <command> --key=value`), so per-subcommand `--help` is non-exhaustive by
  design and the authoritative list (`npm config ls -l`) prints `prefix = "…"`
  rather than `--prefix`. A generic `--help` parser cannot consume it, and
  verifying against one produces false "unknown flag" findings. Re-add it with
  `CLAUDE_PLUGIN_OPTION_CLI_FLAG_VERIFY_BINS` if your project wants it checked anyway.
  `az` prints its global arguments (`--only-show-errors`, `--output`, `--query`)
  only under a leaf command's help, so an `az` flag missing from the resolved
  help is also looked up in `az version --help`.
- **Hook-manager prefixes.** `block-no-verify` reads its recognized
  hook-manager disable-env-var prefixes from `block_no_verify_hook_manager_prefixes`
  (comma list, default `lefthook, husky, pre_commit, simple_git_hooks`). Add a
  manager your project uses, or narrow the set. Values are reduced to identifier
  characters before use, so a consumer value can never inject regex metacharacters.
  The manager-agnostic `--no-verify` / `-n` and `core.hooksPath=` checks run
  regardless of this list.
- **Skill-availability gating.** `flag-commit-pr-skill-bypass` resolves
  `enabledPlugins` the way Claude Code merges it across scopes: user-global
  (`$CLAUDE_CONFIG_DIR/settings.json`, else `~/.claude/settings.json`) as the
  base, the project's `.claude/settings.json` overriding it, and
  `.claude/settings.local.json` overriding that. A local override counts only
  for a key the project already declares: CC ignores a local-only key per
  [anthropics/claude-code#27247](https://github.com/anthropics/claude-code/issues/27247).
  Each exact `source-control@…` key is resolved independently; if ANY resolves
  enabled the advisory fires. So a plugin enabled **only** at user-global (a
  common install) still triggers it. The project need not carry its own
  `settings.json`. Missing/uncertain state (no key enabled at any scope, no jq)
  fails quiet. It never advises toward a skill that is not enabled for the session.
- **Coverage manifest.** `hooks/coverage.json` declares, per guard, which
  baseline permission families and exact patterns it blocks by default (today
  `block-dangerous-git` covering `destructive-bash-deny`) and the levers that
  narrow or switch it off (`block_dangerous_git_enabled`,
  `block_dangerous_git_allow`). The `harness-config` plugin's `audit` skill reads
  it to demote a missing baseline deny pattern to `info` when the family is
  already blocked by a live hook, citing the manifest and naming the options that
  narrow or switch it off as the residual. It is data, never executed, and adds no per-call latency;
  `coverage-manifest.test.sh` pins it to the guards it describes.
- **Portable command-safety core.** `core/dangerous-git-policy.mjs` (backed by
  `core/shell-parse.mjs`) exposes the `block-dangerous-git` policy with no Claude
  Code hook envelope coupling, both as an ES module (`evaluateDangerousGitCommand`)
  and as a standalone CLI (`node core/dangerous-git-policy.mjs --command "..."`)
  returning `{ decision, reason, ruleId, form, findings }` JSON for Antigravity,
  Cursor, Codex, CI, or custom wrappers. `hooks/block-dangerous-git.mjs` wraps it
  as a `k = 1` standalone Node Claude Code `PreToolUse` adapter (zero
  `exec-bash.mjs`, `bash`, or `jq` spawn overhead) while `hooks/hooks.json` keeps
  the shared `run-guards.sh` dispatcher row until the sibling Bash guards move to
  Node.

## Telemetry (opt-in)

Every guard emits one structured [hook-telemetry](../../docs/contracts/hook-telemetry/README.md)
envelope per run to whatever `HOOK_TELEMETRY_SINK` names, carrying `status`
(`blocked` on a guard block, `ok` otherwise), `duration_ms`, and a privacy-safe
`data` payload (category **labels** only, never a secret value, matched path,
or full command). With `HOOK_TELEMETRY_SINK` unset, emission is a no-op and the
guards behave exactly as before.

## Requirements

- **shfmt v3.14.x (v3.14.1 or later, below v3.15.0)**, which the guards read every Bash and
  PowerShell command through. Without it the guards deny every Bash and PowerShell call they read,
  naming the cause. An older build is used as found and may read some commands differently. The
  setup check warns on v3.15.0 and later: v3.15.0 rejects some valid bash
  ([mvdan/sh#1494](https://github.com/mvdan/sh/issues/1494)) and accepts a here-doc with no closing
  line, which the guards refuse on every version because bash and the parser may disagree on where
  its text ends.
  A command holding extglob syntax (`@(…)`, `!(…)`, `+(…)`, `*(…)`, `?(…)`) is refused: shfmt and
  bash do not read those patterns the same way (`reference/shfmt-parse-differences.md`). When
  merge-guard, block-github-post-content or block-fix-request-post cannot read a PowerShell command
  as bash, its reason names the PowerShell construct (an `@(…)` array, a splatted `& gh @var`, or
  `(…)` grouping or a method call), outside quoted text. When the command names gh or holds an
  array or splat, the reason also says to run gh posts and merges from the Bash tool with literal
  arguments. In a
  cloud session (`CLAUDE_CODE_REMOTE=true`) a SessionStart step installs the pinned, hash-checked
  build into `~/.local/bin`.
- **bash 5.0+** and **jq**, the guards' runtime. Without **jq**, the guards that
  block irreversible operations deny every Bash and PowerShell call, with one
  line naming jq per call, and the other guards skip their work after one
  notice per session, never a silent disable.
- **Node.js** on `PATH`. Every guard row starts through `hooks/exec-bash.mjs`, which finds bash
  and runs the guard; the script declares no minimum Node version. The exec-form row needs `node`
  resolvable on `PATH`. Every `PreToolUse` guard row except `Workflow` sets `"onFailure": "block"`,
  so on Claude Code 2.1.295 or later a row that cannot start, because `node` or bash is missing, or
  that times out, denies the call. An older client ignores the key, and such a row enforces nothing
  ([hook budget](../../docs/contracts/hook-budget/README.md#which-rows-set-onfailure-block)).
  `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"` reports a missing `node` or `jq`. With `jq` missing the guards deny
  that Bash call too, and the denial names `jq`; `/guardrails:setup check` still reports it from its
  load-time rows. With harness-ops enabled, its shell-form
  `SessionStart` row warns the user once per session that `node` is missing, whichever guards are
  on; without harness-ops nothing does
  ([prerequisites convention](../../docs/contracts/prerequisites/README.md#hook-notices)). Pointer: for how an exec-form `command`
  resolves, see <https://code.claude.com/docs/en/hooks#exec-form-and-shell-form>; for a hook that
  cannot start, see <https://code.claude.com/docs/en/hooks#other-exit-codes>; for where
  `SessionStart` stdout goes, see <https://code.claude.com/docs/en/hooks#exit-code-0>; for
  `systemMessage`, see <https://code.claude.com/docs/en/hooks#json-output>.
- On Windows, **Git Bash** (the hooks run via Git Bash's bash).
- `cli-flag-verify` runs `<bin> --help` for the binaries it scans; findings
  require those binaries on PATH (missing binaries are skipped, never flagged).

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install guardrails@melodic-software
```

Then verify the runtime prerequisites with
`node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`, and the active guards with
`/guardrails:setup check`; `/guardrails:setup apply` resolves anything those report with guidance. `/guardrails:setup apply install-git-hooks` registers the
[git hooks](#git-hooks) (commit convention, secrets and paths, flags and references) for this
clone or, with `scope=shared`, for every clone.

## Configuration

### Option details

**`merge_guard_enabled`.** `--admin` and `--auto` merges are judged too. The hold labels are
`do-not-merge`, `pr-verify-failed` and `security: outside-actor`, in any case, and those the
tracker binding's `merge_hold_labels` adds. While that setting is not a list of labels, or the
binding file does not parse, every merge is refused, the one that corrects it too, so a person
merges that one on GitHub. A failed check is a
`failure`, `timed_out`, `cancelled`, `action_required`, `startup_failure` or `stale` run, or a
commit status in `failure` or `error`. A failed check the base branch does not require is exempt
on a PR that changes a workflow or action file and whose run loaded the base branch's copy. Where
pr-verify judges the PR, a merge waits for a PASS at its head until 30 minutes after the head's
last check finished, then runs with a notice. An `--admin` merge into a base branch that uses a merge
queue is blocked. The guard also blocks removing the `pr-verify-failed` label, and removing
another hold label (`security: outside-actor`, `do-not-merge`, `needs-human`, `needs-session`),
except a lift of one of the last three as one command that first passes its checks guard. The merge-guard row under [The guards](#the-guards) lists every condition and merge path.

**`merge_guard_ignored_checks`.** Lists `<app slug>:<check name>` entries the merge guard never
judges as pending or failing, the only way a failed check is cleared. Adding
`@<owner>/<repo>:<base branch>` ignores that check only on a pull request into that base branch of
that repository; `<owner>/<repo>` matches without case (as GitHub repository names do),
`<base branch>` matches with case (as git refs do), and every entry is still matched whole so a
check name holding `@` stays matched when unscoped. The default
(`github-actions:Merge,github-actions:merge`) names the pr-merge lane's merge job, which runs as the
merger rather than a gate, by display name and by job id. Empty judges every check.

**`secret_pattern_detection_allowed_roots`.** For credentials you keep on purpose in local notes
that are never committed, such as a notes directory under home that is not a repository. Only you
set it. It is read from the hook's own environment, never from the tool call. A Write, Edit or
NotebookEdit that holds a token is not blocked when its target's real path is strictly under a
listed directory, so a symlink under a root that points outside it is still scanned and a path
outside whose real path lands under one is not. The root itself, a sibling that shares its name
prefix, a target spelled with a `.` or `..` segment, and an existing file with a second hard link
are scanned. On Windows only a drive-letter target (`C:/...`) is judged. An entry that is relative,
empty, UNC, holds a glob character, a line break or a `..` component, is not an existing directory,
or resolves to a filesystem root, a home directory (`HOME`, `USERPROFILE`) or a directory holding
one grants nothing. When neither `HOME` nor `USERPROFILE` is set, or a set one is relative or
missing, no entry grants. `~` is not expanded, so write each entry absolute. The option never
applies to a GitHub MCP write, whose content leaves the machine.

**`secret_pattern_detection_skip_gitignored`.** For a gitignored notes folder such as `.work/` in
each checkout and worktree, without listing every one. When `true`, a Write, Edit or NotebookEdit
that holds a token is not blocked when `git check-ignore` reports its target ignored by the
repository that holds the target, asked from the target's nearest existing directory, so it works
in a session started at home too. A tracked file, a file that is not ignored, a file in no
repository and a symlink are scanned, and so are an existing file with a second hard link and a
target spelled with a `.` or `..` segment. On Windows only a drive-letter target is judged. Anything
that can write `.git/info/exclude` or a `.gitignore` can make a path ignored without a tracked
diff. The option never applies to a GitHub MCP write.

Neither option changes the [`pre-commit-content`](#git-hooks) git hook: it still judges the lines a
commit adds, a force-added ignored file included. That backstop runs only in clones where
`/guardrails:setup apply install-git-hooks` ran, and a clone can decline it, so a file either
option exempts is checked at commit time only there.

**`block_dangerous_git_enabled`.** The `push --force-with-lease` case blocked is one that leases
against a value git resolves at push time, meaning either no expected value, or an expectation that
is not an object id of the repository's own hash width.

**`block_dangerous_git_allow`.** The full token set: `push-force`, `push-lease-unsafe`, `push-delete`,
`reset-hard`, `clean-force`, `checkout-dot`, `restore-dot`, `checkout-force`, `local-partial-source`, plus the PowerShell
fail-closed sink shapes `ps-unparsable-dynamic-invocation`, `ps-unparsable-launcher`,
`ps-unparsable-special-construct`, `ps-unparsable-herestring-unbalanced` and
`ps-unparsable-herestring-subexpr`. block-no-verify honors the same sink tokens, so one entry clears
a mutating block both guards hold; a command still unreadable after five granted sink rounds is
refused whatever the list holds. Empty blocks all.

**`block_dangerous_git_unpinned_lease`.** The unpinned lease is `--force-with-lease` or
`--force-with-lease=<ref>` with `--force-if-includes`, or the empty expect
`--force-with-lease=<ref>:`. It passes by default: git-push(1) documents `--force-if-includes` as
the mitigation for a lease a background fetch could satisfy, and the empty expect as "the ref must
not exist". `block` allows only `--force-with-lease=<ref>:<full-sha>`; any other option value
acts as `allow`. Either layer set to `block`
blocks it: this option, per user, or `unpinned_lease: block` in the repository's
`docs/conventions/guardrails.yaml` (schema `schemas/guardrails.schema.json`). The team file is read
from the session's repository (the payload's cwd) at its local `origin/HEAD`, never the working tree
or index, so an edit and `git add` do not set it. A missing ref, file or key, a file that does not
parse, or any other value keeps `allow`; the last two say so. Adding `push-lease-unsafe` to
`block_dangerous_git_allow` lets the unpinned lease through under either layer.

**`deny_on_crash`.** Names the guards whose crash denies the tool call. A guard crashes when it
exits with a status it did not choose, such as an unbound variable under `set -u` (the abort
boundary in "Every hook says so when it could not run", under Scope notes). By default such a guard allows the call
with the "guard did not run" notice, because the Bash guards sit on the hottest path and a guard
that denies on its own crash could block every shell command, including the ones that would fix
it. A named guard exits as a block instead, and its notice says the call was denied and how to
take the guard off the list. A name is the hook's file name without `.sh`, such as
`block-dangerous-git`, for a hook that runs before the tool call (`PreToolUse`); `run-guards`
names the dispatcher. A `PostToolUse` or `SessionStart` hook gates no call, so its name counts as
unknown. A guard either layer names denies: this
option, per user, as a comma-separated list, or a `deny_on_crash` list in the repository's
`docs/conventions/guardrails.yaml` (schema `schemas/guardrails.schema.json`). The team file is read
from the session's repository (`CLAUDE_PROJECT_DIR`, else the hook's working directory) at its
local `origin/HEAD`, never the working tree or index. Both layers are read only when a guard
crashes, so a call that does not crash starts no extra process. An unknown name is ignored and
reported once per hook process, in its first crash notice; no name stands for every guard, not
even `all` or `*`. A team file that does not parse is named in that notice and its list is not read. The
deny cases in Scope notes (a stdin timeout, a NUL payload, a handler killed at its timeout, a dispatcher
that ends without a verdict) are unchanged.

```yaml
# docs/conventions/guardrails.yaml
deny_on_crash:
  - block-dangerous-git
```

**`block_windows_drive_tmp_enabled`.** One switch covers both lanes: Bash/PowerShell commands and
Write/Edit/NotebookEdit file paths. On Git for Windows, a Bash-tool `/tmp` that
cygpath/mount shows is the usertemp mount of `%TEMP%` is not blocked; `/c/tmp`, `C:\tmp`,
drive-root `\tmp`, PowerShell `/tmp`, and the file-path lane still are. `curl -o`/`--output` and
`wget -O`/`--output-document` destinations are judged the same way as cp/mv.

**`block_exported_msys_pathconv_enabled`.** Either shape switches off conversion for later
commands, letting an unconverted `/d/...` reach git as `<current-drive>:\d\...`; a prefix on a
non-shell command word and a bare assignment are not matched.

**`block_main_checkout_edit_enabled`.** Off by default. To deny an edit to a file that is not
git-ignored in a main checkout on its default branch, set this option to `true` as
[How to set these](#how-to-set-these) describes.
There is no per-repository opt-out. A repository with no `origin/HEAD` is never denied; run
`git remote set-head origin --auto` in it to turn the guard on there.

**`block_root_delete_target_enabled`.** Blocks a Bash recursive `rm` whose target normalizes to a
filesystem root: `/` and `/*`, the MSYS-translated bare backslash (`rm -rf "\\"` and a dangling
`rm -rf \`, the shape that cost a whole volume in anthropics/claude-code#92593), `~`, a literal
`$HOME` / `${HOME}`, a drive root (`C:\`, `c:/`, `C:`), an MSYS, WSL or cygdrive drive root (`/c`,
`/mnt/c`, `/cygdrive/c`), and a UNC share root (`//server/share`). A recursive `rm` carrying
`--no-preserve-root` is refused whatever it targets, and long options are matched on any
unambiguous prefix as coreutils reads them. The command word is resolved through a launcher and its
operand-taking options (`sudo -u bob rm`), and a child shell's operand is re-parsed
(`bash -c '...'`). Quoted prose that merely names such a command is not matched, because the
command word of that segment is not `rm`. It also refuses an empty operand (`rm -rf ""`), a bare
variable operand (`$X`, `"$X/"`, `"$X"/*`, `$X$Y`, any `${...}` form, `"${X:?}/"` included), and, when the
payload carries a cwd, a target that resolves outside the payload cwd's git toplevel and is not
strictly under a temp root, the session scratchpad, a background session's `$CLAUDE_JOB_DIR/tmp`
(when the hook's own environment names it, as below) or a root you list in
`block_root_delete_target_allowed_roots` (`rm -rf ../../..`, `rm -rf ~/Documents/x`,
`cd / && rm -rf *`, `rm -rf /c/Users/*/.claude`, a `link/` that points outside). Braces are
expanded and each alternative judged (`rm -rf {/c,x}`), a glob before the last component is
expanded and each match judged as a literal path, and a relative path after a cd it can read but
not follow (a relative cd while CDPATH is set, a glob target with no match or several) is refused.
The judgment is bounded (512 targets, 256 glob entries, 25 seconds of wall time) and refuses past a
bound. A target it cannot place (a fully quoted expansion other than HOME, a relative path after a
non-literal cd) is left alone. That is a measured decision
([#9770](https://github.com/melodic-software/claude-code-plugins/issues/9770)): refusing an operand
that still holds an expansion (`rm -rf "$X/build"`) fired on 900 of 5,926 delete-shaped commands in
one operator's recorded corpus, and in at least 145 of them the target, with the value the command
assigned substituted, was inside an allowed root. A blocking check ships with zero false positives
([enforcement ladder](../../docs/contracts/enforcement-ladder/README.md)),
so the guard does not refuse it. The suite replays every decision case of the retired user-level
destructive-removal engine; where a row's expected exit differs from the engine verdict its label
names, the difference is deliberate. With the same payload cwd, a protected tree is refused ahead of
every root above, the working tree included: a `.git`, and a directory holding one, so a throwaway clone under temp
too; the git toplevel itself; every worktree root git has registered for that repository (the
first 256, read from its `worktrees/*/gitdir` files); anything under `~/.claude`, so every delete
in a working tree there, except a path strictly under the `tmp` of a background session's own job
directory: when the hook's own environment carries `CLAUDE_JOB_DIR` as an absolute path with no
glob character or `.`/`..` component, naming a job directory that is not a symlink, resolves to a
direct child of `~/.claude/jobs`, is owned by the current user and holds a regular `state.json`
whose top-level `resumeSessionId` (the job's current session, which a `/clear` moves on while
`sessionId` keeps the first) equals the payload's `session_id`, and whose `tmp` resolves to its own
`tmp` and not another job's, that `tmp` is judged like the session scratchpad (the directory itself
and its glob stay refused), and without the variable, or with a job another session runs, nothing
there is allowed (a settings `env` block naming another of the same user's jobs grants nothing); a
checkout's `.work/reaped`, the source-control worktree reaper's recovery store (a `.work/reaped`
beside a `.git` file or directory), anything in it, the `.work` holding it, a glob in that `.work`
whose matches reach the store, and a glob in the checkout whose matches reach that `.work`
(`rm -rf .w*`); Claude Code's
temp tree, `<temp>/claude-<uid>` (`%TEMP%\claude` on Windows) or the base the payload scratchpad
sits in, where the base, a project or session directory and another session's scratchpad are
refused and this session's own scratchpad is judged as before (inside a temp root that lies in
that tree, only another session's scratchpad is refused); and the trees in
`block_root_delete_target_protected_trees`. A directory holding any of them, or a glob whose matches
do, is refused too. A glob is read as bash reads it with dotglob off, unless the command names
`dotglob`, `GLOBIGNORE` or `globdots`, and on the PowerShell tool, whose `*` matches dot names.
`.git` is matched in any case, and on Windows with a trailing dot or space. A path named under a
`.git`, the toplevel or a worktree root is not refused, and neither is the toplevel's bash glob,
which leaves its `.git` in place. Not seen: a repository nested below the target other than those, a
directory holding a `.git` that a glob in the last component matches, and a glob option the shell
had on before the command (a shell snapshot's `dotglob`). On the PowerShell tool the same target
classes are refused for `Remove-Item -Recurse` (and aliases `ri`/`rm`/`rd`/`rmdir`, with `-r`/`-rec`
as unambiguous prefixes) and for `cmd /c rd /s` / `rmdir /s` / `del /s`, without loading the shared
PowerShell classifier.

**`block_root_delete_target_allowed_roots`.** The list ADDS TO the temp roots and the session
scratchpad the guard already allows. Only you set it, because it is read from the hook's own environment,
never from the command text, so an agent cannot grant itself a root with a `VAR=...` prefix or a
flag. Targets are compared by real path, so a symlinked root or target is judged where it lands, a
sibling that only shares the name prefix is refused, and a symlink under a root that points outside
it stays refused. A listed root itself and its glob are refused, like a temp root. Every other
refusal stays in force whatever is listed: a filesystem root, `~`, `$HOME`, a drive root, a UNC
share, `--no-preserve-root`, an empty or bare-variable operand, a glob that escapes, and a `..`
escape. An entry that is relative, empty, UNC, holds a glob character, a line break or a `..`
component, or resolves to a filesystem root or HOME grants nothing, and no listed root lets through
HOME or a directory holding it. The kill switch, not this option, is the whole-guard lever.

A **name-prefix entry** ends in one `*` after a literal name, for example `D:/worktrees/.tmp-*` for
the throwaway test directories agents create beside their worktrees. It allows only a direct child
of that directory whose name starts with the text before the `*` and has at least one more
character (`D:/worktrees/.tmp-6527`), and never one that is itself a symlink. It refuses the
directory, the bare prefix (`.tmp-`), a sibling (`D:/worktrees/other-worktree`), anything below a
matching child, a glob such as `rm -rf D:/worktrees/.tmp-*`, and a `..` escape. It also refuses a
name ending in a dot or a space, which Windows trims (`.tmp-.` names `.tmp-`), and a trailing-slash
operand whose child does not exist yet, because a link the same command creates would be followed. The `*` marks the
form because an entry holding a glob character granted nothing before, so no entry that already
allowed something changes meaning. The directory follows the rules above, and a name with any other
glob character grants nothing. An alternative that needs no entry: point the user-level `TEMP` or
`TMPDIR` at a directory on the drive you want, which the guard already treats as a temp root.

A **segment entry** has one `*` that is a whole path segment, followed by one literal name, for
example `D:/worktrees/*/.work` for the scratch each worktree keeps. It allows only a path strictly
under that name inside a direct child of the directory before the `*`
(`D:/worktrees/wt-a/.work/tmp`), and never one that is itself a symlink. It refuses the named directory itself
(`D:/worktrees/wt-a/.work`) and its glob, a sibling of it (`D:/worktrees/wt-a/src`), the same name
at any other depth (`D:/worktrees/wt-a/b/.work/tmp`), a one-level name or a target ending in a dot
or a space, which Windows trims (`.work/...` names `.work`), and a trailing-slash operand whose
target does not exist yet. The protected trees are judged first, so a `.git` or a worktree root
stays refused. The directory before the `*` follows the rules above. An entry whose `*` shares a segment with
other text (`D:/worktrees/wt-*/.work`) or that holds a second `*`, any other glob character, a name
of `.` or `..`, or more than one name after the `*` grants nothing.

**`block_root_delete_target_protected_trees`.** The list ADDS TO the protected trees the guard
already refuses, and wins over every allowed root, the working tree and the temp roots included.
A recursive delete of a listed directory, of anything under it, or of a directory holding it is
refused, and so is a glob whose matches reach one (`rm -rf /data/*` with `/data/keep` listed).
Like the allowed roots, only you set it: it is read from the hook's own environment, never from
the command text, and targets are compared by real path. An entry that is relative, empty, holds
a glob character, a line break or a `..` component, names a drive path on a host without drive
letters, or resolves to a filesystem root protects nothing; the rest of the list still applies.

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `secret_pattern_detection_enabled` | boolean | `true` | Blocks writes containing high-confidence secret or credential patterns. On by default. |
| `secret_pattern_detection_allowed_roots` | string | *(none)* | Comma-separated absolute directories; a Write, Edit or NotebookEdit whose real path is strictly under one is not scanned for secrets. Empty by default. A commit is still checked only in clones where /guardrails:setup apply install-git-hooks ran. Limits: README Option details. |
| `secret_pattern_detection_skip_gitignored` | boolean | `false` | When true, a Write, Edit or NotebookEdit to a file its own repository ignores is not scanned for secrets. Off by default. A commit is still checked only in clones where /guardrails:setup apply install-git-hooks ran. Limits: README Option details. |
| `hardcoded_path_check_enabled` | boolean | `true` | Blocks writes containing hardcoded machine-specific paths. On by default. |
| `block_no_verify_enabled` | boolean | `true` | Blocks git hook-bypass attempts: --no-verify, core.hooksPath=, and hook-manager env-var disables for a configurable set (lefthook, husky, pre-commit and simple-git-hooks by default). On by default. |
| `block_no_verify_hook_manager_prefixes` | string | *(none)* | Comma-separated hook-manager env-var name prefixes block-no-verify treats as a bypass when set to 0 or false (e.g. lefthook,husky). Empty, the default, uses the built-in set: lefthook, husky, pre_commit, simple_git_hooks. |
| `block_dangerous_git_enabled` | boolean | `true` | Blocks irreversible git operations: push --force, reset --hard, clean -f, worktree-wide checkout or restore discards, an unsafe push --force-with-lease, and a clone or fetch from a local shallow or partial clone. On by default; the README's Option details define the unsafe lease. |
| `block_dangerous_git_allow` | string | *(none)* | Comma-separated forms block-dangerous-git permits: push-force, push-lease-unsafe, push-delete, reset-hard, clean-force, checkout-dot, restore-dot, checkout-force, local-partial-source, plus the PowerShell ps-unparsable-* sink tokens the README's Option details list. Empty, the default, blocks all. |
| `block_dangerous_git_unpinned_lease` | string | `"allow"` | allow or block. allow, the default, lets block-dangerous-git pass a lease with no full commit id: --force-with-lease plus --force-if-includes, or an empty expect. block allows only `--force-with-lease=<ref>:<full-sha>`. Any other value acts as allow. Team-file layer: README Option details. |
| `block_credential_read_enabled` | boolean | `false` | Blocks a command whose output is a credential: git credential fill, gh auth token, a token-shaped variable echoed, and an interpreter (python -c, node -e) reading .env, .netrc, ~/.ssh/id_* or ~/.aws/credentials. cat is left to Read() deny rules. Off by default: precision below the bar. |
| `block_credential_read_allow` | string | *(none)* | Comma-separated families block-credential-read permits: credential-fill, gh-auth-token, env-echo, credential-file-read. Empty, the default, blocks all. |
| `block_cross_domain_enabled` | boolean | `true` | Denies a Bash or PowerShell global git identity write (git config --global user.email and kin, a ~/.gitconfig write). In an identity domain (identity-domains.json) also denies naming another domain's path, using its marker, or gh/az without the domain's config dir. On by default. |
| `merge_guard_enabled` | boolean | `true` | Blocks a PR merge, auto-merge or merge-queue request while the PR has a hold label, an unresolved review thread, a changes-requested review, a failed check, a pending check (immediate merge only) or no pr-verify PASS where one is due. Fails open, visibly, on an unreadable PR. On by default. |
| `merge_guard_ignored_checks` | string | `"github-actions:Merge,github-actions:merge"` | Comma-separated `<app slug>:<check name>` entries the merge guard never judges as pending or failing; append `@<owner>/<repo>:<base branch>` to scope an entry to one base. The default ignores the pr-merge lane's Merge/merge jobs. Empty judges every check. Details: README Option details. |
| `block_lane_pr_disable_auto_enabled` | boolean | `true` | Blocks gh pr merge --disable-auto, or the disablePullRequestAutoMerge mutation through gh api graphql, on a pull request the lanes App opened, and says to hold it with the do-not-merge label instead. A target it cannot read is blocked. On by default. |
| `block_lane_pr_disable_auto_app` | string | *(none)* | The GitHub App login (slug, `app/<slug>` or `<slug>[bot]`) whose pull requests block-lane-pr-disable-auto protects. Empty, the default, blocks a disable on any pull request a GitHub App opened, since the guard cannot tell which App is the lanes App; a pull request a person opened passes. |
| `block_fix_request_post_enabled` | boolean | `true` | Blocks an agent from posting the PR-fix lane fix request (a line starting "PR-fix lane: please fix this finding") to GitHub through gh, curl or a GitHub MCP write tool. Only the owner posts it, in the GitHub UI. On by default. |
| `block_github_post_content_enabled` | boolean | `true` | Blocks a Bash or PowerShell gh or curl command whose GitHub post body holds a secret or a hardcoded machine path, using the secret-pattern-detection and hardcoded-path-check patterns; their options also turn off their half here. On by default. |
| `block_body_format_violation_enabled` | boolean | `true` | Blocks gh pr create, gh pr edit with a body, gh issue create, or a GitHub MCP pull request write or issue create whose body breaks the format the target repository declares in docs/conventions/source-control.yaml; a repository that declares none is not judged. On by default. |
| `block_windows_drive_tmp_enabled` | boolean | `true` | Blocks writes to a Windows drive-root temp path (/tmp, C:\tmp, \tmp, /c/tmp) that resolves to `<drive>:\tmp` instead of %TEMP%, in shell commands and Write/Edit file paths alike. On by default. The Git for Windows exception is in the README's Option details. |
| `block_exported_msys_pathconv_enabled` | boolean | `true` | Blocks a leaking MSYS path-conversion suppressor on Windows: an exported MSYS_NO_PATHCONV or MSYS2_ARG_CONV_EXCL, or one prefixed on a child shell (MSYS_NO_PATHCONV=1 bash -c ...). On by default. What it does not match is in the README's Option details. |
| `block_cd_prefix_enabled` | boolean | `true` | Denies a Bash command that opens with cd `<path>` followed by &&, ; or a newline and then runs git or writes to a relative path, with the reason to use git -C `<abs path>`. cd . and a cd to the current directory pass. Also states this rule to each subagent at its start. On by default. |
| `block_main_checkout_edit_enabled` | boolean | `false` | Denies a Write, Edit or NotebookEdit to a file that is not git-ignored in a repository's main checkout while it is on the remote default branch (origin/HEAD), with the steps to make the edit in a worktree. Linked worktrees, other branches and a detached HEAD pass. Off by default; true turns it on. |
| `block_foreground_wait_enabled` | boolean | `true` | Moves a foreground Bash command that waits with an until loop or a --watch flag to the background (run_in_background). Denies it where that cannot apply, such as an injected skill command, and when it runs gh or monitor-poll.sh. A call with run_in_background set to true passes. On by default. |
| `block_foreground_wait_script_runners` | string | `"npm,pnpm,yarn,bun,npx"` | Comma-separated command words that pass the arguments after -- to the script they run, so block-foreground-wait still finds a --watch there (npm test -- --watch). Any other command stops the scan at --. Empty stops every scan at --. |
| `block_pr_poller_enabled` | boolean | `true` | Denies a Monitor or background Bash loop that sleeps and polls a pull request, a gh event listen on one without the monitor's full event set, gh pr checks --watch, and gh run watch under -i 90, pointing at /source-control:pull-request monitor. monitor-poll.sh passes. On by default. |
| `block_root_delete_target_enabled` | boolean | `true` | Blocks a recursive delete (rm, Remove-Item, rd /s) of a filesystem, home, drive or UNC root, an empty or bare-variable operand, a protected tree (.git, repo or worktree root, ~/.claude, other sessions' scratchpads), or a path outside the repo, temp, the scratchpad and allowed roots. On by default. |
| `block_root_delete_target_allowed_roots` | string | *(none)* | Comma-separated absolute directories; a recursive delete passes when its real path is strictly under one. An entry like D:/worktrees/.tmp-* allows only direct children whose name extends that prefix. Empty by default; adds to the temp roots and scratchpad. Limits: README Option details. |
| `block_root_delete_target_protected_trees` | string | *(none)* | Comma-separated absolute directories a recursive delete never removes, even under the repo or an allowed root: the directory, anything under it, and a directory holding it are refused. Empty by default; adds to the built-in protected trees. Limits: README Option details. |
| `block_noncanonical_commit_enabled` | boolean | `true` | Blocks git commit -m when the message holds a \$ or a backtick the shell would expand (single-quote it, or pipe it via -F -); a plain message passes, multi-line included. On by default. Exempt: --amend, -C/-c, --fixup/--squash, -F `<path>`, and an in-progress merge or rebase. |
| `block_noncanonical_commit_allow` | string | *(none)* | Comma-separated form tokens block-noncanonical-commit permits. The only token today is message-flag, which permits a -m message the shell would expand. Empty, the default, permits none. |
| `block_convention_gate_enabled` | boolean | `true` | Blocks a commit subject or gh pr create --title off the team-tracked pattern in docs/conventions/source-control.yaml, else docs/conventions/source-control/commit-convention.yml. On by default; with no tracked or personal pattern nothing is enforced. Same exemptions as block-noncanonical-commit. |
| `git_hooks_notice_enabled` | boolean | `true` | At session start, names /guardrails:setup apply install-git-hooks once when this clone lacks a guardrails git-hook entry or holds a drifted one; a declined entry stays quiet. Turning it off also silences the session-start notice that jq is missing. On by default. |
| `workflow_resilience_check_enabled` | boolean | `false` | Advises on Workflow fan-out with no wave cap of its own; never blocks. Off by default: a behavioral-class prose injector, held off by the instruction-economy evidence gate. Set true to turn it on. |
| `flag_commit_pr_skill_bypass_enabled` | boolean | `false` | Advises when a direct gh pr create bypasses the source-control pull-request skill; never blocks. Off by default: a behavioral-class prose injector, held off by the instruction-economy evidence gate. Set true to turn it on. |
| `warn_plugin_cache_walk_enabled` | boolean | `true` | Warns, never blocks, when a Bash or PowerShell grep -r, rg, find or du walks the whole plugin cache (the plugins directory, its cache, or a marketplace or plugin directory in it) instead of one installed version, pointing at Grep or Glob rooted there. On by default. |
| `settings_write_ask_enabled` | boolean | `true` | Runs the PreToolUse hook that denies Write, Edit, and NotebookEdit calls aimed at a Claude Code settings file, so the owner makes the change. On by default. Shell writes and files rendered into place are outside its matcher. |
| `connected_page_guard_enabled` | boolean | `true` | Runs the PreToolUse hook that denies an Artifact publish of an HTML page whose content security policy names a loopback connect-src. On by default. Turn off to allow publishing such a page. |
| `stdin_read_timeout` | number, *min 1* | `2` | Idle bound on reading the hook payload from stdin: how long a silent pipe is tolerated before a blocking guard fails closed. Default 2. Only a JSON payload the pipe closed on mid-document is allowed with a notice; a stalled pipe stays a block. |
| `shfmt_parse_timeout_seconds` | number, *min 1, max 15* | `5` | Seconds the Bash guards wait for shfmt to read one command before they refuse the call. Default 5; left unset on Windows, 15. A value over 15 counts as 15, and a hook row with a shorter timeout of its own lowers it further. |
| `deny_on_crash` | string | *(none)* | Comma-separated guard names (e.g. block-dangerous-git) whose crash denies the tool call instead of allowing it with the guard-did-not-run notice. Empty, the default, lets every crashed guard allow with the notice. An unknown name is reported and ignored. Team-file layer: README Option details. |
| `git_hooks_auto_refresh` | boolean | `false` | Automatically refreshes local git-hook copies at session start when every entry for this plugin is stale and older than the running plugin. Off by default. Rewrites the shared local hooks directory for every worktree of the clone; never overwrites modified or declined entries. |

### How to set these

Set the options above for `guardrails@<marketplace>`, replacing `<marketplace>` with the
marketplace you installed this plugin from:

- **In a session or headless:** [`/plugin` in a session](https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session) or
  [`claude plugin configure`](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure). The configure command is the preferred
  headless route in the [plugin-reconfiguration convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/plugin-reconfiguration/README.md), which records its limits.
- **By hand:** under [`pluginConfigs`](https://code.claude.com/docs/en/settings-reference#pluginconfigs) in your **user** settings.

Do **not** uninstall the plugin to reconfigure it: see [What an uninstall deletes and keeps](https://code.claude.com/docs/en/plugins/cli-reference#what-an-uninstall-deletes-and-keeps).
For a Claude Code release without `plugin configure`, see [Plugin install](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install).

### Upstream documentation

- [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration)
- [Plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
- [Plugin install options](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install)
- [Plugins and skills settings](https://code.claude.com/docs/en/settings-reference#plugins-and-skills)
- [Settings files and who they affect](https://code.claude.com/docs/en/settings#settings-files-and-who-they-affect)
- [Manage installed plugins](https://code.claude.com/docs/en/plugins/install#manage-installed-plugins)

<!-- END GENERATED: plugin options -->

### Owner-run commands

No guard asks for permission: a prompt nobody answers stalls the session, attended or not.
block-dangerous-git and block-root-delete-target block (exit 2), and the reason ends with the
command for the owner to run themselves, with the `!` prefix for a Bash command
(`! git reset --hard`) and in a PowerShell prompt for a PowerShell one. A refusal the guard
cannot place (a parse failure, a budget overrun, an unreadable decoder) ends with its fix
instead. A recursive delete of a filesystem root is blocked with no command handed over. A
command holding a character that can display differently from what runs is not repeated
either; the reason says so instead. That covers control, format, private-use, line and
paragraph separator characters, spaces other than U+0020, and the default-ignorable code
points. The category-based copies (`block-dangerous-git.mjs` and disk-hygiene's Python guard)
also withhold surrogates and unassigned code points. The shell copies match the other
characters as UTF-8 bytes, withhold unassigned code points only in the blocks they list, and
do not withhold surrogates. Which code points count as unassigned follows the Unicode version
of Python's `unicodedata` and of Node's ICU, so the two can differ when those versions differ;
the parity test pins U+0378 as unassigned in both. Lookalike letters and dashes are not
covered. settings-write-ask denies the settings edit and tells the agent to show the owner the
exact change to make.

- **Pointer:** what the `!` prefix runs and that it needs no approval:
  [interactive mode § Shell mode with `!` prefix](https://code.claude.com/docs/en/interactive-mode#shell-mode-with-prefix).

## License

MIT (SPDX-License-Identifier: MIT).
