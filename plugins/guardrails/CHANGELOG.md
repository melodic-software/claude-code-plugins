# Changelog

All notable changes to the `guardrails` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [11.0.0] - 2026-12-30

### Changed

- The git hooks `pre-commit-content` and `pre-push-content` find home folders with one Gitleaks rule, on every text file. A placeholder name such as `alice` or `user` now passes. The finding reads "home folder of one person".
- **Breaking:** before you update, install `gitleaks` where these two hooks are installed. They now stop a commit or push that adds text when it is missing, and name the install page. `setup check` and a notice at session start list it.

### Removed

- The merge guard no longer ignores a pr-verify FAIL that was judged on a draft. Drafts start no checks any more, so no such FAIL arises, and every FAIL at the head now counts.

### Fixed

- With the rule `ps-unparsable-dynamic-invocation` allowed, the guard read `Invoke-Expression; git reset --hard` without its separator, so it allowed the git command that follows. It now checks that command, as it already did after `iex`.

## [10.6.3] - 2026-12-29

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `README.md`, `skills/setup/SKILL.md`.

## [10.6.2] - 2026-12-28

### Fixed

- Read `gh` short flags the way `gh` does, so `gh pr review 1 -cF-`,
  `gh pr create -dF body.md`, `-F=body.md` and `-b"text"` are scanned like
  `-c -F -`, `-d -F body.md`, `-F body.md` and `-b "text"`. The GitHub post
  guards skipped some of those bodies before.
- Stop reading a flag's value, or a word after `--`, as another flag. A title
  such as `-Freport.md` no longer counts as a body file, and `-R other/repo`
  inside a body no longer turns off the body format check. A label such as
  `-Release` no longer hides a private `-R` target from the blocked-term check.
- Decide whether `gh` reads a body from standard input the way `gh` does:
  `-t=` takes no further word, `key=@-` counts only for `gh api` fields, and
  words after `--` are text for every `gh` command. The value of a flag such as
  `--subject`, `--search` or `-l` is text too, so `gh pr list -l -F-` and
  `gh pr list -dl -F-` no longer count as a read from standard input.

## [10.6.1] - 2026-12-28

### Security

- Scan heredocs for machine-specific paths when unquoted `gh` arguments can
  expand to local files or shell functions can redirect Python errors into a
  GitHub post. (#24251)

## [10.6.0] - 2026-12-27

### Added

- Inherit organization `pr_body_required_sections` and body format defaults from `docs/conventions/source-control.org.yaml` in `standards_repository` when local `source-control.yaml` omits a key.

## [10.5.5] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/gh.sh`, `lib/git-hooks/standards-check-lib.sh`, `lib/hook-stdin.sh`, `lib/resolve-convention-home.sh`.

## [10.5.4] - 2026-12-27

### Fixed

- Preserve zsh parse mode (`HOOK_BPS_ZSH_FOR`) across `qt::read` heredoc stripping in `block-root-delete-target.sh` and `run_guards::show_command` so valid zsh commands following non-shell quoted heredocs are parsed as zsh instead of refused as bash-only. (#24239)
- Avoid false-positive `merge-guard` backtick refusals when a single-quoted backtick precedes a clean heredoc containing no backticks. (#24239)
- Scope Python stderr-redirection checks in `github-post-paths.jq` per Python heredoc statement and exclude provably disjoint top-level `cat >/>> <unreferenced-file> <<'EOF'` heredocs (with fail-closed glob checks on `gh` file options) from hardcoded-path scanning while keeping secret scanning unchanged. (#24239)
- Unwrap plain `timeout <duration>` prefixes before quiet read-only commands in `block-no-verify-scope.sh` so `timeout 50 grep ... ~/.gitconfig | head` does not falsely taint a separate interpreter statement. (#24239)
- Align `block-pr-poller` and `block-foreground-wait` descriptions in `hooks.json`, `plugin.json`, and `README.md` with their current rules. (#24239)

## [10.5.3] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `hooks/block-dangerous-git-node.test.sh`.

## [10.5.2] - 2026-12-26

### Changed

- Update `block-foreground-wait` documentation to reflect that from Claude Code v2.1.349 long foreground `sleep` commands run and move to the background at their timeout or on a message instead of being blocked natively.

## [10.5.1] - 2026-12-26

### Changed

- Allow both remote branch deletion spellings (`git push origin :branch` and `git push --delete`/`-d`) while continuing to refuse force pushes and `--prune`.

### Fixed

- Block additional git hook bypass forms (`rm`/`rmdir`/`unlink`/`mv` of active hooks, carried `export LEFTHOOK=0`/`SKIP=...` on commit/push, and unambiguous `--no-verify` abbreviations) while keeping `.sample` hook cleanup allowed.
- Unwrap launchers and child shells in `merge-guard.sh` so lifting hold labels behind `timeout`, `env`, `sudo`, or `bash -c` is refused.
- Consolidate guardrails tool-and-form telemetry emission through `guard::emit_form_tel`.
- Remove dead ShellCheck suppressions in `block-root-delete-target-temp.test.sh`.

## [10.5.0] - 2026-12-26

### Changed

- Resolve `source-control.yaml` and `work-items.yaml` from `config/` first with `docs/conventions/` fallback in guardrails hooks (`merge-guard`, `block-body-format-violation`, `block-convention-violation`).

- The README names Claude OAuth tokens among the secrets that the `secret-pattern-detection` hook blocks.

- `block-root-delete-target` refuses `git worktree remove --force` of a locked worktree, and of one with a detached commit that no branch or remote has, also under a temp root. (#23897)

### Fixed

- `block-pr-poller` no longer refuses a loop that sleeps and reads a pull request, or a `gh event listen` with a shorter event list, and no longer rewrites that list. One rule is left, on how often a watch reads GitHub: `gh run watch` needs `-i 20` or more (90 before), and `gh pr checks --watch` is refused only when it names an interval below 10 seconds or one that cannot be read.
- `block-foreground-wait` moves a foreground wait that runs `gh` to the background, as it does for other waits, instead of refusing it.

- `block-github-post-content` no longer takes a file name in a Python script for posted text when the script only uses it in direct file-I/O calls (`open(p).read()`, `Path(p).read_text()`, `json.load(open(p))`); bound handles such as `with open(...) as f:` and `f = open(...)` stay refused. (#23889)
- `block-github-post-content` ignores a file that `cat` only shows on the terminal or sends to `/dev/null`. (#23889)
- `block-github-post-content` and `block-fix-request-post` check release notes and titles, the comment of a closed or reopened pull request or issue, and `gh pr new` and `gh issue new`. (#24077)

- PowerShell commands whose git words are all read-only pass beside script blocks, method calls,
  `$( )` in a string and `pwsh -File`. `git grep` counts as read-only, except when it opens a pager.
  ([#23891](https://github.com/melodic-software/claude-code-plugins/issues/23891))
- A recursive PowerShell delete of a variable is judged by the paths behind it when the command sets
  the variable once, or `foreach` takes it from a literal list.
  ([#23890](https://github.com/melodic-software/claude-code-plugins/issues/23890))

- `block-root-delete-target` refuses a recursive delete that goes through a symlink the same command creates with `ln -s`, such as `ln -s ~ /tmp/x; rm -rf /tmp/x/`, when the path behind the link would be refused. Removing the link itself stays allowed.
- `block-root-delete-target` judges a quoted path that climbs out of a `mktemp` folder, such as `"$D/../repo"`, by the `TMPDIR` that the command sets.
- `block-root-delete-target` allows a delete with a trailing slash below a `mktemp` folder, such as `D=$(mktemp -d); rm -rf "$D/out/"`, as it does without the slash.

- Deferred loading `hardcoded-path-patterns.sh` in `block-github-post-content.sh` until the path check runs after secret scanning, so a missing or empty path-pattern library cannot bypass secret, triage, or blocked-term checks while still reporting `rc=70` for clean posts.

- `block-root-delete-target` allows a delete of unchanged or ignored paths in another worktree of the repository, and in a repository below a folder that `permissions.additionalDirectories` names in the user's settings, beside other commands.
- `block-root-delete-target` allows a delete strictly below the user's cache folders and `/dev/shm`.
- `block-root-delete-target` judges `find … -name <name>` with a delete by what the name can select, not by the start folder.

- `block-no-verify` no longer refuses an archive or a copy into a scratch folder that a variable names. It follows the variable through loops, functions, `cd` and `mktemp`, and judges every path it can hold.
- `block-no-verify` now refuses a write into the git directory through a variable, such as `d=.git/hooks; cp x $d/pre-commit`.
- `block-no-verify` treats `$$`, `$PPID` and `$RANDOM` in a folder name as unknown, and refuses the write when an existing folder or link that the name could match leads into a git directory.
- `block-no-verify` judges every spelling of the extract folder: `tar -C.git`, `tar --dir .git`, `tar xfC a.tar .git`, `bsdtar --cd .git` and `unzip -d.git`, and `rsync --backup-dir DIR` with a space.
- `block-no-verify` reads a leading `~` before a variable as the home folder, and sees a link to `.git` that the command makes outside a `bash -c` script.
- Its refusal no longer calls a folder a git hooks directory when it only cannot tell.
- `block-root-delete-target` reads `$UID` as the real user number, a `HOME` that the command sets, and `$$` inside a path.

- `block-dangerous-git` lets `git reset --hard`, `git checkout .`, `git restore .`, `git clean -f` and forced switches run when they lose nothing: it works out the folder the command runs in and asks git there. It still refuses when git holds no copy of a change, and now names the files. A question that git does not answer in time counts as a loss ([#24069](https://github.com/melodic-software/claude-code-plugins/issues/24069), [#23893](https://github.com/melodic-software/claude-code-plugins/issues/23893)).
- A repository under any temporary folder, `/var/tmp` included, may be reset and cleaned from a longer command, such as `cd /var/tmp/x && git checkout -q -- .`.
- `git reset --soft` passes for every target. `reset-soft-remote` stays an accepted, now unused, word in `block_dangerous_git_allow` ([#24039](https://github.com/melodic-software/claude-code-plugins/issues/24039)).
- `--pathspec-from-file` passes when the file lists plain paths, or when the same command filtered the list out of `git diff --name-only` or `git ls-files` ([#24038](https://github.com/melodic-software/claude-code-plugins/issues/24038)).
- `--force-with-lease=<ref>:<expect>` accepts a variable that is set once to a full commit id, a short id that names one commit, and `git rev-parse` of a commit that the local branch already contains ([#24035](https://github.com/melodic-software/claude-code-plugins/issues/24035)).

- Read the body of a quoted heredoc as shell text only when a shell or an unknown reader gets it. Text that `cat` or `tee` writes to a plain file no longer counts toward the length limit or the substitution limit, and a backtick in it no longer refuses the command (#23884, #23872, #24040).
- Read a Python or Node program from a heredoc as a program, up to 65,536 characters, without treating its backticks as shell commands (#23910, #23911).
- Resolve a delete target in such a program through names that are set once, joined paths and new temp folders, and stop judging calls that remove a single file (#23883).
- Refuse a literal root, home or system delete in a script that the same command writes and runs, and in a startup file, a git hook or a task file.

- `block-dangerous-git` now refuses a guarded git command behind more launchers (`stdbuf`, `setsid`, `flock`, `xargs` and others), in a `bash -c` that a launcher runs, and in the text of `eval`, `trap`, a here-doc or here-string fed to a shell, or a shell alias the same command defines and uses. `bash -euo pipefail -c '…'` is read too. The other git guards step over the same launchers in front of `git`. (#24072)

- `block-root-delete-target` allows `git -C <repository> worktree remove --force <worktree>` for a linked worktree under a temp root, also when the command sets the repository or the worktree in a variable. (#23897)

- Commands in zsh syntax are judged by the words zsh makes of them, not refused for their form. Split variables (`${=x}`), parameter flags, glob qualifiers and groups, `print`, here-documents beside zsh words, and decimal arithmetic no longer stop a command ([#23871](https://github.com/melodic-software/claude-code-plugins/issues/23871), [#23875](https://github.com/melodic-software/claude-code-plugins/issues/23875)).
- Every guard now sees the words of a split variable, an array, `$@`, a function's arguments, a loop item and the text of `eval` (standalone text without carrying outer variable bindings into single-quoted `eval`), `trap` or an alias, in bash and in zsh. `x='push --force'; git $x` is refused in bash, and `git ${=x}` in zsh.
- `xargs git push --force`, `noglob git …`, `repeat 3 git …` and `=git …` are judged as the git command they run.
- `$t --config …` is no longer read as git when the command sets `t` to another program ([#24037](https://github.com/melodic-software/claude-code-plugins/issues/24037)).

## [10.4.1] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/references/plugin-reconfiguration.md`, `lib/resolve-convention-home.sh`.

## [10.4.0] - 2026-12-25

### Added

- The secret scan finds Anthropic OAuth tokens.

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The git-hook check library, the content scans, the commit message check and the convention pattern resolver are exact copies of the standards files. `check-lib.sh` only adds `SKIP_PLUGIN_GIT_HOOKS`. An installed hook copy reports `stale` until it is refreshed.
- `pre-push-content` no longer reads `checks.guardrails.pre-push-content.declined` or `checks.git-hooks.declined` itself, so a repository or lefthook copy always scans. The machine-wide dispatcher still reads both keys.
- A push to a remote without a known default branch is scanned instead of being skipped with a notice. Commits that `origin`, or another remote with a known default branch, already holds are not scanned again.
- `STANDARDS_DIR` stands for `melodic-software/standards` only. A lefthook checkout is read only when its `origin` is the repository that `standards_repository` names, and a checkout without the convention file is reported.
- `automation.json` is the first source of the commit subject and pull request title patterns.
- The convention guard resolves only the pattern that a command needs, so a commit without a cached pattern still costs seven processes.
- The convention guard reads its cached pattern again when `automation.json` or the origin of a lefthook checkout changes.
- The commit message check says how to set a pattern for one repository when the refused pattern comes from the standards repository, and that loosening a pattern is not a fix.

- The guardrails rows in `/config` have shorter titles, and related rows stand together: Git, pull requests, deletes, secrets, commands, Windows, setup. Keys, types, defaults and stored values do not change (#23779).

- The jq programs of `block-cross-domain.sh` and `identity-domains.sh` are in their own files. When one cannot be read, the guard's notice and the setup script name the file and say to reinstall the plugin, and the guard's telemetry records `program-unreadable`.

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The `pre-push-content` git hook asks the push destination with `git ls-remote` which commits it holds when no remote fetches from the URL being pushed to. A push of a long history prints the number of commits and the expected time.
- The scan programs of `pre-commit-content` and `pre-push-content` are files beside the hooks. An installed hook copy reports `stale` until it is refreshed, and a hook that lacks one of them blocks and names the fix.
- The commit convention file of a named standards repository is read only when git tracks it there.

- `block-semicolon-chain` is off by default. In a replay of recorded commands it refused more ordinary work than any other guard. Set `block_semicolon_chain_enabled` to `true` to keep it.

- Read repository configuration from `config/` ahead of `docs/conventions/` so repositories moving settings out of `docs/conventions/` keep the same team and personal-override behavior (`control-hub#104`).

- The shared hook files are copied from the current standards commit. They only restructure the code, so behavior stays the same.

- The program that lists the parts of a Bash command for the hooks is now a file of its own, `hook-bash-parse.jq`, beside `hook-bash-parse.sh`. The hooks read commands as before, and block when that file is missing.

- The `block-remote-exec` and `block-semicolon-chain` guards share one command reader and check long commands faster.

- The recursive-delete guard reads long PowerShell commands in less time, with the largest gain on long runs of plain characters, and the check for shallow or partial local clones starts fewer git processes. What the guards allow and refuse does not change.

- Use the shared bounded stdin reader (`lib/hook-stdin-bounded.mjs`) with explicit timeout kind, timeout length, and byte cap (`#23079`).

- The `block-remote-exec` and `block-semicolon-chain` guards now share one copy of the code that unwraps launchers, finds a nested shell command and reads quotes, comments and heredocs.

### Removed

- `lib/powershell/ps-command.sh`: `ps::write_bypass` and the helpers only it used. No hook called them.

### Fixed

- `block-exported-msys-pathconv` and `block-windows-drive-tmp` judge a `*` or `?` in a command as written. Names of files in the current folder no longer change the verdict.

- `block-semicolon-chain` allows `;` before a commit, push or pull request command when every earlier command is harmless, such as `echo start; git push` or `git status; git commit -m x`. A failing build, test or `cd` anywhere before the `;` is still refused, and PowerShell keeps its rule.

- A command over 16,384 characters is still refused, and every guard that refuses it for its length now gives the same reason: use the Write tool for file content, or split the command. `block-windows-drive-tmp` and `block-exported-msys-pathconv` named an unrelated reason before, and `block-root-delete-target` advised running a script that the guards do not read (#23778).

- `block-no-verify` no longer refuses an archive or copy into a folder held in a variable when the same command sets that variable once, to a literal path or `$(mktemp -d)`, and the path is not a symlink or in a git directory. A refusal names the folder the command writes to.
- `block-no-verify` no longer refuses interpreter code because an unrelated read-only command on the same line names a git hooks path. It now refuses a program that joins `.git` and `hooks` from separate strings.

- `block-no-verify` again refuses an interpreter in a command that names a git hooks path when the command also names a standard stream device such as `/dev/stdout`, because the printed text can run there.

- `block-no-verify` excuses a read-only command that names a git hooks path, next to an interpreter, only when the command cannot print its own words. `echo`, `printf`, `jq`, `date`, here-strings and custom output formats no longer count, because the interpreter could run the printed text.

- `block-root-delete-target` no longer refuses an allowed delete now and then on a busy machine. Bash can lose the exit status of a helper process and report 255, which the guard read as a failed git or path query. It now asks such a query once more.

- `block-root-delete-target` no longer refuses a quoted Python or Node heredoc because of a backtick span that Bash cannot run, such as `rm (x)`, when the program has no way to start a shell or evaluate code.
- `block-root-delete-target` allows a delete strictly inside another worktree of the session's repository when the worktree is not locked and the path holds no modified and no untracked file. The refusal of a forced `git worktree remove` names the form without `--force`.

- `block-no-verify` excuses a read-only command next to an interpreter only when every long option of `ls`, `du`, `grep`, `rg`, `diff` or `git` is on a list of options that print no text of their own. Options such as `diff --ifdef=TEXT` and shortened ones such as a cut-off `--format=TEXT` no longer pass.

- `block-root-delete-target` starts no filter program from the git configuration when it checks a folder in another worktree. A folder that holds a submodule, and a worktree that another user owns, stay refused.

- The guards judge a Bash tool command that is valid zsh but not bash, such as `for d in *(/)` or `echo ${(f)x}`, when they know every part of it. Such a command was always refused as unparsable. Other zsh syntax is still refused, and the message names the part.

- `block-root-delete-target` also turns off a git filter that an inherited `GIT_CONFIG` or a name that is not valid UTF-8 hid from its check of another worktree.

- `block-root-delete-target` allows the delete of a `mktemp -d` folder when the same command also holds a quoted heredoc for a program that is not a shell, or changes folder with `cd` and gives `mktemp` no template. When a failed `cd` can skip the `mktemp`, the delete must be in the same `&&` chain.
- `block-root-delete-target` allows a wildcard with a fixed start directly under a temp root, such as `/tmp/probe-*`, and judges each entry it matches. A refusal of a wildcard names the wildcard, not its folder.
- A refusal that hands the command to the owner now says that a fix it names is allowed.

- Git hook setup recognizes an unedited hook copy as stale, not as locally modified, when an entry with more than eight support files gains files that are already installed. The upgrade then goes on without `--force`.

- A content scan that cannot read `contentScanExempt` from `automation.json` says why, with the fix, instead of exempting nothing without a word.

- `block-pr-poller` no longer ends with an internal error on a `for` loop over a fixed list, such as `for i in 1 2 3; do …; done; gh pr checks 1`. The error let the call through unchecked, also when a polling loop followed.

- The command that `merge-guard` asks for now lifts a `needs-human` hold. It accepts a failed `PR Check Contract`, which that label itself causes, and a failed review verdict that waits for the owner. The other hold labels keep the stricter check.

- A pause after a GitHub rate limit now counts the `Retry-After` seconds from the answer instead of from the start of the call, so a slow call no longer ends the pause early.

- A command that sets a variable itself and then uses it is read in run order, so a delete of a folder the same command made is judged by its real path instead of being refused as unknown. Subshells, `if`, loops, functions and here-documents no longer end the reading. (#23894)

- `merge-guard` reads a repository, number, subcommand or REST path from a variable that the same command sets once, at its top level and before the merge, to a literal. (#23886)
- `merge-guard` checks every merge of a command, up to eight, instead of refusing a command that holds two. (#23886)
- `merge-guard` sees `--admin` in a variable that follows the pull request number. (#23886)
- `merge-guard` tells an agent to ask the owner when it refuses to lift `do-not-merge`, and no longer prints a command that cannot succeed. (#23886)
- `merge-guard` allows adding a hold label through REST when the path holds a variable. (#24036)
- `block-noncanonical-commit` allows a `git commit -m` message whose variables the same command sets to literals. (#23888)

- When a helper file of the commit convention resolver or of the `automation.json` reader is missing or empty, the message names the file, its folder and a repair that also fits an installed plugin. Before, the resolver read a settings file through an empty helper as if it set nothing.
- The notice that the convention check did not run shows up to 1000 characters of the reason and says when it is cut. Before, it stopped at 300 characters, before the end of the fix.

- The git hooks judge the changed lines of a file whose git attributes name a `textconv` diff driver by their real line numbers. Before, a finding on such a line could pass unseen.
- The check library keeps its two awk programs in `changed-ranges.awk` and `nul-blob-paths.awk` beside it, and a hook with a missing or empty part stops, names the folder and states a repair that also fits an installed plugin. An installed hook copy reports `stale` until it is refreshed.

## [10.3.0] - 2026-12-24

### Added

- Add `subagent_start_enabled` option (default `true`) to toggle `SubagentStart` shell context injection.
- Block `git reset --soft <remote-ref>` (such as `origin/main`, `refs/remotes/*`, `@{u}`) in `block-dangerous-git`, allow-listable via `reset-soft-remote`.

### Changed

- Convert `Write|Edit|NotebookEdit` PreToolUse hook row to `shell: bash` and fold `settings-write-ask` into `run-guards.sh` (`settings-write-ask.sh`), eliminating two Node.js starts and per-edit `/tmp` verdict directory creation.
- Gate local `SessionStart` (`cloud-shfmt.sh`) on `CLAUDE_CODE_REMOTE=true` before spawning extra processes.
- Skip disabled guards and non-Windows guards in `run-guards.sh` before reading stdin or loading helper libraries, and guard repeated helper `source` lines with `_RG_PRELOADED` / `_GUARDRAILS_ABORT_BOUNDARY_LOADED` (eliminating ~120 redundant `openat()` calls per Bash invocation).
- Fix `block-lefthook-content-skip.sh` to check primed `.tool_name` and `.tool_input.file_path` before requesting `.tool_input.old_string`, eliminating 100% cache misses on non-lefthook edits.
- Route >4 KB or >32-escape payloads in `hook::_fast_fields` (`lib/hook-json.sh`) directly to `jq`, eliminating O(N²) pure-bash unescaping on large writes.
- Extend `block-pr-poller.sh` to block foreground `Bash` sleep-polling loops (`while`/`until`/`for`) in addition to background `Bash` and `Monitor`.
- Exempt `block_github_post_content_blocked_terms` per segment when posting to a target repository matching a configured blocked term (via explicit `-R`/`--repo`/API/URL target or local `origin` remote), while still enforcing secrets, hardcoded paths, and triage-heading checks.

- Reading the program name from a command that starts with a very long word takes time in proportion to its length. The convention pattern resolver shares one lookup and one error exit, with the same results and messages.

- `block-no-verify` says a command holds a content scan's job name, tag or whole-hook skip beside `LEFTHOOK_EXCLUDE` or `lefthook-local`, instead of saying it writes a skip, also when it only mentions a scan.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- The shared git-hook library offers the missing-tool message as its own function, so a hook that
  already knows a tool is missing can print it. The message and the exit status are unchanged.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

- `block-dangerous-git` honors a fractional `stdin_read_timeout`, the refusal of an alias chain that is too deep names the depth limit it hit, and the hook description says a settings-file edit is denied. The guards share more of their code.

- The awk program that `reference-verify.sh` carried inside quotes now ships as `reference-verify-report.awk` beside it; the push fails when that program cannot run.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- `block-no-verify` and `block-lefthook-content-skip` also block a skip of the shared groups that hold a content scan (`standards-lint`, `standards-pipeline`, tag `lint`) and of the shared workflow security scan (`standards-zizmor`, tags `actions` and `zizmor`). A skip of one other job in such a group, such as `standards-lint-js`, stays allowed.

- The missing-Node message says which checks still run and which calls are denied.

## [10.2.2] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [10.2.1] - 2026-12-23

### Fixed

- `block-no-verify` and `block-lefthook-content-skip` also block a skip of the shared pre-push identity check (`standards-pre-push-identity`, tag `commit-identity`).

## [10.2.0] - 2026-12-23

### Added

- **`block-semicolon-chain` blocks unconditional `;` chaining before `git commit`, `git push`, and mutating `gh pr` subcommands.** Directs callers to use `&&` so failed builds, linters, tests, or amends do not commit or push anyway (including through setup/producer stages like `git add &&` or `echo |`, and inside `"$(...)"` and backticks), while allowing semicolons inside quotes, heredocs, comments, loop/conditional delimiters, `awk`/`sed`/`jq` scripts, read-only `gh pr` subcommands, and pure PowerShell literal/variable assignments. On/off setting: `block_semicolon_chain_enabled`.
- **`block-remote-exec` blocks remote execution (opt-in).** Refuses `npx` package runs without `--no-install` or `--no` (except `--version`/`--help` or packages named in `block_remote_exec_allow`) and `curl` or `wget` piped directly into a stdin-reading shell (`sh`, `bash`, `zsh`, `dash`, `ksh`, `mksh`, `pwsh`, or `powershell`). Off by default (`block_remote_exec_enabled`) to avoid disrupting sibling plugin `npx` workflows until users opt in and configure `block_remote_exec_allow`.
- **`block-credential-read` blocks recursive Windows `reg query ... /s` dumps of broad or auth/token hives.** Adds the `registry-secret-dump` allow-list family while allowing single-value and non-auth queries.
- **`block-github-post-content` blocks internal debug/triage headings and configurable blocked terms in GitHub posts.** Refuses internal triage sections such as `## suspectedBugs` or `### Internal Triage` and word-bounded terms configured via `block_github_post_content_blocked_terms` or `GUARDRAILS_PRIVATE_REPO_NAMES`.

### Changed

- The drive-root /tmp guard on Windows no longer scans a command one character at a time when it has no redirect or no /tmp, and the delete guard checks plain paths faster. What each guard blocks is unchanged.

## [10.1.5] - 2026-12-23

### Changed

- The PowerShell command guards, stale-path-verify, skill-reference-verify and warn-plugin-cache-walk do less repeated scanning. What they block and report is unchanged.

## [10.1.4] - 2026-12-23

### Fixed

- `block-no-verify` and `block-lefthook-content-skip` block a skip of the content scans under their current lefthook job names (`standards-pre-commit-content`, `standards-pre-push-content`, `standards-gitleaks`), not only the older `guardrails-remote-*` names. They also block a scan tag (`content-scan`, `gitleaks`, `guardrails`, `security`) in `LEFTHOOK_EXCLUDE` or in an `exclude_tags` list of a `lefthook-local` file, and a `skip` or `only` on all of `pre-commit` or `pre-push` there. The block message names the jobs, the tags, the fix, and what is not a fix.
- `block-lefthook-content-skip` judges an Edit by the text it leaves in the file. An Edit that removes the last skip of a scan passes, also when `old_string` holds only part of the entry. An Edit that adds one line to an existing `exclude_tags` list, or removes only one of several skips, is blocked.

## [10.1.3] - 2026-12-23

### Changed

- The commit, push and pull request body checks start fewer processes, and the Node dangerous-git check reads long PowerShell comparison lists faster.

## [10.1.2] - 2026-12-23

### Changed

- Bash guards check a command holding a long here-doc much faster; what they block is unchanged.

## [10.1.1] - 2026-12-23

### Changed

- Internal cleanup of the command guards: repeated parsing code now has one copy each, and long heredocs are checked faster. What is blocked or allowed is unchanged.

## [10.1.0] - 2026-12-23

### Added

- The commit-convention guard and the `commit-msg` hook read the convention from the repository that `standards_repository` in `docs/conventions/source-control.yaml` names, when the repository sets no pattern of its own. A repository that names one and enforced nothing before is now checked, pull request titles in the guard included. They read a local checkout: `STANDARDS_DIR`, or the one lefthook keeps in the clone. With no checkout they say so and let the commit through.

### Changed

- The retired-convention check starts far fewer processes while it reads its manifest. Its output is unchanged.
- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.

- Simplify the merge-readiness check the merge guard runs; its verdicts and messages are unchanged.

- Simplified the `identity-domains.sh` setup script. The map it writes is unchanged.

- The README matches the current hook rows, git hooks, default-off guards and telemetry, and repeats less.

## [10.0.1] - 2026-12-23

### Fixed

- `/guardrails:setup check` now says when the `block_fix_request_post_enabled` row was read without `docs/conventions/guardrails.yaml`, whose `fix_request_post: allow` turns that guard off.

## [10.0.0] - 2026-12-23

### Changed

- **Breaking:** `block_cd_prefix_enabled` is now off by default. The guard rejected the form of a command, not its effect. To keep it, set `block_cd_prefix_enabled` to `true` in the plugin options. No other guard changed.

## [9.0.1] - 2026-12-23

### Changed

- Git-hook installer: verify at session start starts fewer git processes in a clone with no leftover hooks. Output, options and installed files are unchanged.

## [9.0.0] - 2026-12-23

### Added

- `/guardrails:setup check` lists every option with its value and where that value came from (`managed`, `user`, `default`, or `not observed`), so a guard you turned off is reported as off.

### Changed

- `/guardrails:setup check` no longer reads every guard script before it probes.

### Removed

- **Breaking:** the `flag-commit-pr-skill-bypass` and `workflow-resilience-check` advisories, with their options `flag_commit_pr_skill_bypass_enabled` and `workflow_resilience_check_enabled` and their telemetry schemas. Both only added fixed advice, both have been off by default since 0.20.0 (#2021), and no evidence for turning either on was recorded. The `Workflow` hook row started a node process on every call to find out it was off. Delete the two keys from your settings; nothing replaces them.

## [8.3.9] - 2026-12-23

### Changed

- The header of the shared `gh-reads.sh` describes the cool-down file format itself, so a copy that updates separately keeps it readable. Behavior is unchanged.

## [8.3.8] - 2026-12-21

### Changed

- `guardrails`: compare `CLOUD_SHFMT_PIN` against installed `shfmt --version` in `cloud-shfmt.test.sh` after retiring the local `setup-pinned-shfmt` action in favor of `ci-workflows`.

## [8.3.7] - 2026-12-21

### Changed

- Optimize `rdt_scan_substitutions` in `block-root-delete-target-bash-subst.sh` with bounded-chunk fast-skip across all four quoting states, eliminating timeout flakes without O(N²) slicing on dense metacharacters.
- Build the JSON payload once per `expect_both` call in `guardrails-test-helpers.sh`.

## [8.3.6] - 2026-12-21

### Fixed

- Eliminate quadratic UTF-8 character slicing in `block-root-delete-target`'s `rdt_scan_substitutions` by returning early when a command has no `$(`, backtick, or `<<` and skipping runs of ordinary characters inside the scanner loop.

## [8.3.5] - 2026-12-21

### Changed

- Replace unredirected `gh run watch` recommendations in `block-pr-poller.sh` with `monitor-poll.sh --until-settled --no-events` for pull requests and `gh run watch <run-id> --compact --exit-status -i 90 >/dev/null` followed by `gh run view` for single non-PR runs.

## [8.3.4] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [8.3.3] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [8.3.2] - 2026-12-21

### Changed

- Shared `merge-readiness.sh` synced where this plugin carries it: derive `MG_VERIFY_APPROVAL_LIFT_DEFAULT` (and `babysit_merge_policy_types.HOLD_SWITCHES` in `source-control`) from `docs/conventions/pr-pipeline/pr-pipeline.schema.json` via `scripts/sync-hold-floor.py` with unchanged defaults (#22650).

## [8.3.1] - 2026-12-21

### Changed

- Synced shared helpers (`exec-bash.mjs`, `install.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [8.3.0] - 2026-12-20

### Added

- Added machine-wide `scope=machine` git-hook installer with opt-in repo-hook chaining and uninstall restore, named `SKIP_PLUGIN_GIT_HOOKS` bypass with stderr skip report (honoring `unskippable: true`), and opt-in `git_hooks_auto_refresh` session-start stale refresh.
- Marked `pre-commit-content` and `pre-push-content` as `unskippable: true` and extended `block-no-verify.sh` to block POSIX and PowerShell commands setting or exporting `SKIP_PLUGIN_GIT_HOOKS`.

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

- `block-pr-poller`: note in `PRP_EVENTS_HINT` that an event older than the listener can arrive first and provide a concrete `gh event listen` wait command that skips events whose `time` is before the listener started.

## [8.2.0] - 2026-12-20

### Added

- The `block-lefthook-content-skip` guard (Write and Edit) and `block-no-verify` (Bash and PowerShell) now refuse a `lefthook-local` override that names `guardrails-remote-pre-commit-content` or `guardrails-remote-pre-push-content`, the secret and machine-path scans. `block-no-verify` also refuses a `LEFTHOOK_EXCLUDE` that names one of those scans, or one whose value comes from an expansion it cannot read. Normal `lefthook` runs, other `lefthook-local` edits and other `LEFTHOOK_EXCLUDE` values still pass. Both share `block_no_verify_enabled`.

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- `subagent-shell-context`: extended the `SubagentStart` guidance line with literal non-expanded git paths, sequential discard/overwrite ordering (never in the same parallel batch as a prerequisite), and `run_in_background`/Monitor instead of foreground `until` loops, and decoupled those non-`cd` clauses from `block_cd_prefix_enabled` so they still reach subagents when the `cd`-prefix guard is off (#20539).

- Document the keep-and-re-rationalize scope for `block-root-delete-target` alongside Claude Code's native `rm` checks: hard deny across every permission mode, outside-allowed-roots targets, protected trees, non-`rm` deleters, and older CLIs.

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Sync shared `lib/check-retirements.sh` with machine-scope allowlist, containment checks, and explicit `--apply` support; no change to this plugin's retirement records.

- Split shared git-hook installer into SRP modules (`common.mjs`, `manifest.mjs`, `retirement.mjs`) with no behavior change.

- Extract `detection.mjs`, `dispatcher.mjs`, and `remote.mjs` from the shared git-hook installer with no behavior change.

### Fixed

- `merge-guard`: accept `CI Status` (in addition to `ci-status`) in the hold-lift checks guard filter so lifting `do-not-merge`, `needs-human`, or `needs-session` passes when `CI Status` is the only failing check (#22465).

- `block-dangerous-git`: cover remaining local shallow/partial-clone source shapes across both Bash and Node guards: unambiguous abbreviated transfer options (`--dep 1`, `--al`, `--mu`, `-m`, `--str`, etc.), `remotes.<group>` remote groups on `git fetch`, `fetch.all=true`, percent-encoded `file://` (and `file://localhost/`) URLs, relative remote URLs resolved against the worktree top level when invoked from a subdirectory, and a 32-remote probe cap on multi-remote fetches (#22566).

## [8.1.1] - 2026-12-19

### Fixed

- block-dangerous-git (shell and Node) now refuses a `git clone`, `git fetch` or `git pull` whose source is a local repository that is shallow or a partial clone, and tells the agent to clone or fetch from the forge URL instead. A clone or fetch served from such a repository nests on-demand fetches that can run for hours: one ran over 5 hours and starved the host on 2026-12-18 ([#22555](https://github.com/melodic-software/claude-code-plugins/issues/22555)). The source is a path or `file://` URL; for `fetch` and `pull` it is the named remote's URL, the default remote's when none is named, or every remote under `--all`. A full local repository and any forge URL (`https://`, `ssh://`, `host:path`) still pass, and the new `local-partial-source` token in `block_dangerous_git_allow` lifts the refusal.

## [8.1.0] - 2026-12-19

### Added

- Unify `GH_PR_EVENT_TYPES` SSOT (adding `com.github.pull_request.comment.created.v1`) and guard `gh stack merge`, `gh pr-artifact`, `gh issue artifact`, and `gh discussion`.

### Changed

- Shared `merge-readiness.sh` synced where this plugin carries it; no other change to this plugin.

- Run guardrails `PreToolUse` `Bash|PowerShell`, `PreSkillShellCommand` `Bash|PowerShell`, and `PreToolUse` `Bash|Monitor` rows directly under `"shell": "bash"` without a per-call `node` launcher, sourcing `run-guards.sh --closed` with a pure-bash plain-word parse fast path on `Bash|PowerShell` and front-checking `until`/`--watch`/`/dev/null` with shell builtins on `Bash|Monitor` (#21217).

- Accelerate `pre-commit-content` and `pre-push-content` secret and machine-specific path checks through `gitleaks` (`plugins/guardrails/git-hooks/gitleaks-scan.sh` and `gitleaks-content.toml`), dropping both hooks well under the 3 s hook time budget across all diff sizes on Linux and Windows while keeping existing rule parity, anti-bypass enforcement (ignoring repo `.gitleaksignore` and `gitleaks:allow`, routing custom `diff` / `textconv` drivers to raw-blob scanning), and automatic fallback to the built-in bash/awk scanner whenever `gitleaks` is absent or for `--worktree`, binary, `-diff`, retyped, non-ASCII, and merge-commit scans.

- Test suites resolve the binaries they put in a tool folder past Claude Code's rm stand-in, so they no longer hang when run from an agent shell; adds the shared `real-tool.sh` test helper. No runtime change.

- Reformatted the git hook scripts with `shfmt` as bash, so a commit that stages one of them (such as a merge of `main`) passes the shell formatting hook. Only the layout changes, and hook behavior is unchanged. A new test covers the pre-commit content check on an octopus merge.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- A guardrails guard whose stdin stays open and sends no byte for the whole read timeout now denies the call with "hook stdin timed out before a complete JSON payload arrived", as a stall after part of a payload already did; that includes `merge-guard` on the GitHub MCP merge tools. Before, it was read as an empty payload and the call went through unchecked. `block-foreground-wait` and `block-pr-poller` still skip a call whose stdin stalls. A stdin that closes with no bytes is still skipped ([#22094](https://github.com/melodic-software/claude-code-plugins/issues/22094)).
- `secret-pattern-detection` and `block-github-post-content` now show the "guard did not run" notice, and deny the call if `deny_on_crash` names them, when the secret scan's `grep` received none of the content. Before, that read as "no secret" and the call passed in silence ([#22094](https://github.com/melodic-software/claude-code-plugins/issues/22094)).

- Refuse a Bash command holding a here-doc with no closing delimiter line in both the shell and Node command readers, on every shfmt version: shfmt v3.15.0 parses such a here-doc and reads the following lines as its text while bash runs them.
- block-cross-domain now denies a command the reader cannot parse, like the other guards, instead of treating the no-parse as a guard crash and letting the call through.
- As a result, block-cross-domain now refuses (exit 2, `got no parse`) a PowerShell command that names `gh`, `az`, a root or an identity marker and that bash cannot parse, such as `$env:GH_TOKEN = (gh auth token)`, `$env:GH_TOKEN=(Get-Content tok)` or `$a = @('x'); az account show`, which it used to allow unchecked. A command the guard cannot parse is refused, not allowed unchecked: run it through the Bash tool, or write it so it parses, for example `$t = gh auth token; $env:GH_TOKEN = $t` or `$a = 'x'; az account show`.
- `/guardrails:setup` warns on shfmt v3.15.0 and later through a new optional `shfmt-tested-range` check that names mvdan/sh#1494 and the unclosed here-doc change; the README requirement and the shfmt parse-differences reference say the same.
- Both command readers (shell and Node) also refuse a here-doc whose text starts after the command or process substitution that opens it has closed, a here-doc shfmt reads as empty whose closing line comes later, and a here-doc delimiter with a backslash inside double quotes: bash, zsh and shfmt end those here-docs on different lines.
- Both command readers refuse a here-doc when a word, test or substitution on its operator line runs onto a later line, or when shfmt starts its text anywhere but after the first newline ending that line: a backslash-newline, a quoted newline, or a newline in a `[[ =~ ]]` group or a substitution there let bash run a line shfmt read as here-doc text.
- A here-doc whose operator line opens a command list, such as `cat <<'EOF' | while read -r l; do`, still parses: bash and shfmt both start its text on the next line.
- An arithmetic shift such as `$((1<<2))` before a here-doc no longer makes either command reader refuse the command.
- The Node command reader stops at the first here-doc with no closing line, or the first that shfmt reads as empty but that closes later, so it names the same refusal as the shell reader when a later here-doc would trip another check.

- `run-guards`: removes the merge-readiness background read folder on exit, which a guard abort boundary otherwise left behind.

## [8.0.0] - 2026-12-16

### Changed

- **Breaking: merge-guard refuses every merge while the tracker binding's `merge_hold_labels` is not a list of labels**: a scalar or a mapping, an entry that is blank, null-like (`null`, `Null`, `NULL` or `~`, quoted or not) or has a control character, or a `tracker` or `config` that is no mapping. The refusal names the setting. A `docs/conventions/work-items.yaml` the YAML reader cannot parse refuses every merge too, and the refusal names the line. Both also refuse the pull request that makes the correction, so a person merges that one on GitHub. An absent, null or empty list still adds no label, and number and boolean entries are still read as text.

## [7.2.5] - 2026-12-16

### Fixed

- Block attempts to follow `/dev/null` as a timer in Bash and Monitor. A timed read can leave each follower running after the reader exits.

## [7.2.4] - 2026-12-16

### Fixed

- The secret scan no longer prints "printf: write error: Broken pipe" when its grep exits before reading the whole input, for example on an early match or a crash with SIGPIPE ignored. The broken-pipe line could reach the hook's output as a stray notice.

## [7.2.3] - 2026-12-16

### Fixed

- The merge guard no longer refuses a read-only `gh api graphql` query whose arguments name a label mutation (`removeLabelsFromLabelable`, `deleteLabel`, `updateLabel`, `clearLabelsFromLabelable`), such as an introspection query: a literal document without the `mutation` keyword cannot run one. A document read from a file or stdin, or held in a variable, is still checked as before.

## [7.2.2] - 2026-12-16

### Fixed

- The merge guard keeps only `garage.github.com` and `www.garage.github.com` apart from github.com. A host whose name merely ends that way, such as `mygarage.github.com`, is read as github.com, as `gh` reads it.

## [7.2.1] - 2026-12-16

### Fixed

- The merge guard reads a `*.github.com` host (except `garage.github.com`, which `gh` keeps apart) in a `gh issue edit -R` value as github.com, as `gh` and its merge check do, so removing `needs-human` or `needs-session` from an issue named that way is no longer refused.
- A merge that names github.com is checked on github.com, also where `gh` is signed in only to another host.

## [7.2.0] - 2026-12-16

### Added

- The merge guard blocks a `gh pr merge --admin` (or `--admin=<value>` other than a literal false) into a base branch that uses a merge queue, and says to arm auto-merge instead. Where only the REST rules read answers, which sees a ruleset's queue but not one branch protection requires, a base with no ruleset queue runs the `--admin` merge with a notice.
- The merge guard blocks removing a hold label (`do-not-merge`, `needs-human`, `needs-session` and the other labels in `merge-hold-labels.json`) on its own. A `do-not-merge`, `needs-human` or `needs-session` lift runs only as one command that first passes its checks guard (`gh pr checks <N> ... | grep -qx true && gh pr edit <N> ... --remove-label <label>`), or, for `do-not-merge`, a merged-state check of the pull request the hold waited on. Any other hold, a label delete or rename (through `gh label`, a REST `PATCH`, `POST` or `DELETE` of `labels/<label>`, or a GraphQL `deleteLabel` or `updateLabel`), and a GraphQL, `curl` or PowerShell removal of a pull request's hold are blocked. Each number or github.com `issues/<N>` URL a `gh issue edit` names is read, in the repository and on the host its `-R` or the URL names as `gh` reads them (`OWNER/REPO`, `HOST/OWNER/REPO`, a URL or a `git@<host>:` address, joined to `-R` or not), to tell an issue from a pull request; a `pull/<N>` URL or any other URL is blocked, and so is a `-R` value an expansion builds or `gh` would not read. Such a removal with no named repository is blocked in a command that also changes directory or names `GH_REPO` or `GH_HOST`, and one whose repository names no host is blocked in a command that names `GH_HOST` or `--hostname`. A removal of `needs-human` or `needs-session` whose issue-or-PR read fails is blocked when it names its repository or goes through REST or `curl`, as is any such read under a rate limit, and a REST `DELETE` whose path or URL an expansion builds, and such a `PATCH` or `POST` whose path names labels or is an expansion alone, is blocked in a command that names a hold label. A REST URL's host is matched without case and with or without a port, a `#` fragment is dropped from its path, a full `https://api.github.com/graphql` URL given to `gh api` is read as `graphql`, `repositories/<id>/` is read as the repository with that id, every word of a `curl` call that names the host is judged, so a `Referer` header before the URL no longer hides it, and a path with an empty, `.` or `..` segment that leads to a hold label, a label set or a merge route is blocked.
- The merge guard blocks a `gh api` or `curl` call whose endpoint, URL or a field comes from an expansion when the command's text also holds a `pulls/.../merge` route or a merge mutation name, since the expansion can carry it into the call (`X='repos/o/r/pulls/5/merge'; gh api -X PUT "$X"`).
- The merge guard blocks a command that clears or replaces the whole label set of an issue or pull request: REST `DELETE` or `PUT` on `issues/<N>/labels`, a `PATCH` or `POST` of `issues/<N>` with `labels` (`gh api` with a field, or `curl` with data, sends `POST` when no `-X` is given, and a `-f`, `-F`, `--field` or `--raw-field` joined to its value counts), GraphQL `clearLabelsFromLabelable`, and `updatePullRequest` or `updateIssue` with `labelIds`, including one held in a variable, and a REST `PATCH`, `PUT` or `POST` with a `labels` field whose path an expansion builds.

### Changed

- The merge guard judges a backtick against the merge text it could hide: merge text that a top-level `printf` or `echo` prints, or that the `--body` or `-b` of one `gh pr` or `gh issue` comment, create, edit or review posts, in quotes, no longer blocks beside a live backtick when every other command in the call is a literal `echo`, `printf`, `cat`, `date`, `true` or `cd`. A `printf` format that is not one literal word, or that holds a conversion other than `%s`, `%b` and `%%`, keeps it blocked, since zsh evaluates such an argument as arithmetic. Any other command, an assignment, a redirect, an expansion such as `$name` or `$'...'`, a function or a loop keeps it blocked, and so does text inside a substitution or a pipe.
- The merge guard reads a removed label the way `gh` does, as a comma-separated value that may start with a line break or hold double quotes, so `--remove-label '"pr-verify-failed"'` is blocked too.
- The merge guard finds the `gh` group and subcommand past any flags written before them, as `gh` does, so a merge or a label removal whose flags come before its subcommand, or before the group, is judged as the plain form is. A leading flag whose arity it does not know is read both with and without a value, and a `gh pr` flag built from an expansion before the subcommand is blocked. A trailing `-R` with no value no longer hangs the guard, and a `gh` word before the group built from an expansion is blocked when the command merges (`gh "$F" pr merge`) or lifts, renames or deletes a hold label, a `gh api` call behind it included; a group that a literal `for` list binds is judged as each value.
- The merge guard's merge-text test resumes its search right after each `pr` it finds, so a match that starts in printed text no longer hides a merge inside it.
- The merge guard reads short flags bundled before another, so `curl -sX PUT .../merge`, `gh api -iX PUT .../merge` and `gh pr merge 42 -sdR owner/repo` are judged as their unbundled forms are.
- The merge guard never hands `gh` a repository name it could read as a file. It refuses a merge whose repository is not a plain `owner/repo` name, whose host `gh` is not signed in to (it sends that host nothing), or whose host only `GH_HOST` or `--hostname` in the command names, and it reads `www.github.com`, a port or user info in a pull request URL as github.com.

## [7.1.6] - 2026-12-15

### Fixed

- `block-no-verify` now stops the Bash and PowerShell routes that install a git hook or a command git runs later, on a commit, merge, checkout, fetch or status, with no permission check:
  - `-c core.hooksPath` (also `-ccore.hooksPath` and `--config-env`) on any git subcommand, not only `commit` and `push`. `-c core.hooksPath=/dev/null` still passes on a fixed list of read and checkout subcommands (`rev-parse`, `check-ignore`, `worktree`, `checkout`, `status` and similar), so the hooks' own git calls and the documented `worktree add` shapes keep working, while an alias or `submodule foreach` cannot reach a commit with hooks off.
  - `-c`, `git clone -c`/`--config` and `git config` writes of `hook.<name>.*` (config-based hooks), `include.path`, `includeIf.*.path`, `init.templateDir`, a non-boolean `core.fsmonitor`, and the keys whose value git runs as a command: `core.sshCommand`, `core.pager`, `core.editor`, `core.askPass`, `sequence.editor`, `diff.external`, `diff.<driver>.textconv` and `.command`, `merge.<driver>.driver`, `filter.<driver>.clean`, `.smudge` and `.process`, `credential.helper` and `credential.<url>.helper`, `gpg.program`, `gpg.<format>.program` and `gpg.ssh.defaultKeyCommand`, `pager.<cmd>`, `alias.<name>` and `submodule.<name>.update` starting with `!`, `remote.<name>.uploadpack`, `.receivepack` and `.vcs`, `uploadpack.packObjectsHook`, `gc.recentObjectsHook`, `core.gitProxy`, `core.alternateRefsCommand`, `trailer.<token>.cmd` and `.command`, `mergetool.<tool>.cmd`/`.path`, `difftool.<tool>.cmd`/`.path`, `browser.<tool>.cmd`/`.path`, `man.<tool>.cmd`/`.path`, `guitool.<name>.cmd`, `interactive.diffFilter`, `imap.tunnel`, `instaweb.browser`/`.httpd`, `help.browser`, `web.browser`, the `sendemail` `toCmd`, `ccCmd`, `headerCmd` and `sendmailCmd` keys and `smtpServer` naming a program, `url.ext::….insteadOf`, `protocol.allow=always`, and `protocol.ext.allow` other than `never`. A value that runs nothing of the agent's choosing (empty, a boolean, `:` or `cat`) passes. Setting these keys, `core.editor`, `core.pager` and `gpg.program` included, is owner work.
  - A key named through an expansion, `git config --edit` (or `git config edit`), `git config --rename-section` into one of those sections, and `git init` or `git clone` with `--template`.
  - `GIT_CONFIG_KEY_<n>` with its `GIT_CONFIG_VALUE_<n>`, and each `GIT_CONFIG_PARAMETERS` entry, judged like `-c` (so `diff.renames=true` and `core.pager=cat` pass; a key built from a variable does not), and `GIT_TEMPLATE_DIR`, `GIT_CONFIG_GLOBAL` or `GIT_CONFIG_SYSTEM` (at anything but `/dev/null`), `HOME` or `XDG_CONFIG_HOME` repointed for git: as a prefix (bare, after `env` or after `sudo`) on the git command itself or on a `bash -c`, `sh -c` or `pwsh -c` whose commands run git, or by `export`, `declare -x`, a bare assignment, `env` with no command, or `$env:` in PowerShell anywhere in a command that runs git. A prefix on another command (`HOME=/tmp/h npm test && git status`, `env HOME=/tmp/h npm test && git status`, `GIT_CONFIG_GLOBAL=$T/gitconfig bash tests/run.sh`) passes.
  - Shell writes into a hooks directory (`.git/hooks/`, `.githooks/`, `.husky/`, the repository's own `core.hooksPath`, a bare repository's `hooks/`, `$(git rev-parse --git-common-dir)/hooks/`, or a path whose `hooks` or `config` parent is a variable) or into a git config file (`.git/config`, `config.worktree`, `~/.gitconfig`, `~/.config/git/config`): `>`, `>>` and `>&file` redirects, `tee`, `cp`, `mv`, `install`, `ln` (and a link to a hooks directory or config file) and `rsync`, with each command's value-taking options skipped and `-t` read as a target directory only where it is one (not rsync's `--times`), `chmod`, `dd of=`, `sed -i`, `curl -o`, `--output-dir` and `-O`, `wget -O` and `-P`, `tar -C` in extract mode (`-x`, `--extract`, `--get`; create, list, append and update read from it) and `unzip -d`, with bundled short flags, options after the operands and a `timeout` prefix. Relative targets resolve through earlier `cd` and `pushd` (`-P`, `-L` and `--` included); after `cd -`, `popd` or `pushd ±N` the directory is unknown, so a relative `hooks/`, `config` or hook-named target fails closed. A wrapper's own options are skipped per wrapper (`command -p`, `time -p` take no value; `time -o` is itself a write). A copy into a directory is judged by the names copied into it (`cp notes.txt .git/` passes, `cp x .git/config` does not), and a recursive copy or archive extraction into a git directory, whose names are not knowable, is denied. The redirect on a `bash -c` or `sh -c` command is checked like any other, and a glob or brace target that could reach a hooks directory or git config file fails closed: one with a `.git` or `*.git` path component, `.githooks`, `.husky` or a git config name, or a `hooks` component under such a directory or a globbed parent (`.github/workflows/*.yml` and a project's own `hooks/*.sh` pass). A two-operand copy to a destination that is not an existing directory is judged as that file name alone (`cp ~/.gitconfig ~/gitconfig.bak` passes), and `sed`, `perl` or `ruby` in place judges only its file operands, never the script.
  - An interpreter (`python`, `node`, `ruby`, `perl`, `awk`, `php`, `pwsh`), `xargs` or `find` with an `-exec`, `-execdir`, `-ok` or `-okdir` action (not `-executable`) in a command that names a hooks directory or git config file as a path: `.git/hooks`, `.git/config`, a user git config, `.githooks`, `.husky`, or the repository's configured hooks path as a whole path component. Read-only shapes such as `find … -not -path '*/.git/*' -exec …` and `pip install git+https://…/pre-commit-hooks.git` pass.
  - PowerShell `Set-Content`, `Add-Content`, `Out-File`, `Tee-Object`, `Copy-Item`, `Move-Item`, `New-Item` (symbolic links included) and `>` into those paths.
- Reading hooks (`cat .git/hooks/pre-commit`, `ls .git/hooks`, `Get-Content`), `git config --get`, `git hook list`, `lefthook install`, and writes to a project's own `hooks/` folders (`plugins/*/hooks/`, `src/hooks/`) still pass.

## [7.1.5] - 2026-12-15

### Fixed

- Pre-commit and pre-push content checks skip ten formatting processes when both findings files are empty. Both scans and both changed-line range checks still run.

## [7.1.4] - 2026-12-15

### Fixed

- The secret guards no longer lose a secret they found. `secret-pattern-detection` runs one `grep` to detect a secret and more to label it. When the label step failed, the guard read the empty label list as "no secret" and let the write through without a word. It now blocks with the label `a secret pattern (line unknown)`. The `pre-commit-content` and `pre-push-content` scan reports the same label when its label step returns nothing.
- When the detecting `grep` itself fails, `secret-pattern-detection` and `block-github-post-content` now show the "guard did not run" notice, and deny the call if `deny_on_crash` names them. Before, the call passed in silence.

## [7.1.3] - 2026-12-14

### Fixed

- The run-guards and bash-row-parity test suites pass in a checkout under the temp directory, on Git Bash and with shfmt 3.15.0 as well as 3.14.1. No guard changes.

## [7.1.2] - 2026-12-14

### Fixed

- **A `gh` call whose `--repo` is a URL waits for the right cool-down.** The shared gh seam (`gh-reads.sh`) read the host of `https://github.com/<owner>/<repo>` as `https:`, so it checked a cool-down file that never exists and sent the call while github.com's rate-limit cool-down was active. It now reads the URL's host, and drops a leading `www.` from a URL or a `HOST/OWNER/REPO` value, as gh does.

## [7.1.1] - 2026-12-14

### Fixed

- `block-root-delete-target` grants the `$CLAUDE_JOB_DIR/tmp` allowance only to the session that job runs: the job directory's `state.json` must name the payload's `session_id` as its top-level `resumeSessionId`. A settings `env` block that names another job of the same user, a payload with no `session_id`, and a `state.json` that is not JSON or is over 64 KiB grant nothing.
- `block-root-delete-target` refuses a glob in a checkout whose matches reach the `.work` that holds its `.work/reaped` recovery store (`rm -rf <clone>/.w*`, and `rm -rf .w*`, `.work*` or `.[w]ork` from the checkout). A glob that misses that `.work`, or one in a checkout whose `.work` holds no store, is judged as before.

## [7.1.0] - 2026-12-14

### Changed

- block-foreground-wait moves a foreground `until` or `--watch` Bash call to the background instead of refusing it: it returns `updatedInput` with `run_in_background` set to true, no `permissionDecision`, and a note that the wait moved. It still refuses an injected skill command, a call made while `CLAUDE_CODE_DISABLE_BACKGROUND_TASKS` is set, and a command that runs `gh`, since block-pr-poller judges that call as sent, in the foreground, on another hooks.json row, and refuses a pull-request poll loop in the background; and a command that names `monitor-poll.sh`, since source-control's monitor-poll-background-gate judges that call as sent and refuses the script in the background without `--once`.
- block-pr-poller rewrites a Bash `gh event listen` on a pull request that has one partial `--event` list to the full event set, instead of refusing it. The list and the pull request URL must be arguments of the listen itself, and the listen's other arguments and the text before it must hold no quotes, expansions, comments or redirects. Two lists, no list, a list from a variable, an `--event` on another command, a listen inside quotes, a comment or a heredoc, Monitor and an injected skill command are still refused.
- `run-guards.sh` carries a guard's `updatedInput` only when that guard is the one rewrite on the row, the run exits 0, and no guard returned `deny` or `ask`. Otherwise it refuses the call with that guard's own reason.

### Fixed

- The shared bash parser runs a shfmt found only in ~/.local/bin under its
  timeout, instead of reporting a failed timeout call as a parse error.
- The body-format guard judges a here-doc piped into `gh pr create`, `gh pr
  edit` or `gh issue create` from `cat`, `cat -`, `envsubst` or `tee`, also
  behind wrapper words such as `env` or `command` (not `command -v`), never a
  program's source such as `python3 - <<'PY'` or a here-doc a later `<` redirect
  replaces, and treats `--body-file /dev/stdin` and `/dev/fd/0` like
  `--body-file -`.

- A shfmt refusal says to escape `find`'s grouping parentheses only when the `(` shfmt stops at belongs to a `find` command. A `(` in another command on the same line, as in `find . -name x; ls -d (a|b)*`, gets the zsh check again.

## [7.0.0] - 2026-12-14

### Added

- `shfmt_parse_timeout_seconds` option: how long the Bash guards wait for shfmt to read one command before they refuse the call. Default 5 s; left unset on Windows, 15 s, where slow shfmt starts had refused ordinary commands at 5 s. A value over 15 counts as 15, so the three shfmt reads of a refused command and the Windows seed parse still finish inside the 60 s hook rows.

- `block-root-delete-target` protects a checkout's `.work/reaped`, where the source-control worktree reaper keeps its recovery archives, under every allowed root and the working tree: the store, anything in it, the `.work` holding it and a glob in that `.work` that reaches it are refused. A `.work/reaped` with no `.git` beside it is judged as before.
- `block-root-delete-target` allows a recursive delete strictly under a background session's `$CLAUDE_JOB_DIR/tmp` when the hook's own environment carries `CLAUDE_JOB_DIR` as an absolute path to a job directory that is not a symlink, resolves to a direct child of `~/.claude/jobs`, is owned by the current user and holds a regular `state.json`, and whose `tmp` is its own rather than a link to another job's. The `tmp` directory itself, its glob, the rest of the job directory and every other job stay refused, and without the variable nothing under `~/.claude` is allowed.

### Changed

- block-pr-poller denies `gh pr checks --watch` in the foreground, the background and a Monitor command, and `gh run watch` unless `-i` (`--interval`) is 90 seconds or more, since gh re-reads every 10 and 3 seconds by default. Both reasons point at `/source-control:pull-request monitor` and the full `gh event listen` event set. The fallback it names when Event Streams is not enabled is now `gh run watch <run-id> -i 90 --exit-status`.

- A refusal for an unescaped `find` group now says to escape the grouping parentheses as `\(` and `\)` instead of calling it a zsh construct, and a refusal for an unclosed quote names the usual cause: an apostrophe inside single quotes or a backtick inside double quotes.
- The block-foreground-wait and block-pr-poller rows, whose hook timeout is 10 s, hold the parse bound at 6 s (`run-guards.sh --parse-timeout-cap`), so a slow parse is refused by the guard instead of timing the hook out and letting the call through.

### Removed

- `GUARDRAILS_SESSION_UNWATCHED` and the attended ask. block-dangerous-git and block-root-delete-target block in every session, attended or not, and the reason ends with the command for the owner to run themselves (`! <command>` for a Bash command, in PowerShell for a PowerShell one), except a recursive delete of a filesystem root and a command holding a control, bidi or invisible formatting character, which get no command to run; settings-write-ask denies every matched settings edit and tells the agent to show the owner the change. No guardrails hook returns an `ask` decision, so a session nobody is watching no longer stalls on a prompt. The guardrails copies of the shared attended predicate (`hooks/session-attended.*`) are gone.
- The portable `core/dangerous-git-policy.mjs` CLI drops `--attended` and `--unwatched` and never returns `"decision": "ask"`; every finding is a `deny`.

### Fixed

- The owner-run tail is also withheld for any command holding a control, format, private-use, surrogate, unassigned, line or paragraph separator character, a space other than U+0020, or a default-ignorable code point (tag characters, variation selectors, Hangul fillers, U+034F, U+17B4-17B5, U+180B-180F). `block-dangerous-git.mjs` classifies by Unicode category; `refuse.sh` matches the other characters as UTF-8 bytes, withholds unassigned code points only in the blocks it lists, and does not withhold surrogates. Lookalike letters are not covered.

- The merge guard counts a cancelled check as pending while a newer run of its workflow is queued or in progress on the same head, and names any other cancelled check apart from failing ones with a re-run instruction.
- The merge guard and the lane disarm guard refuse a backtick only where bash would run it, so a backtick inside single quotes or escaped no longer blocks.
- The merge, lane disarm and root-delete guards read a literal `for NAME in a b c` list and a `NAME=$(mktemp -d)` binding as the values they set; any reassignment, read, function, eval or PATH change still leaves the target unresolved.
- The GitHub post-content guard no longer flags a here-doc body for naming the body file's own path.
- The body-format guard judges each `gh pr create`, `gh pr edit` and `gh issue create` segment against its own body flags, and says to edit the body file in a separate call when the command names that file before gh reads it.
- A command bash cannot parse but zsh can is still refused, now with the zsh-only construct named and its bash spelling.

- The merge-readiness check no longer says no newer run of a cancelled check's
  workflow is in flight when it could not read the workflow-run list or another
  app posted the check; it says it could not tell.
- The shared bash parser bounds its bash re-parse and zsh probe of a rejected
  command by the same timeout as its first parse.
- The body-format guard judges each of several `gh pr create`, `gh pr edit` or
  `gh issue create` segments that reads `--body-file -` against its own
  here-doc.

## [6.5.11] - 2026-12-13

### Fixed

- **`block-noncanonical-commit` allows a backslash-escaped `$` in a double-quoted `-m` message.** A message such as `-m "\$expand=members"` was refused even though the shell keeps the `$` literal. A `$` after an odd number of backslashes now counts as literal; after an even number (`"\\$x"`) it still expands and is refused, as are `$x`, `${x}`, `$(...)` and an unescaped backtick in a longer message. The PowerShell check is unchanged.

## [6.5.10] - 2026-12-13

### Fixed

- `block-convention-violation` reads the subject from the here-doc that feeds the `git commit -F -` statement, not from the first here-doc in the command. An earlier here-doc, such as a `python - <<'EOF'` script, no longer gets the commit refused, and a commit whose own here-doc opens with a non-conforming line is still refused when another here-doc comes before it.

## [6.5.9] - 2026-12-13

### Fixed

- `block-root-delete-target` no longer refuses a quoted heredoc read by `wc`, `grep`, `head` or `tail`, such as `wc -c <<'EOF'` over a body that opens a markdown code fence. The guard skips such a body only when nothing after the heredoc on its line runs or writes, so `wc -c <<'EOF' | bash`, `head > f.sh <<'EOF'` and `tail <<'EOF' > f.sh` are still refused, as are `cat > f.sh <<'EOF'` and `tee f.sh <<'EOF'` over a body holding a substitution.
- `block-root-delete-target` no longer refuses decoded text grepped for a pattern whose backticks sit inside single quotes, such as ``gh api … --jq .content | base64 -d | grep -nE '^\| `(id|scope)`|considered'``. That holds only when `grep` alone reads the decoded text and no later stage runs: decoded text sent to `sh`, `bash`, `source`, `eval`, `xargs` or any other command after the `grep`, or to a command before it, is still refused.

## [6.5.8] - 2026-12-12

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-eol-work` flag for eol-normalizer's row); no other change to this plugin.

## [6.5.7] - 2026-12-12

### Fixed

- `merge-guard` lets an unparsable PowerShell command through when it names no `gh`, `github`, network cmdlet (`Invoke-RestMethod`, `Invoke-WebRequest`, `irm`, `iwr`, `curl`), splat or dynamic call target, so a command that names merge only in other text, such as an Excel file path, runs. An unparsable command that names any of them, including `& gh`, a quoted `gh` and `& gh @args`, is still refused.

## [6.5.6] - 2026-12-10

### Changed

- `warn-plugin-cache-walk` now exits before its `jq` check when the Bash or PowerShell command names neither `.claude/` nor `CLAUDE_CONFIG_DIR`. The quick test used to read the whole payload, whose `transcript_path` always sits under `~/.claude`, so the early exit never fired. Warnings are unchanged.

### Fixed

- The `block-pr-poller` refusals name a wait that works without the GitHub Event Streams preview: when `gh event listen` fails with "not enabled for this account", run `gh run watch <run-id> --exit-status` in the background and read the checks, labels and review threads once when it ends.

## [6.5.5] - 2026-12-10

### Fixed

- The pre-commit and pre-push content scans report every finding on a line, so a line holding both a secret and a machine-specific path (or two secret patterns) names both instead of only one; a finding reached through two passes is still reported once.

## [6.5.4] - 2026-12-09

### Fixed

- A git-hook check that cannot create its temp directory now says the check did not run and how to fix `TMPDIR`, instead of passing silently.
- `commit-msg-convention` says when its resolver is missing instead of passing silently, and marks a resolver diagnostic cut at 300 bytes.
- The content scan names each file over 1 MiB that it did not read, so a large file is not committed or pushed unscanned without notice.
- `reference-verify.sh` fails and says nothing was checked when `hooks/run-guards.sh` is missing.
- The cli-flag refusal says the decline key clears this clone only, and that a CI job running the check reads no clone setting.

- block-cross-domain deny reasons say that only the user fixes the domain map or turns the guard off (`block_cross_domain_enabled`).

## [6.5.3] - 2026-12-08

### Fixed

- `block-root-delete-target` now binds `D=/path; rm -rf "$D/docs"` when the assigned path holds a folder named like a shell keyword, such as `x-eval-y` or `x-set-y`, and judges the delete or move the way it judges a plain path. Before, the keyword stopped the variable from binding and the hook let the delete through without a prompt.

## [6.5.2] - 2026-12-08

### Fixed

- The setup skill's list of the only writes it makes now includes git-hook entry declines and the entry removals you approve, matching the steps it runs.

## [6.5.1] - 2026-12-07

### Changed

- Synced shared `gh-reads.sh` and `merge-readiness.sh` sentinel cleanup for enforcing `no-magic-ids` with no behavior change.

## [6.5.0] - 2026-12-06

### Added

- Extract the harness-agnostic portable Node command-safety engine (`core/dangerous-git-policy.mjs` and `core/shell-parse.mjs`) with a standalone CLI returning structured JSON decisions, plus a thin `k = 1` Claude Code `PreToolUse` Node adapter (`hooks/block-dangerous-git.mjs`) verified byte-for-byte equivalent against `hooks/block-dangerous-git.sh`.

### Changed

- The hook stdin timeout option now reads "Stdin read timeout (seconds)" in /config, short enough to show in full.

## [6.4.0] - 2026-12-05

### Added

- `merge_guard_ignored_checks` accepts a scoped entry, `<app slug>:<check name>@<owner>/<repo>:<base branch>`, which ignores that check only on a pull request into that base branch of that repository; a merge of the same pull request shape into any other base or repository still blocks on it. The repository compares without case, as GitHub's names do, and the base branch with case, as git's refs do. An unscoped `<app slug>:<check name>` entry behaves exactly as before, and the default is unchanged. The merge guard and `/source-control:pull-request merge` read the rule from the same `merge-readiness.sh`, so a long-lived integration branch that already carries known-failing checks no longer forces turning the guard off or ignoring those checks on every pull request.

## [6.3.9] - 2026-12-05

### Changed

- block-root-delete-target judges an `mv` source that resolves at hook time to an existing regular file the way it judges a non-recursive `rm` of that file, so moving one file out of another checkout, such as `mv <other checkout>/README.md <other checkout>/.work/README.md` or the same move through a variable bound to a literal earlier in the command, no longer asks with a reason that calls it a recursive delete. A directory, glob, symlink or junction, missing or `.git` source still asks, as do a source under `~/.claude`, a `block_root_delete_target_protected_trees` entry or another session's scratchpad, a destination left with an unresolved variable, and a `-t` move or one `xargs` or `parallel` feeds.

## [6.3.8] - 2026-12-05

### Changed

- block-cd-prefix lets a `cd <dir>` command through when every later git call has a `-C` among its global options and every such `-C` names a literal absolute path (`/…`, `X:/…`, `X:\…`, or an unquoted `~/…`), and no segment writes to a relative path. A git call with no `-C`, or with a `-C` that is relative, `.`, quoted `~/`, or holds a variable or substitution, is still refused, as is a `-C` that comes after the subcommand ([#20554](https://github.com/melodic-software/claude-code-plugins/issues/20554)).

## [6.3.7] - 2026-12-05

### Fixed

- The PreToolUse convention guard (`block-convention-violation.sh`) no longer refuses a heredoc commit whose subject opens the way git itself writes one: `Merge`, `fixup!`, `squash!` or `amend!` followed by a space, or `Revert` or `Reapply` followed by a space and a double quote. It skips the same prefixes as the commit-msg git hook `commit-msg-convention.sh`, which now skips `Reapply "` too, the subject git 2.43 and later writes when it reverts a revert. So a merge, revert or fixup commit written through a heredoc passes even when the guard sees no merge, rebase or other git operation in progress. The guard skips only when the command holds a single heredoc, so an earlier heredoc's first line cannot excuse the commit's own subject, and it reads a `<<-` heredoc's subject without the leading tabs the shell strips. A subject such as `Mergers and acquisitions` is still checked against `subject_pattern`.

## [6.3.6] - 2026-12-04

### Changed

- block-cd-prefix: the reason says to drop the leading `cd`, that a git call that already has `-C` needs no `cd`, and to pass a multi-line commit message on stdin with `git -C <abs path> commit -F - --cleanup=verbatim` and a quoted heredoc, not a message file.
- block-foreground-wait: the `until` reason adds that a wait on a background task's output file goes in a Monitor command without starting the task again, a build that has not started runs in the foreground with a longer Bash timeout, and a loop moved into a script file still waits in the foreground. The reason is the same for a command a skill injects (PreSkillShellCommand), since no guard's text depends on which event fired. The `--watch` reason is unchanged.
- merge-guard, block-github-post-content and block-fix-request-post: a PowerShell command that does not parse as bash is still refused, in the same single parse a Bash command gets, and the reason now names the PowerShell construct found outside quoted text (an `@(...)` array, a splatted `& gh @var`, or `(...)` grouping or a method call) in place of advice to install shfmt. When the command names gh or holds an array or splat, it says to run gh posts and merges from the Bash tool with literal arguments. A shfmt line:col that counts in a rewritten copy of the command is left out.

## [6.3.5] - 2026-12-04

### Fixed

- In a linked worktree with no personal convention file of its own, the commit-msg convention hook and the PreToolUse subject check now read `docs/conventions/source-control.local.yaml` from the repository's main checkout, so a `subject_pattern` set there is enforced instead of silently off. A worktree's own entry at that path still wins, even a symlink or other non-regular entry, which disables the check with its diagnostic instead of falling back. The main checkout is the one `core.worktree` names when it is set. The main checkout's file must still be ignored by git and not a symlink, and the rejection message names the main checkout's file as your personal convention. The PreToolUse check's cached pattern refreshes when the main checkout's file changes, when a dangling symlink appears at the worktree's own path, and when the ignore state of whichever personal file is in play may have changed (its checkout's `.gitignore` files down to `docs/conventions/`, `info/exclude`, index and `core.excludesFile`). For the repository's own file it watches the ones the resolver's ignore check reads: the git dir and index an inherited `GIT_DIR` or `GIT_INDEX_FILE` names, a linked worktree's own `core.excludesFile` from its `config.worktree`, and a relative `core.excludesFile` taken from the top of the work tree. The check finds the main checkout with the same git environment cleared as the resolver, and a main checkout named by `core.worktree` without a `.git` entry of its own is checked against its own ignore rules. Carriage returns in the git output those paths come from are stripped, so a CRLF-emitting git cannot leave the cache watching paths that never exist ([#20548](https://github.com/melodic-software/claude-code-plugins/issues/20548)).

## [6.3.4] - 2026-12-04

### Changed

- Migrate all guardrails hooks, git-hooks assets, and dispatcher from monolithic `hooks/hook-utils.sh` to focused `hook-{json,path,git,shell-words,bash-parse,stdin,file-path,output,telemetry,git-parse}.sh` modules, fix `HOOK_BPS_PARSES` / extglob soft-mode handling and `sudo` flag handling, and remove `hooks/hook-utils.sh` (#20855).

## [6.3.3] - 2026-12-04

### Changed

- On Windows, `block-windows-drive-tmp` learns whether POSIX `/tmp` is the user temp directory from the `/tmp` line of `/proc/mounts` (its `usertemp` option, or a source equal to `%TEMP%`) instead of running `cygpath` twice and `mount`, so a Bash call that names a temp path no longer forks them. When `/proc/mounts` is unreadable or has no `/tmp` line, the guard runs the old probes. A host where `mount` and `/proc/mounts` disagree about `/tmp` now follows `/proc/mounts` ([#20556](https://github.com/melodic-software/claude-code-plugins/issues/20556)).

### Fixed

- On Windows, `block-windows-drive-tmp` now blocks a copy, move or creation into a drive-root temp path in three forms it let through: a trailing redirect or a `find -exec ... \;` terminator taken as the destination (`cp ./a /c/tmp/x 2>&1`, `cp a C:/tmp/x >/dev/null`, `find . -exec cp {} /c/tmp/ \;`), a write on one line of a multi-line command (`cp ./a /c/tmp/x` then `echo done`), and a write inside a subshell, an unquoted `$(...)` or backticks (`(mkdir -p /c/tmp/x)`, `echo $(touch C:/tmp/y)`). The new checks skip heredoc bodies and `#` comments, which are checked as before.

## [6.3.2] - 2026-12-03

### Changed

- On Windows, `block-windows-drive-tmp` splits a command that names `/tmp` into segments in the same shell instead of a process substitution, so a Bash call that mentions a temp path starts one process fewer. Every verdict is unchanged: `hooks/block-windows-drive-tmp.test.sh`, which covers multi-segment commands, and `hooks/bash-row-parity.test.sh`'s 246 recorded decisions both pass unchanged ([#20556](https://github.com/melodic-software/claude-code-plugins/issues/20556)).

## [6.3.1] - 2026-12-03

### Changed

- `pre-push-content` scans every non-merge commit of a push in one pass instead of one scan per commit, so a 50-commit push of 1,000-line files drops from about 5.5 s to about 1.8 s; it still judges each commit's own added lines, names the commit that adds each finding, and scans merges against every parent as before.

- The `pre-commit-content` and `pre-push-content` git hooks judge machine-specific paths for all files in one batch instead of one full path scan per file over 32 KB or holding non-ASCII text, so a push of 100 new 1,000-line files drops from about 4.3 s to about 0.9 s and a 675-file push from about 4.1 s to about 1.9 s; each file keeps the same findings.

### Fixed

- The GitHub access module (`lib/gh-reads.sh`) no longer caches a 200 reply whose Content-Type is JSON and whose body opens as JSON but does not parse (a reply cut off in transit); before, one such reply was replayed on every "not modified" answer. Filtered (`--jq`, `--template`) and non-JSON replies cache as before. The cache key changed, so existing entries are not read again (one cold cache). Needs `jq`; without it, JSON replies are not cached.

## [6.3.0] - 2026-12-03

### Added

- `warn-plugin-cache-walk` warns, and never blocks, when a Bash or PowerShell command runs `grep -r`, `rg`, `find` or `du` over the whole plugin cache: the `.claude/plugins` directory, its `cache`, or a marketplace or plugin directory in it, rather than one `<marketplace>/<plugin>/<version>` directory. The warning, in `additionalContext` with no permission decision, points at the Grep or Glob tool rooted at the plugin's `installPath` and at `timeout` on shell walks. On a Windows host, audit subagents running such walks left grep processes with no parent when the Bash tool timed out, which kept CPU near 99% for hours. It runs inside the existing Bash/PowerShell guard row, with pure bash string tests and no extra process. An `rg --files` listing of the cache warns too. A `find` with `-maxdepth` 4 or less passes. Kill switch: `warn_plugin_cache_walk_enabled`, on by default.

## [6.2.0] - 2026-12-03

### Added

- route the tracker, morning-brief, merge-readiness and lane-PR-guard GitHub reads through the shared seam

  The four bash GitHub wrappers outside source-control now reach gh
  through lib/gh.sh, so outside CI every call runs lib/gh-reads.sh: the
  cool-down check, the call log, the ETag cache and the rate-limit stop.
  A cool-down (exit 75) reads as a rate limit to retry later in each.

  - merge-readiness _mg_api runs gh through a sibling gh.sh in a child
    bash, because timeout needs a command, not a function. Exit 75 sets
    MG_RATE_LIMITED (carried back from background reads) and the CLI
    answers UNCHECKED. The no-timeout watcher now kills the process tree,
    since the seam puts a layer between the watcher and gh.
  - merge-guard blocks a merge whose reads hit a cool-down instead of
    letting it run unchecked: before the seam those reads went to GitHub,
    so running unchecked here would have loosened the guard.
  - block-lane-pr-disable-auto lpd::gh runs gh through a sibling gh.sh;
    it already blocks on a failed author read and now names the rate
    limit.
  - The tracker's wit_run_gh and wit_gh_capture reads go through
    wit_gh_read: a gh shell function already defined (the api-budget
    wrapper in CI, which gh.sh would bypass, or a test's stub) runs as
    before; otherwise the seam, or plain gh for an adapter copy that
    sits outside the plugin. A cool-down exits 8, unavailable. Writes
    stay literal gh.
  - morning-brief sources the plugin's lib/gh.sh; gh_read reports a
    cool-down as an UNREADABLE rate-limit line; presence checks use
    gh_present, since command -v also finds the gh function.

  New generated copies: gh.sh, gh-reads.sh and resolve-convention-home.sh
  beside each merge-readiness.sh copy, and work-items/lib/gh.sh.

  Tests: each wrapper has a case proving the call goes through gh-reads
  outside CI and that a live cool-down reports a rate limit with no gh
  call. Guardrails and morning-brief tests pin RUNNER_TEMP. Tracker tests
  answer unwrapped calls and unset RUNNER_TEMP to avoid the CI wrapper,
  so they set GHX_STATE_DIR to an unwritable path, the documented "no
  writable state folder runs plain gh" path, now pinned by a
  gh-reads.test.sh case.

## [6.1.3] - 2026-12-03

### Fixed

- The merge guard judges check runs and commit statuses with the shared check rollup rule (`check-rollup.jq`): of several runs of one check, the last-created (highest id) stands, so a lower-id queued run cannot hide a failure from `--auto`; a completed run with no conclusion now holds as pending instead of passing; a status with no state holds as pending. Its policy layers (ignored checks, the skipped-run fallback, matrix supersession, the CI Status replacement) order runs the same way, and a missing rule file leaves the merge unchecked, never ready.

## [6.1.2] - 2026-12-03

### Changed

- The secret guard on Write, Edit and NotebookEdit no longer starts grep for content that holds none of the fixed text every secret pattern needs (`AKIA`, `ghp_`, `-----BEGIN` and the rest, listed beside each pattern in `lib/secret-detection/secret-patterns.sh`), and decides such content before its path checks. A clean edit skips the grep process and, for a file in the project under a temp directory with a short Windows name, two `cygpath` processes; on one Windows host the row's p50 on a clean Write or Edit drops by about a fifth. Content holding any of that text, or longer than 32,768 characters, is scanned by grep as before. The git hooks and the Bash guard that share the library skip grep the same way. Every verdict is unchanged; `hooks/write-row-parity.test.sh` pins the Write, Edit and NotebookEdit rows' decisions and messages on 180 payloads (#20557).

## [6.1.1] - 2026-12-03

### Changed

- Shared `check-rollup.jq` synced where this plugin carries it ([#20802](https://github.com/melodic-software/claude-code-plugins/pull/20802)); no other change to this plugin.

### Fixed

- The git guards (block-dangerous-git, block-no-verify, block-noncanonical-commit, block-convention-violation) now recognize git behind a variable (`$G push --force`, `"${G}" ...`), a command substitution or backticks (`"$(which git)" ...`), a path to the binary (`/usr/bin/git`, `git.exe`, `git.cmd`) and a wrapper, and give each the verdict plain `git` gets. A variable bound to a literal earlier in the command is split into its words when they add only wrappers and global options (`G="git -C /repo"; $G push ...` is judged in `/repo`); any other expansion at the command position, unless a later word is git, is judged as git only by block-dangerous-git and block-no-verify, so the commit-message and cross-domain checks never prompt on a command that may not be git. An expansion that also hides the subcommand (`$(echo git push --force)`) is still not read. No verdict is loosened.

## [6.1.0] - 2026-12-03

### Added

- `block-dangerous-git` now stops a `git push` refspec with an empty source (`git push origin :feature`), which deletes that ref on the remote; a lone `:` (the matching-branches push) and a dry run pass. An attended session asks, an unwatched one blocks, and the new `push-delete` token in `block_dangerous_git_allow` permits it. This replaces the `Bash(git push * :**)` permission ask rules, whose mid-pattern `:*` drew a Claude Code syntax warning when a desktop WSL `claude -p` session started.

### Changed

- Git hooks start fewer processes per check: the binary-content test lists only the changed
  paths instead of the whole index or pushed tree, a check with no binary file keeps its
  changed-line list without another awk, and reading a staged file no longer pipes its index
  entry through tr.

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-batch-writes` flag for `PostToolBatch` rows); no other change to this plugin.

### Fixed

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) reads a copy stamped over an older, shorter asset list as `stale`, not `modified`, when at most 8 of the entry's assets are installed, the stamp matches a subset of them, and each asset the stamp leaves out has an mtime no newer than the script copy. A hand edit to the script, `check-lib.sh`, a stamped asset, or a left-out asset with a newer mtime still reads `modified`. `copy` and `config-hook` judge every entry they copy before the first write, so refreshing one entry's shared `check-lib.sh` no longer makes the other entries in the same run read `modified` and get refused.

- The `block-main-checkout-edit` hook's headless hint runs `git worktree add --no-track`, so the worktree's new branch no longer tracks the default branch; its test asserts the flag.

- The vendored git-hook installer's `config-hook` no longer deletes a file the same run wrote when a retired entry's script name equals a current entry's script or asset name: it deletes a retired copy only while the file still holds that retired copy or its stub.
- `config-hook` replaces a retired copy with a stub that exits 0, and reports `stubbed`, while a `hook.<plugin>-<entry>.*` git config key outside its own include still runs it, so that hook no longer fails on a missing file; it deletes the stub once no such key remains.
- A retired check whose carrying entry is installed and wired but edited or out of date is said to run through that entry, naming the copy's state, instead of not running until the entry is installed; a carrier no longer wired into its hook manager is still said not to run it. `plan`'s retired `superseded` decision carries the carrier's state as `carrierState` (`missing` for an unwired carrier).
- A lefthook job for a retired entry under a quoted hook key (`"pre-commit":`) or a dotted top-level block (`.common:`) is credited to that key instead of the hook above it.

- `block-root-delete-target` judges a recursive delete or move operand written with `${NAME:?}`, `${NAME:?msg}`, `${NAME?}`, `${NAME:-word}`, `${NAME-word}`, `${NAME:=word}` or `${NAME=word}` the way it judges `$NAME`, because each expands to `$NAME` whenever `NAME` is set. So `rm -rf "${HOME:?}"` is refused as a root delete, `D=/elsewhere; rm -rf "${D:?}/docs"` is judged as a delete of `/elsewhere/docs`, and `"${X:?}/"`, `"${X:?}"/*` and an unquoted `${S:?}/x` are refused like `"$X/"`, `"$X"/*` and `${S}/x`. It also judges each operand with every name unset, so `${NAME:-word}`, `${NAME-word}`, `${NAME:=word}` and `${NAME=word}` read as `word` and `${NAME:+word}` and `${NAME+word}` as nothing, and with every name set, where `${NAME:+word}` reads as `word`. So `rm -rf "${X:-/etc}/x"` is judged as a delete of `/etc/x` and `rm -rf "${X:+y}/etc"` as a delete of `/etc`. A default word written with `$'...'` or `$"..."` is refused as a bare variable. It judges `"$NAME"/x` as `"$NAME/x"`, and resolves a name bound to a literal inside a default word, so `D=/elsewhere; rm -rf "$D"/docs` and `D=/elsewhere; rm -rf "${A:-$D}/docs"` are judged as deletes of `/elsewhere/docs`. These operands used to pass unchecked. The old reading still applies too, so no operand that was refused before is let through. The bare-variable refusal's Fix line now says only to write the path out literally.

- The `block-convention-violation` hook checks a `git -C <dir> commit` subject against the convention of the repository at `<dir>`, resolving a relative `-C` from the earlier ones as git does. Before, it always used the session directory's convention, so the wrong pattern blocked or allowed a commit to another repository. A commit with no `-C` still uses the session repository's convention. When one command holds several stdin-form commits, the first one takes the first heredoc subject even when it is not checked (its repository has no convention, it is an `--amend`, or a merge or rebase is in progress), so a later commit never judges that subject by its own repository's pattern.

## [6.0.4] - 2026-12-02

### Changed

- On Windows the shared `exec-bash.mjs` launcher's `--bps-seed` no longer starts jq: it turns shfmt's parse into the guards' list form in node. The list is the one `hook-utils.sh`'s jq program produces, checked command by command against the guard suites' commands; a library whose jq program differs from the one ported gets no seed and parses in bash as before (#20556).

- The guard dispatcher (`run-guards.sh`) looks jq up on PATH once per call, so each guard's jq check reads bash's hash table instead of searching PATH again. On a Windows host with a long PATH that search cost about 27 ms per guard, 11 times per Bash call. Every verdict is unchanged; `hooks/bash-row-parity.test.sh` pins the Bash, PowerShell and Monitor rows' decisions on 246 payloads (#20556).

## [6.0.3] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [6.0.2] - 2026-12-02

### Added

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) reads an optional `retiredEntries` list (`{ name, event, script, assets?, carriedBy? }`) from `entries.json`. `verify` reports an installed retired entry as superseded drift, naming its stamped copy, its pre-commit.d marker, its lefthook job, its husky line or its git config hook; `copy` deletes the marker and the stamped copy, or replaces the copy with a stub that exits 0 (`stubbed`) while a reported job, line or config hook still runs it, deleting the stub once that wiring is gone; it replaces an edited copy only with `--force` (`refused`). `config-hook` deletes a retired copy in its own directory, keeps an edited one until `--force`, and does so even once the plugin has no config-hook entry left. When `carriedBy` names the current entry on the same event that now runs the retired check, `verify` and `plan` say so, including when that entry is not installed or is declined. A decline of a retired entry does not carry to a current one.

## [6.0.1] - 2026-12-02

### Fixed

- The git hooks' binary-content test reads blobs in binary mode (`awk -v BINMODE=rw`), so a commit or push of a file with CRLF line endings, such as one marked `-text`, goes through on Git for Windows. Before, that build's gawk dropped the CR before each LF, the byte offsets fell short, and the hook blocked the commit or push.

## [6.0.0] - 2026-12-01

### Removed

- **Breaking:** the hook library's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now skip the event. Wire a sink by its path instead.

## [5.6.12] - 2026-12-01

### Fixed

- `block-pr-poller` blocks a `gh event listen` on a pull request whose `--event` list is not the full set the PR monitor uses (review submitted, state changed, head changed, merge conflict, check suite status changed). A smaller set sleeps through a check finishing, a hold label clearing or a new push. Both of its reasons now print that full command.

## [5.6.11] - 2026-11-30

### Changed

- The merge guard reads `merge.verify-approval-lift` by the hold-switch rule CI uses: only true is on and only false is off, and YAML's `True` and `TRUE` read as true.

## [5.6.10] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [5.6.9] - 2026-11-30

### Fixed

- The merge guard holds on the tracker binding's `config.merge_hold_labels` (read from the default branch's `docs/conventions/work-items.yaml`) as on the built-in hold labels; a binding that does not read leaves the merge unchecked.

## [5.6.8] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [5.6.7] - 2026-11-30

### Fixed

- The generated options table puts bare placeholders such as `<path>` in code spans and escapes `$`, so they show when the README renders instead of being read as raw HTML or math.

## [5.6.6] - 2026-11-30

### Changed

- The merge guard no longer lets a trusted person's approval of the head lift a pr-verify FAIL unless the repository's `docs/conventions/pr-pipeline.yaml` sets `merge.verify-approval-lift: true`. While it is off, the refusal names the approval that would have lifted the FAIL.

## [5.6.5] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

- `block-pr-poller`'s reason now says `/source-control:pull-request monitor` waits on one fixed event set and, without that skill, to pass the same `--event` list on every `gh event listen` wait, since each different event set opens another subscription and each account has a limited number.

## [5.6.4] - 2026-11-29

### Changed

- The `pre-commit-content` and `pre-push-content` scans read every staged or pushed file with one `git cat-file --batch` and filter the added lines in one `awk` run. A scan used to start `git` and `awk` once per file. The number of processes a scan starts no longer grows with the number of files, and its findings are the same. On bash older than 4.1, such as the bash 3.2 macOS ships, the scan reads each file on its own and reports the same findings.

## [5.6.3] - 2026-11-29

### Changed

- The merge guard reads a pull request whose only failure is CI Status's pr-verify hold for this head (its annotations), plus a `pr-verify` commit status, as waiting on pr-verify's verdict: a judged author's head with no pass refuses with `no-verify-pass` or `verify-fail` instead of `not-ready` with "fix failing checks". Any other CI Status failure, or a hold line for another head or pull request, still reads `not-ready`. Once pr-verify has passed the head, or a trusted approval lifts its FAIL, it refuses with `no-verify-pass` until CI Status re-runs on that, and past the 30-minute wait reads `not-ready` with CI Status as the failing check. A pr-verify read that fails on that path reads `not-ready` too, never `UNCHECKED`, so the guard fails closed there. The `plugins/guardrails/README.md` merge-guard row describes this.

## [5.6.2] - 2026-11-29

### Fixed

- `block-root-delete-target` now refuses an `eval` whose quoted operand holds a command substitution, such as `eval "$(…)"`, `` eval "`…`" `` or `eval '$(…)'`, whatever the substitution prints. Before, `eval "$(cat <<'EOF' … EOF)"` and `eval "$(echo 'rm -rf /')"` ran a root delete unchecked. The guard does not read the substitution's output, so an `eval` of an ordinary delete printed this way, such as `eval "$(echo 'rm -rf ./build')"`, is refused too: run the command directly instead. The unquoted `eval $(…)` form is not covered ([#19918](https://github.com/melodic-software/claude-code-plugins/issues/19918)).

## [5.6.1] - 2026-11-29

### Fixed

- `block-foreground-wait` no longer refuses a Monitor command that waits with an `until` loop. On PreToolUse it moved from the `Bash|PowerShell` row to its own `Bash|Monitor` row, which hands it the Monitor call itself rather than a Bash copy of it ([Match Monitor commands](https://code.claude.com/docs/en/hooks#match-monitor-commands)), so a Monitor call passes and a foreground Bash `until` or `--watch` without `run_in_background` is still refused. Injected skill commands still run it. Both refusals now say to set `run_in_background` to true or run the command with Monitor.

## [5.6.0] - 2026-11-29

### Added

- `subagent-shell-context`, a `SubagentStart` hook that gives each subagent one line of context: run shell commands one per call with absolute paths and no `cd` prefix (`git -C <dir>`), the rule `block-cd-prefix` enforces. Subagents whose briefs a plugin or built-in agent wrote hit that block more often than main sessions. `block_cd_prefix_enabled` turns both off.

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.

## [5.5.9] - 2026-11-28

### Changed

- Overlap `pr-verify` config, trusted-actor, FAIL-index, and PASS artifact reads with checks/reviews/threads, cache commit-pinned standards reads, skip unused standards lookups when author eligibility is already settled, and cut redundant `jq` and option-reader forks in `merge-readiness.sh`.

## [5.5.8] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [5.5.7] - 2026-11-28

### Fixed

- The merge guard now refuses a merge at a head pr-verify failed when no PASS or PASS-NOTES was judged after the FAIL, instead of letting it through after the 30-minute no-verdict wait. An approving review of the head by a person on the trusted-actor list lifts it, as the merge queue does.

## [5.5.6] - 2026-11-28

### Changed

- The shared hook library's physical-path cache answers a lookup in the order its paths were primed from the next slot, and rules out an uncached path with one string match, so a plugins sync read no longer rescans the cache for every catalog entry; results are unchanged.

## [5.5.5] - 2026-11-28

### Changed

- Trimmed `/guardrails:setup` user-invoked frontmatter description (986 -> 136 chars) to a one-line summary without trigger phrasing.

## [5.5.4] - 2026-11-27

### Fixed

- Shared `check-lib.sh` synced where this plugin carries it: `checks_files` leaves out an exact rename (the same blob and mode under a new path), so a pure move is no longer formatted or linted as a changed file. `checks_files --include-exact-renames` keeps the full list for checks whose verdict depends on a file's name or location: the guardrails content scan and reference verify, and the spelling lint. A rename with an edit or a mode change is still listed and judged on its added lines only; a copy, an add and a modify are listed as before.
- The content scan (`content-scan.sh`, end-of-turn mode) and `reference-verify` pass `--include-exact-renames`, so both still judge an exactly renamed file as before.

## [5.5.3] - 2026-11-27

### Changed

- The merge guard reads the reviews, check runs, commit statuses, review threads and pr-verify settings in parallel once the pull request itself is read, so a merge on a ready PR waits about 4.5 s instead of 6.5 s. What it checks and how it reports a failed read are unchanged.

## [5.5.2] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [5.5.1] - 2026-11-26

### Fixed

- **The foreground-wait guard no longer sends an `until` loop to the Monitor tool.** Its refusal said to "watch it with the Monitor tool", but a Monitor command also reaches Bash-matcher hooks as a Bash call, so the guard refused the very call it suggested. The message now points to Bash with `run_in_background` and says Monitor is for a stream of events, not a wait for one condition. Two captured payloads of one Monitor call, the Monitor event and its Bash twin, are test fixtures.

## [5.5.0] - 2026-11-26

### Changed

- The shared `session-attended.env`, `session-attended.sh` and `session-attended.mjs` copies gain a reader for `CLAUDE_CODE_EXECPATH`, which the fleet peer list uses; the attended predicate and guardrails' ask-or-deny behavior do not change.

### Removed

- **`block-body-format-violation` no longer judges a `## Loosened checks` section.** It reads no
  linked issue and refuses no body for a loosened check, so a pull request with
  `No related issue: <reason>` and a reasoned section opens. Review and pr-verify judge the
  section by the review plugin's loosened-check rule. The hook's section, opener and issue-format
  checks are unchanged ([#19312](https://github.com/melodic-software/claude-code-plugins/issues/19312)).

## [5.4.1] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [5.4.0] - 2026-11-26

### Changed

- The ask-or-deny choice in block-dangerous-git, block-root-delete-target and settings-write-ask reads attendance from one predicate shared with session-flow (`hooks/session-attended.sh`, `hooks/session-attended.mjs`, the variables named in `hooks/session-attended.env`). A session is attended when `CLAUDE_CODE_SESSION_ATTENDED` is `1` and `CLAUDE_CODE_ENTRYPOINT` is not an Agent SDK value, so a session started through the Agent SDK now gets a deny where it got an ask. A missing or unreadable predicate copy denies. `GUARDRAILS_SESSION_UNWATCHED=1` still turns an ask into a deny after the predicate.

## [5.3.0] - 2026-11-26

### Added

- The Bash and PowerShell guards now also check each command a skill injects as it loads
  (`` !`...` `` and ` ```! ` blocks), through a `PreSkillShellCommand` hook entry that runs the
  same guards, arguments, timeout and `onFailure: "block"` as the `PreToolUse` `Bash|PowerShell`
  entry. A command a guard refuses on a tool call is not run while the skill loads, and the skill
  loads without its output. The entry requires Claude Code 2.1.332 or later; an earlier version
  runs injected commands without calling it.

### Changed

- The guard dispatcher no longer reads `hook_event_name` from the payload. Its telemetry and
  abort-notice event label is always `PreToolUse`, the reply shape the hooks reference asks of a
  script shared with `PreSkillShellCommand`, and no guard's verdict depends on which event fired.

## [5.2.3] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

- `git-hooks/reference-verify.sh` starts `hooks/run-guards.sh` once per range instead of once per changed file ([#18577](https://github.com/melodic-software/claude-code-plugins/issues/18577)). It uses the new `run-guards.sh --batch <dir>` mode, which loads `hook-utils.sh` once, then sources `run-guards.sh` again in a forked subshell for each file's payload and runs the three verifiers there. Findings still name `<path>:<line>`, and a verifier failure on one file still reports that file unchecked and fails the check. The edit-time hook rows do not pass `--batch` and run as before.

## [5.2.2] - 2026-11-25

### Fixed

- The merge guard's README entry says to post a reply or comment that quotes a merge command in backticks with `--body-file <file>` or `-F body=@<file>`, since the guard refuses that text on the command line and does not read a body file.

## [5.2.1] - 2026-11-25

### Fixed

- The merge guard reads every page of a pull request's reviews, check runs and commit statuses (and of the changed files, branch rules, annotations and pr-verify artifacts it reads), not only the first 100 ([#18954](https://github.com/melodic-software/claude-code-plugins/issues/18954)). A change request in a later review, or a failed or pending check past the first 100, now blocks the merge. A list longer than 20 pages lets the merge run with the "will run unchecked" notice, as the review-thread read already did past 2,000 threads.

## [5.2.0] - 2026-11-25

### Added

- `block-pr-poller` denies a Monitor command, or a background Bash command, that loops, sleeps and polls a pull request (`gh pr view`, `gh pr checks`, `gh pr status`, or `gh api` on its pulls, check runs, statuses, artifacts or comments). The reason names `/source-control:pull-request monitor` and `gh event listen` on the pull request. The monitor skill's `monitor-poll.sh` passes. Kill switch: `block_pr_poller_enabled`.

## [5.1.1] - 2026-11-25

### Changed

- The merge guard's pr-verify run check now lives in `hooks/pr-verify-run.jq`, shared with the source-control PR monitor; it counts the same runs as before.

## [5.1.0] - 2026-11-24

### Added

- `block-body-format-violation` refuses a pull request body (`gh pr create`, `gh pr edit` with a body, or a GitHub MCP pull request create or update) whose Loosened checks section is not empty unless an issue it links (by a closing keyword, or with none, by its one first-column `Refs:` issue) has a body holding the owner-decision record line link and the owner's words after the verbatim marker in double quotes. The heading, the record pattern and the marker come from the repository's three Loosened checks keys; a repository that sets none is not judged. It reads at most three linked issues with `gh api`, and an unreadable issue, or a linked issue past the third, passes with a warning.

## [5.0.0] - 2026-11-24

### Added

- `block-body-format-violation` now refuses a `gh issue create`, or a GitHub MCP `create_issue` or `issue_write` create, whose body completes no issue kind the target repository declares in `issue_body_required_sections`: a required `##` or `###` heading missing, empty, or answered `_No response_`. It names the closest kind and each heading to add. A repository that declares no issue format is not judged; `issue_body_format_gate: false` turns the check off.

### Changed

- The merge guard is now `hooks/merge-guard.sh`, switched by `merge_guard_enabled` beside `merge_guard_ignored_checks`.
- What makes a pull request ready to merge is decided in one script, `hooks/merge-readiness.sh`, a copy of the same script the source-control pull-request skill runs before it merges. A refusal now points at `/source-control:pull-request merge`.
- Every page of review threads is read: an unresolved thread past the first 100 blocks, where the guard used to let the merge run unchecked.
- A pull request pr-verify judges and has not judged is no longer held for good: 30 minutes after the head's last check finished, with no check still running, the merge runs with a notice that no verdict was read.

### Removed

- The `block_unresolved_pr_merge_enabled` setting is gone ([#18822](https://github.com/melodic-software/claude-code-plugins/issues/18822)). A saved value there is no longer read, so a saved `false` turns the guard back on; set `merge_guard_enabled` instead.

## [4.4.0] - 2026-11-24

### Added

- New guard `block-body-format-violation`: refuses a `gh pr create`, a `gh pr edit` with a body, or a GitHub MCP pull request create or update whose body breaks the format the target repository declares in `docs/conventions/source-control.yaml` (`pr_body_required_sections`, and the opener line where `linkage_gate_uses_pattern` matches a workflow), naming each missing or empty section and the line to add. A repository that declares neither key is not judged. Switches: `block_body_format_violation_enabled` (userConfig) and `pr_body_format_gate: false` in the repository's team file or git-ignored personal override.

### Fixed

- Shared `check-lib.sh` synced where this plugin carries it: `checks_changed_lines` and `checks_added_ranges` take an opt-in `--skip-reindent`, which leaves out an added line equal, leading and trailing whitespace aside, to a line the same file's diff removes (a reindent, or a move within the file). Without it, every added line still counts.
- The pre-commit and pre-push content scans judge machine-specific paths with `--skip-reindent`, so a reindented line holding a pre-existing path passes, and still block one the change adds. Secret patterns, and every other guardrails check, still judge every added line, so a reindented line holding a secret blocks.

## [4.3.0] - 2026-11-24

### Added

- `block-unresolved-pr-merge` takes the trusted-actor list it judges pr-verify's scope with from the `<owner>/<repo>` that `standards_repository` names (`components/trusted-actors/trusted-actors.json`, at its `main` branch tip, read once by the full ref `refs/heads/main` so a tag named `main` cannot stand in) when the base branch's `docs/conventions/source-control.yaml` sets `trusted_actors_source: standards`. Without that key, or with `repository`, it reads the repository's copy as before; any other value, `standards` with no valid `standards_repository`, or a standards read that fails, lets the merge run unchecked with a warning, as other failed reads do.

## [4.2.1] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [4.2.0] - 2026-11-24

### Added

- `retirements.yaml` records `guardrails-r005` to `guardrails-r024` cover what the `reference-verify` git-hook entry, removed in 4.0.0, installed: the `pre-push.d/guardrails.reference-verify` marker, the `guardrails/reference-verify.sh` copy and the eight assets beside it (`run-guards.sh`, `abort-boundary.sh`, `hook-utils.sh`, `cli-flag-verify.sh`, `skill-reference-verify.sh`, `stale-path-verify.sh`, `verify-cli-flag.sh`, `cli-flag-cache.sh`). `r005` to `r014` cover `.git/hooks/`, found from a linked worktree too; `r015` to `r024` cover a shared `.githooks/`. `/guardrails:setup check` reports each copy, and `apply` removes each one you confirm. A file at one of these paths whose content does not match the record, such as your own, is left alone.

### Changed

- `stale-path-verify` checks cited paths against its deleted-paths cache with one `awk` call

  Each run used to load every path in the cache into a bash array. Now the guard first collects
  the cited paths that are missing from the working tree. One `awk` call then checks the cache's
  shape (the HEAD sha, `ok`, the `end <count>` sentinel, and no second sentinel) and prints the
  cited paths the cache lists. A cache that fails the shape check is rebuilt from history, as
  before.

- The `reference-verify` removal steps in `/guardrails:setup` and the README now list all eight assets and cover only what the records do not: a lefthook job, a husky line, and a copy under `.githooks/local/` or another `core.hooksPath`.

## [4.1.0] - 2026-11-23

### Added

- `block-unresolved-pr-merge` now refuses a merge, auto-merge or merge-queue request of a pull request that pr-verify judges until a PASS or PASS-NOTES verdict exists at the PR's head commit. It reads the verdict the way `/source-control:pull-request merge` does, with the same artifact names. A repository without `.github/workflows/pr-verify.yml` on its base branch, a fork or non-default-base PR, a dependency-manager bot's PR, and an author `merge.verify-authors` does not cover are never held. A failed read fails open with a notice.
- `block-unresolved-pr-merge` now refuses removing the `pr-verify-failed` label through `gh pr edit` or `gh issue edit --remove-label`, a REST `DELETE issues/{n}/labels/pr-verify-failed`, or a GraphQL `removeLabelsFromLabelable` whose label ids name it. Only a PASS verdict at a newer head clears that label.
- Both new checks follow `block_unresolved_pr_merge_enabled`.

## [4.0.0] - 2026-11-22

### Added

- `git-hooks/reference-verify.sh --base <ref>` checks every commit from HEAD's merge-base with `<ref>`, pushed ones included. The pre-PR check and CI run it this way.

### Changed

- The shared copies (`reference/ecosystem-resolution.md`, and the git-hook library where this plugin carries it) name `docs/conventions/ecosystems/<ecosystem>.yaml` as the home of a repository's ecosystem records, with the legacy `.claude/ecosystems/` still read for a record absent there.

- A cli-flag finding names `git config checks.guardrails.reference-verify.declined true` as the way to stop the check in a clone.

### Removed

- The `reference-verify` git-hook entry. At about 10 s on a 44-file change it is over the check-placement convention's 3 s push budget, so `/source-control:pull-request` runs `git-hooks/reference-verify.sh` in its pre-PR check instead. `pre-push-content` is the one pre-push entry left. A lefthook remote stops running it on its next fetch; a local or shared copy an earlier `apply install-git-hooks` installed keeps running until you remove it: delete the `pre-push.d/guardrails.reference-verify` marker and the `guardrails/reference-verify.sh` copy under `git rev-parse --git-path hooks`, a `guardrails-reference-verify` job in `lefthook.yml` or `lefthook-local.yml`, a `.husky/pre-push` line that runs `reference-verify.sh`, and `.githooks/guardrails/reference-verify.sh` (the README's "Git hooks" section lists the same).

## [3.12.4] - 2026-11-22

### Changed

- Shared `resolve-convention-pattern.sh` synced where this plugin carries it: only a comment changed, naming source-control's drafting layers after their move ([#18000](https://github.com/melodic-software/claude-code-plugins/issues/18000)); enforcement behavior is unchanged.

## [3.12.3] - 2026-11-21

### Changed

- `settings-write-ask` now returns `deny` instead of `ask` when nobody can answer a prompt:
  `CLAUDE_CODE_SESSION_ATTENDED` is not `1` (as in `claude -p` and `claude --bg`), or
  `GUARDRAILS_SESSION_UNWATCHED` is `1`. This is the same test the blocking guards use, so an
  unattended lane never waits on this hook's prompt.

## [3.12.2] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [3.12.1] - 2026-11-21

### Changed

- **The vendored git-hook installer renders a format and lint pair as one piped lefthook group.** `lib/git-hooks/install.mjs` now returns a plugin's pre-commit `format` and `lint` entries as one `lefthook-config` decision, carrying `entries`, so lint runs after format even under `parallel: true`. This plugin's own entries render as before ([#16911](https://github.com/melodic-software/claude-code-plugins/issues/16911)).

## [3.12.0] - 2026-11-20

### Changed

- `block-lane-pr-disable-auto` reads the lanes App login from the new `block_lane_pr_disable_auto_app` option instead of naming one publisher's App. Unset, the default, the guard blocks a disable on any pull request a GitHub App opened (`app/<slug>` or `<slug>[bot]`), since it cannot tell which App is the lanes App; a pull request a person opened passes, and one whose author cannot be read stays blocked.

## [3.11.0] - 2026-11-20

### Changed

- The git-hooks remote plan names the git URL of the marketplace the plugin was installed from (its GitHub or git source), so a fork's install fetches the fork; the publisher URL in `entries.json` stays the default when the marketplace has no such source.

## [3.10.6] - 2026-11-19

### Changed

- `block-noncanonical-commit.sh`'s header names the configure command as `/plugin configure guardrails@<marketplace>`, not one publisher's marketplace.

## [3.10.5] - 2026-11-19

### Changed

- The shared `hook-utils.sh`: `hook::git_untrusted_env` prints one stderr line when `GIT_CONFIG_COUNT` is not a number. This plugin's hooks do not call it.

## [3.10.4] - 2026-11-18

### Security

- `hpp::resolve_scan_root`, which `hardcoded-path-check` and `block-github-post-content` run against the project directory, passes the overrides `hook::git_untrusted` uses to its `git rev-parse`, so the repository's `core.fsmonitor`, git hooks and pager stay off there too.

## [3.10.3] - 2026-11-18

### Security

- The convention resolver (`resolve-convention-pattern.sh`, run by `block-convention-violation`) and `stale-path-verify` no longer start the `core.fsmonitor` command a repository's own config names: their `git ls-files` and `git check-ignore` calls pass `--no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null`. The other git calls guardrails hooks make (`rev-parse`, `show`, `config`, `branch`, `log`) take the same overrides, through `hook::git_untrusted` where the hook loads `hook-utils.sh`.

## [3.10.2] - 2026-11-18

### Security

- The git ignore checks in secret-pattern-detection (`secret_pattern_detection_skip_gitignored`),
  hardcoded-path-check and the shared hook::file_is_gitignored run git with core.fsmonitor and
  core.hooksPath turned off on the command line, through the new hook::git_untrusted helper, so a
  repository whose config names a command cannot make it run.

## [3.10.1] - 2026-11-18

### Fixed

- The README intro and the manifest description now both count 22 toggleable guards, the guards
  with their own `userConfig` switch; the README said twenty and the manifest 25.

## [3.10.0] - 2026-11-18

### Added

- `apply install-git-hooks scope=shared` now commits a lefthook `remotes:` entry naming the
  marketplace's root `lefthook-remote.yml`, which carries every plugin's git hooks; a consumer
  whose entry names this plugin's own config still verifies `ok`.
- A failing remote job now prints the per-clone `lefthook-local.yml` skip for that job, except the
  secret and machine-path content scans, which still never suggest skipping them.
- A remote plan naming the root `lefthook-remote.yml` lists the plugins it turns on and reports
  a missing tool, decline or migration for each of their entries, and `verify` prints a
  `tool` line for each of their entries whose tool is missing.

## [3.9.0] - 2026-11-18

### Added

- Opt-in guard, off by default: `block-main-checkout-edit` denies a Write, Edit or NotebookEdit to a file that is not git-ignored in a repository's main checkout while it is on the remote default branch (`origin/HEAD`). The reason gives the steps to make the edit in a worktree. Linked worktrees, other branches, a detached HEAD, git-ignored paths, paths outside a repository and repositories with no `origin/HEAD` pass. Writes made by shell commands are not seen. To turn it on, set `block_main_checkout_edit_enabled` to `true` (README, "How to set these").

## [3.8.1] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [3.8.0] - 2026-11-17

### Added

- The git-hook installer reads two new `entries.json` fields. `earlierEntries` (`[{"from": <old entry>, "to": [<entries>]}]`) reports what an install of a split or renamed entry left as superseded drift, and carries a decline of the old entry to every entry it became. `resolved: true` on an entry takes its tools from the entry script's `--resolve` rows, which run nothing, so a missing-tool decision names only an adapter tool the repository's own config opts in to. A top-level `ecosystems` list names the ecosystem records the plugin's setup reports.

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [3.7.0] - 2026-11-16

### Added

- `setup check inspect` lists what runs at each git hook stage in the repository, under whichever hook manager it uses (plain hooks, husky, Husky.Net, lefthook, git config hooks, or a hook no manager owns), and times this plugin's own entries that change no files, from installed copies that still match what the plugin ships, on the staged set, a message file or the branch against its upstream. Every other hook, an edited, forged or older copy, and a git config hook the repository disables is listed as not run, with the reason; a script path outside the work tree and the hooks directory is never followed. The installer's new `inspect` action is read-only.
- The git-hook installer detects Husky.Net (`.husky/task-runner.json`) as husky with `variant: "husky.net"`, so it installs as husky does, and `inspect` lists the Husky.Net tasks a `husky run --group` or `--name` line selects.
- Setup's `husky-config` decision says how to create a new `.husky/<event>` under Husky.Net: with `#!/bin/sh`, executable and staged at mode 100755, since git runs that file directly there and skips one that is not executable.

## [3.6.0] - 2026-11-16

### Added

- **`settings-write-ask`, from context-budget.** A PreToolUse checkpoint on Write, Edit and NotebookEdit that asks before a file-editing tool writes a settings file Claude Code reads. Its decisions are unchanged; the reason now opens with `guardrails:`. Option `settings_write_ask_enabled` (on by default). The README's "Settings-write ask" section carries its limits and the #3864 decision.
- **`connected-page-gate`, from review.** A PreToolUse guard on the Artifact tool that denies publishing an HTML page whose content security policy names a loopback `connect-src`. Its decisions are unchanged; the reason now opens with `guardrails:`. Option `connected_page_guard_enabled` (on by default).
- Anyone who had set either option under context-budget or review sets it again under guardrails: the old values do not carry over.

## [3.5.1] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [3.5.0] - 2026-11-16

### Added

- New guard `block-lane-pr-disable-auto` on the Bash tool blocks `gh pr merge <n> -R <owner>/<repo> --disable-auto`, and the `disablePullRequestAutoMerge` mutation through `gh api graphql`, on a pull request the lanes App (`melodic-automation-lanes[bot]`) opened (#16484). A session runs under the owner's login, so the pr-merge lane read such a disable as the owner's veto and never armed the pull request again (#14799, #16372). The block says to hold the pull request with the `do-not-merge` label, which the lane disarms on and re-arms after by itself. A target the guard cannot read literally (a shell variable, `$(...)`, backticks, no PR number) is blocked; a pull request by any other author passes. Turn it off with `block_lane_pr_disable_auto_enabled`, on by default.

## [3.4.9] - 2026-11-15

### Fixed

- The `reference-verify` pre-push entry no longer judges lines that a merged branch brings in when one of the remote's tracking refs already holds them, for any branch. Before, it skipped such lines only for a merge of the default branch, so a push that merged a long-lived integration branch ran the verifiers on every file that branch changed. That could take minutes, long enough for the remote to drop the idle ssh connection. The entry now uses the same rule as `pre-push-content`, and the README row also names the `Connection to <host> closed by remote host.` failure.

## [3.4.8] - 2026-11-15

### Changed

- The plugin description counts 18 guards, the two advisory guards' option descriptions say only that they are off by default and how to turn them on, and the README states where the reference verifiers run and how hook budgets are set.
- The root-delete guard's block messages name the real cause of an unfollowable `cd` and say where a literal path goes for robocopy and .NET delete calls; the setup skill says which actions ask questions.

## [3.4.7] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

### Fixed

- `block-github-post-content` blocks again a `gh pr|issue` `--attach` operand under the Bash tool whose alt text holds a home path after a character the path patterns do not take as a left boundary (a second `#`, `,`, `;`, `|`, `<`, `-` or a letter). An alt text holding `/` or `\` is now judged with the whole operand, so such an alt text beside a home-directory source blocks, failing closed; an alt text without one is still judged with the base name only.

## [3.4.6] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [3.4.5] - 2026-11-14

### Fixed

- Shared `check-lib.sh` synced where this plugin carries it: the changed-line ranges no longer read an added line starting `++ b/` as a file header, so the hunks after it stay with their real file and the pre-push content scan still judges them.
- `reference-verify.sh` reads the lines a copied file adds with the same hunk parse, so an added `++ b/` line in a copy no longer moves the later hunks to another path.

## [3.4.4] - 2026-11-14

### Fixed

- The `pre-commit-content` and `pre-push-content` git hooks now scan a regular file that a commit turns from a symlink or a submodule, on its whole content (in a merge, on the lines the merge adds). Before, the scans skipped this type change, so a secret or machine path added that way passed. A regular file turned into a symlink is still not scanned as content.

## [3.4.3] - 2026-11-14

### Changed

- Shared `check-lib.sh` synced where this plugin carries it: it gains `checks_restage`, which no guardrails hook calls.

## [3.4.2] - 2026-11-14

### Fixed

- The pre-commit and pre-push checks now test the changed files for binary content with a fixed number of processes instead of three per file. Each check reads the index, or each pushed tip, through one listing and one `git cat-file --batch`, and reads work tree files with no extra process. On Windows, a commit that staged a few hundred files spent minutes starting git once per file. A file still counts as binary only when its first 8,000 bytes hold a NUL byte, whatever its attributes say. Installed hooks report drift until reinstalled.

## [3.4.1] - 2026-11-14

### Changed

- The shared check library reads the merge heads once per run. No behavior change for these hooks: the pre-commit content scan does not list files through the library's file list. Installed hooks report drift until reinstalled.

### Fixed

- `block-root-delete-target` no longer refuses a python or node program fed on a quoted heredoc (`python3 - <<'EOF'`, `node - <<'EOF'`) because a backtick or `$(` span in its strings holds a word like "form" and a paren. Such a span is still read when it holds a `$`, a glob, brace, pipe or redirection character, a backslash other than `\n`, `\t` or `\r`, or a deleter, shell or eval word at the start of a word, also after the shell joins quoted pieces (`r""m`); any other heredoc shape is scanned as before.

## [3.4.0] - 2026-11-14

### Added

- **A repository or user can choose which guards deny the call when they crash ([#15992](https://github.com/melodic-software/claude-code-plugins/issues/15992)).** The new `deny_on_crash` option (comma-separated guard names, empty by default), or a `deny_on_crash` list in a repository's `docs/conventions/guardrails.yaml` at its local `origin/HEAD`, names `PreToolUse` guards whose crash denies the tool call. Such a guard exits as a block, and its "guard did not run" notice says the call was denied and how to take the guard off the list. A guard neither layer names still allows the call with the notice, as before. An unknown name, `all` and `*` included, is ignored and reported in the crash notice. The setting is read only when a guard crashes, so a call that does not crash starts no extra process.

### Fixed

- When `block-root-delete-target` cannot parse a substitution or here-doc body, or a program a shell reads, that it lifted out of the command, its refusal now names the guard, says that shfmt's `line:col` counts from the start of that body rather than the command, and shows the body's first 60 characters. The shared command reader's own second readings (a backtick's unescaped text, a joined here-doc body) name themselves the same way. A refusal of the command itself reads as before.

## [3.3.3] - 2026-11-14

### Changed

- **pre-commit-content finds the files a merge takes unchanged from another parent with one git diff per parent, instead of one git process per file.**

### Fixed

- **pre-push-content no longer takes minutes on a pushed merge whose diff against a parent touches many files ([#15980](https://github.com/melodic-software/claude-code-plugins/issues/15980)).** It ran git several times for every file in each parent's diff, and the remote could close the connection and fail the push while the hook ran. It now reads only the files the merge changes against every parent, one git process each, plus a fixed number of diffs per parent. A non-merge commit's files cost one git process each instead of three. A file holding a NUL byte is still judged whole for secrets.
- **pre-push-content now judges the lines a merge adds in a file that a parent other than the first holds as a symlink or a submodule.** Those lines were dropped before they were judged.
- **pre-commit-content and pre-push-content now judge a merged file whose bytes equal another parent's but whose mode differs.** Such a file was skipped as taken whole from that parent. A regular file that a merge makes from another parent's symlink, holding the link's target text, is now judged like any other file the merge changes. A file judged whole (one holding a NUL byte, or whose name holds a quote, a backslash or a control character) is now judged when only its mode differs from that parent's.

## [3.3.2] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [3.3.1] - 2026-11-14

### Fixed

- **block-github-post-content no longer blocks a `gh pr|issue` `--attach` file run through the Bash tool for the directory it sits in ([#15979](https://github.com/melodic-software/claude-code-plugins/issues/15979)).** gh uploads the file and posts only its alt text or base name, so under the Bash tool a home path or the project root in the operand's directory is no longer judged. The alt text, the base name, and every other word are still judged, and a secret anywhere in the operand still blocks. A home path right after the `#` (`--attach './x.png#<home path>'`) now blocks too. An operand the shell could expand, one after a dash flag without `=`, and a joined `--attach=<path>` after a word the shell could expand are still judged whole, since a flag left right before the joined word would post it. Under the PowerShell tool every `--attach` operand is still judged whole, because PowerShell's argument passing to native commands can change what gh receives.

## [3.3.0] - 2026-11-13

### Added

- **block-dangerous-git can allow only a lease pinned to a full commit id ([#15940](https://github.com/melodic-software/claude-code-plugins/issues/15940)).** The new `block_dangerous_git_unpinned_lease` option (`allow` by default, `block`), or `unpinned_lease: block` in a repository's `docs/conventions/guardrails.yaml` at its local `origin/HEAD`, blocks a lease that pins no full commit id: `--force-with-lease` with `--force-if-includes`, or the empty expect `--force-with-lease=<ref>:`. Either layer set to `block` blocks it. The default is unchanged, since git documents both forms as safe. Every force-push block message now names only `--force-with-lease=<ref>:<full-sha>`, the form that passes under both values.

## [3.2.0] - 2026-11-13

### Added

- `block-foreground-wait` denies a foreground Bash call that waits with an `until` loop or a `--watch` flag. The reason says to set `run_in_background` to true or watch the command with the Monitor tool. A call whose `run_in_background` is true passes, as do the words in quotes, comments and heredoc bodies. A `--watch` after `--` is matched only for a script runner, which passes it to the script (`npm test -- --watch`); `block_foreground_wait_script_runners` lists the runners, by default `npm,pnpm,yarn,bun,npx`. Kill switch: `block_foreground_wait_enabled`, on by default.

## [3.1.5] - 2026-11-13

### Changed

- The comments in `secret-pattern-detection.sh`, its test suite, `flag-commit-pr-skill-bypass.sh` and `lib/powershell/ps-command.sh` no longer describe the removed `block-hook-bypass` guard as present: the temp-tree decline states its own rules. Comment-only change; no runtime behavior changes.

## [3.1.4] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.16.1] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [3.1.3] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [3.1.2] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.18.0] now name the context-usage plugin by its current name.

## [3.1.1] - 2026-11-12

### Changed

- Corrected in place: the released entries [0.41.1], [0.32.5], [0.18.3] now name the spell-check plugin `spelling`, its current name.

- References to the spell-check plugin use its new name, `spelling`.

## [3.1.0] - 2026-11-12

### Added

- A plugin can declare its former names as `earlierNames` in `git-hooks/entries.json`, and the git-hook installer then finds what an install under one of those names left: copies, `<event>.d/` markers, lefthook jobs, config-hook copies and keys, and decline keys. `verify` reports them as `superseded` drift, a decline under the earlier name still counts as declined, and `plan` returns them as a `superseded` decision that `apply install-git-hooks` removes on the user's yes, carrying this clone's resolved decline or opt-in to this plugin's key in its local config. A decline line under the earlier name in a system or global config file is reported with the command to remove it, never edited, since other clones may rely on it.

## [3.0.32] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [3.0.31] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [3.0.30] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [3.0.29] - 2026-11-12

### Changed

- The `merge_guard_ignored_checks` default is `github-actions:Merge,github-actions:merge`: the
  pr-merge job's check is now `Merge`, and `merge` on a head tested before the rename.

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [3.0.28] - 2026-11-12

### Changed

- `block-unresolved-pr-merge` reads the gate's check run as `CI Status`, else `ci-status` on a head
  tested before the rename, and treats the `ci-status` alias of a superseded `CI Status` in the
  same Actions run as superseded with it.

## [3.0.27] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [3.0.26] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [3.0.25] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The setup skill's pre-computed context keeps its fallback for a row showing the `disableSkillShellExecution` placeholder and adds a pointer record to the skills docs' "Inject dynamic context" section, where that placeholder text is documented.
- Eval cases that graded the removed reconfiguration wording now grade the decisions: the native configure route, the option key and value, a pointer at the convention, no uninstall, and the fresh-session recheck.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [3.0.24] - 2026-11-11

### Fixed

- The `setup` skill's git-hook decisions reference no longer restates when husky sets `core.hooksPath`; the `husky-install` row keeps its action: tell the user to run the project's install.
- The `setup` skill's git-hook decisions reference keeps its lefthook `use_stdin` and remote `source_dir` actions but drops the restated lefthook behavior and error string, pointing at lefthook's `use_stdin` and `remotes` docs instead. On lefthook 2.2.2 both pre-push jobs receive the pushed refs, with `parallel` off and on. The row still tells the user, on any other lefthook version, whatever `parallel` is set to, that `pre-push-content` may not receive the refs and could pass a push it never checked.
- The lefthook remote test now checks that the second pre-push job (`pre-push-content`) also blocks from the refs on stdin, and the `lefthook-remote.yml` comment says so instead of tying stdin to the jobs running in turn.
- `setup check` no longer downgrades a tool a git-hook entry needs (`jq` for `reference-verify`) to INFO while every guard is off and that entry is installed: the entries run at commit or push outside Claude Code and read no toggle.

## [3.0.23] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [3.0.22] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [3.0.21] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [3.0.20] - 2026-11-11

### Changed

- The setup skill points at the permissions sections for what `Read` deny rules cover and how their patterns match, and the config-hook reference points at git's conditional includes for worktree matching and names all three entries that keep the local and shared scopes. No behavior change.

## [3.0.19] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [3.0.18] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [3.0.17] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [3.0.16] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [3.0.15] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [3.0.14] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [3.0.13] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [3.0.12] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [3.0.11] - 2026-11-09

### Fixed

- The pre-push content check and the reference check no longer refuse a push when the working tree holds a file named like a pushed commit SHA: their `git rev-list` and `git diff` calls now separate revisions from paths with `--`.

## [3.0.10] - 2026-11-09

### Fixed

- The descriptor-leak check in the root-delete guard's resolver test compares the descriptor set of a subshell it owns, so a descriptor another case still has open in the test shell no longer fails it, and a descriptor `rdt_bounded_to` leaves in (or takes from) its caller still does.

## [3.0.9] - 2026-11-09

### Fixed

- `/guardrails:setup check` now reports a `shfmt` row and fails it when the shfmt the Bash guards
  read commands through is missing or older than the floor in `prerequisites.json`, naming the
  version found, the floor and the upgrade. An older shfmt can read some commands differently and
  let them through.

## [3.0.8] - 2026-11-09

### Fixed

- `cli-flag-verify` no longer reports az global arguments such as `--only-show-errors` as unknown flags. `az --help` lists none of them, so a flag missing from the resolved help is also looked up in `az version --help`, which carries az's Global Arguments.

## [3.0.7] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [3.0.6] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [3.0.5] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [3.0.4] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

- Simplified the vendored git-hook check library and installer. They behave the same, but a git-hook copy you already installed shows as stale until setup refreshes it, because the copy's stamp covers the library's text.

- Simplified the internals of the hook launcher; its behavior is unchanged.

## [3.0.3] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** The builtin JSON field readers share one key-depth check, and three helpers drop redundant steps.

## [3.0.2] - 2026-11-09

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it (#14227): `HOOK_TELEMETRY_SINK=@harness-ops` sends this plugin's hook telemetry to the harness-ops reference sink, and any other value starting with `@` is reserved and skipped. No other change to this plugin.

## [3.0.1] - 2026-11-08

### Changed

- Shared `check-retirements.sh` synced where this plugin carries it ([#14251](https://github.com/melodic-software/claude-code-plugins/issues/14251)): it accepts a `block` record kind, which cleans one YAML key and its indented value instead of the whole file. No other change to this plugin.

## [3.0.0] - 2026-11-08

### Changed

- The setup action that writes the credential-file `Read()` deny rules is now `apply read-deny`, in line with the other setup writes that install nothing (`apply identity-domains`). `apply install-read-deny` is no longer an argument; run `apply read-deny` with the same scope, `user` and `remove` arguments.

## [2.1.0] - 2026-11-07

### Added

- **block-unresolved-pr-merge**: a pull request that carries a hold label (`do-not-merge`, `pr-verify-failed` or `security: outside-actor`, matched without case) can no longer be merged, armed for auto-merge or enqueued through any merge path the guard covers. These are the labels the merge queue fails a group on, and the guard refuses as soon as it reads the pull request, so a later read that fails open cannot let the merge through. Sessions had queued pull requests already labeled `pr-verify-failed`, and each one failed its merge group.

## [2.0.3] - 2026-11-06

### Changed

- The shared `exec-bash.mjs` launcher has a `--bps-seed <hook-utils.sh>` flag. On Windows it parses a Bash or PowerShell call's command once with shfmt and jq, run only from absolute PATH entries and never from the working directory, and hands the result to the script, so Git Bash does not fork the processes of that parse. The flag is inert on other platforms, and an inherited result is always dropped (#6634).

## [2.0.2] - 2026-11-06

### Changed

- The Bash and PowerShell guard dispatcher keeps each shfmt parse for the rest of the call, so a command text read again (such as the inner text of `bash -c '...'`, which several guards each re-read) is not parsed again: one shfmt and one jq instead of four of each, and 21 fewer process creations per such call (#6634).

## [2.0.1] - 2026-11-05

### Fixed

- `lib/check-retirements.sh` skips `kind: file` records, and refuses `--clean` of one, when the root is `$HOME` or not inside a git work tree ([#13504](https://github.com/melodic-software/claude-code-plugins/issues/13504)). There a `.claude/<name>.json` path is the live user-global layer, not a retired team file; stderr reports `<id>: skipped: root is not a repository`.

## [2.0.0] - 2026-11-05

### Removed

- `block-convention-violation` and the `commit-msg-convention` git hook no longer read `.claude/source-control.md`: neither its `## subject_pattern` / `## pr_title_pattern` H2 nor its `## convention_source` pointer is enforced. The team pattern comes from `docs/conventions/source-control.yaml`, else from `docs/conventions/source-control/commit-convention.yml`, and each file counts only while git tracks it. A repository that set its pattern only in the markdown file gets no enforcement until it moves the pattern to one of those files. An installed `commit-msg-convention` copy carries its own resolver, so a copy installed before this release keeps reading the markdown file until `/guardrails:setup apply install-git-hooks` refreshes it.
- A `commit-msg-convention` copy installed before 0.61.0 keeps its old resolver, which does not read `docs/conventions/source-control.yaml`. Where the pattern lives only in that file, such a copy enforces nothing until it is refreshed: run `/guardrails:setup apply install-git-hooks`.

## [1.3.5] - 2026-11-05

### Fixed

- the root-delete guard no longer prints a `/proc` "No such file or directory" error when a process exits while it scans the process tree

## [1.3.4] - 2026-11-05

### Changed

- `block-root-delete-target` judges a delete with fewer processes. Every host now bounds `realpath`, `cygpath` and `git` inside the shell, so the 3 `timeout` processes are gone. On Windows Git Bash, a path that has no symlink, short name or network drive on it is resolved in the shell, so an ordinary `rm -rf ./build` starts 1 process (`git`) instead of 8. Every verdict is unchanged.

## [1.3.3] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [1.3.2] - 2026-11-04

### Changed

- The setup skill's eval suite moved from `skills/setup/evals/evals.json` to `evals/<case>/case.yaml` and `prompt.md`: eight `su-*` cases converted from the nine legacy cases, two of which share one case ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). `evals.json` is deleted; the suite cases now cover the four retirement records.

### Fixed

- The setup skill's `check` no longer says a missing `jq` makes every guard fail open: the blocking guards deny every Bash and PowerShell call, as the README says.
- The setup skill's `check` keeps a missing `node` at FAIL when every guard toggle is off, since no guard row starts without it.

## [1.3.1] - 2026-11-04

### Changed

- Shared config-cascade library synced: comments now call the personal layer the personal override (#13187). No behavior or printed text changed.

## [1.3.0] - 2026-11-04

### Added

- In a cloud session (`CLAUDE_CODE_REMOTE=true`), a SessionStart step installs the pinned,
  hash-checked shfmt v3.14.1 into `~/.local/bin` when none resolves. It never blocks the session;
  when the install fails, the reader's refusal message gives the reason.

### Changed

- The shared `hook-utils.sh` reads Bash commands from `shfmt --to-json` (`hook::bash_parse_segments`
  keeps its callback and `HOOK_SEG_*` contract), and the hand-written segmenter is removed. It
  refuses the call when shfmt or jq is missing, fails, runs past 5 seconds, or rejects the text
  (an unclosed here-doc, for one, which bash runs with a warning), and the refusal names which of
  those happened, quoting shfmt's syntax error. It uses a shfmt in `~/.local/bin` when PATH has
  none. The 5-second bound is the `read -t` builtin, so a parse forks the same processes on every
  run and needs no `sleep` or `timeout` command.
- A `git --config-env=<key>=$(…)` whose alias name comes from a substitution is denied: the
  substitution decides which variable's `!` alias git runs, and the guard cannot read it.

### Fixed

- The PowerShell reduction the git guards parse as Bash no longer hands on a statement that opens
  with the `&` call operator or an empty `;` statement (one a blanked statement leaves), which
  bash's grammar has no reading for. The commands each guard sees are unchanged.
- `block-unresolved-pr-merge` parses a PowerShell command with its backtick escapes dropped, since
  PowerShell passes the escaped character on and Bash would read a backtick as a substitution.

## [1.2.0] - 2026-11-03

### Added

- `GUARDRAILS_SESSION_UNWATCHED=1` marks an interactive session that nobody is watching. block-dangerous-git and block-root-delete-target normally ask in an attended session (`CLAUDE_CODE_SESSION_ATTENDED=1`). In a session marked this way they block instead, and the reason names the command for a person to run later, so the session does not wait on a prompt nobody answers. Claude Code tells a hook nothing about whether a person is watching, which is why the session has to declare it. The variable only turns an ask into a block. See the README's "Unwatched sessions" (#12910).

## [1.1.1] - 2026-11-03

### Fixed

`block-root-delete-target` now judges whether a command sets the name behind `rm -rf $S/x` with an allowlist instead of a list of setter shapes. With quotes and backslashes removed, as bash removes them before a builtin reads its words, `S` may appear only as a read (`$S`, `${S...}`), an assignment `S=` or a `for S` at the start of a word, an option letter, or inside a longer word. Any other mention refuses the operand: a setter's operand (`read S`, `export S`, `declare -n S=R`), an option glued to a setter's name (`printf -vS`), a subscript (`S[0]=`, `${S[0]:=...}`, any `${S[`), `${S:=...}`, or a brace (`{S,}`), however it is quoted. A glued option also refuses when the command word is built by expansion (`p${x}rintf -vS`, `$x -vS`), and an option letter counts only as a `-` that opens a word, so `${y:-S}` refuses. Beside a setter builtin, a name built by expansion (`printf -v ${x:-S}`), a nameref flag, or any `$'...'`/`$"..."` word also refuses, as do `${!...}` and a quote opening a `NAME=` word that holds a blank (`export "S=/ tmp"`). A mention of `S` only inside a string (`echo "S[1]"`) now refuses too. These refusals were not replayed against the corpus.

## [1.1.0] - 2026-11-03

### Added

- `pre-commit-content` and `pre-push-content` skip machine-path findings in each path listed in the
  repository's `docs/conventions/guardrails-content-exempt.tsv` (`path<TAB>reason` rows; a
  directory ends in `/`), read from the default branch (`origin/HEAD`) so a change cannot exempt
  its own lines. Listed paths are still scanned for secrets.
- `skill-reference-verify` treats a repository whose plugins carry a `.codex-plugin/` or
  `.cursor-plugin/` manifest as a marketplace, so its skill references are checked too.

### Changed

- `reference-verify`: a stale-path finding is printed and the push goes ahead, since a citation can
  be correct as written (a deletion record). A cli-flag or skill-reference finding still fails it.

### Fixed

- `reference-verify` reports a file whose verifier input it could not build, whose verifier run
  exited non-zero or whose verifier output jq could not read, and a pushed tip it could not check
  out, as a finding that fails the push, instead of skipping it with exit 0.

## [1.0.4] - 2026-11-03

### Fixed

- `block-cross-domain` now reads a flat worktree root listed in `owner_roots`. A name there that starts with an owner and a `-` (`<root>/<owner>-<repo>-<slug>`) is that owner's, in a command and for the session's directory, so a command naming another owner's flat worktree is denied. Of two listed owners the longest that fits holds the name, an owner no domain lists reads as the listed owner it starts with, another domain's root above the name is named as well, and a session's directory that a root or owner directory already holds stays with it, so the `-` only adds names and denies. A path now spends only the occurrences of its text that name it, so a longer name it merely starts stays for an outer root or a shorter owner to name. A tree whose name does not start with its owner stays outside the guard.

## [1.0.3] - 2026-11-03

### Fixed

`block-root-delete-target` on the Bash tool now refuses a recursive delete whose operand, not fully quoted, opens with a name the command never sets and goes on past it (`rm -rf $S/x`, `${X}x`, `"$S"/x`), because a blank in the value splits it into a root operand. Narrowed to 0 false positives on a corpus replay: a name the same command assigns without a blank, escape, append or substitution, a `for` list with no quote or substitution, `$HOME`, `$TMPDIR` and `${S:?}` stay allowed. PowerShell operands are unchanged; a bash child of the PowerShell tool is judged like the Bash tool.

## [1.0.2] - 2026-11-03

### Fixed

- let a map set where block-cross-domain finds owner directories

## [1.0.1] - 2026-11-03

### Fixed

- deny a global git include.path write in block-cross-domain

  An unconditional include can set the machine's git identity just as an
  includeIf does, and the guard let `git config --global include.path`
  through. It now treats the key and the include section as identity writes.

## [1.0.0] - 2026-11-03

### Removed

- The `check` skill is gone. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`, the command the hook notices already print. With `jq` missing the guards deny that Bash call too, and the denial names `jq`; `/guardrails:setup check` still reports it from its load-time rows.

## [0.84.5] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

### Security

- Every Bash guard now judges the commands that the substitutions in an unquoted here-doc body run. The shared segment parse skipped every here-doc body, whatever its quoting, so `cat <<EOF` with `$(git reset --hard)`, a backticked command, `${x:-$(...)}` or `$[$(...)]` in its body passed every guard that reads that parse. Each such substitution is now parsed into segments that every guard judges as it judges the same command at top level. A body under a quoted delimiter (`<<'EOF'`, `<<"EOF"`, `<<\EOF`) is still data, and `$(date)` or `$HOME` in an unquoted body is still allowed.

## [0.84.4] - 2026-11-02

### Fixed

- The pre-commit content check no longer blocks a merge commit because of a secret or
  machine-specific path that the merged branch already holds, such as a line that reached `main`
  through a pull request merged on GitHub. A merge is now judged on the lines its conflict resolution
  adds, the way the pre-push content check already judges it. A secret or path that the resolution
  adds still blocks.

- `block-dangerous-git` now blocks a destructive git command placed after a `#` that Bash reads
  as literal text, not a comment, such as `a=(x)#; git reset --hard` or `echo $(:)#; git reset
  --hard`. The shared `hook-utils.sh` Bash command parser keeps a `#` right after the closing `)`
  of an array assignment, an extglob, `$(…)`, `$((…))` or `<(…)`, or after a closing backtick, in
  its word, as Bash does. Those frames now stay open across `;`, `|`, `&` and newlines inside
  them, a `case` pattern's `)` no longer closes one, and `case` or `esac` inside arithmetic is
  read as a variable name, so `echo $((case))#; git reset --hard` is blocked.
- A comment, a quote of any kind, a here-doc delimiter or a here-doc body inside backticks now
  ends at the closing backtick, as in Bash, so ``echo `#`; git reset --hard`` is blocked; an
  escaped backtick does not close it, and outside a comment or quote it opens or closes a nested
  substitution whose commands are checked.
- Case statements follow Bash's pattern-position rules: a pattern spelled `case` opens nothing,
  `esac` after `|` is a pattern, `case x in esac` closes on one line, and `\;;` is a word and a
  `;`, not a clause end, and a pattern word that starts with `$(…)`, a backtick or `@(…)` is
  the first pattern word. Inside an extglob or arithmetic a `#`, `<` or `>` is literal text.
- `((…) )` and `$((…) )`, which Bash re-reads as nested subshells, are read as commands with
  real redirections, so `((bash <<< 'rm -rf ~') )` is checked. The parentheses of a
  `[[ … =~ … ]]` regex are regex text, not an array assignment.
- A here-doc takes its body only at a newline on the level where it was read, so one read
  before a `$(…)`, backtick, `a=(…)` or `@(…)` that spans lines takes its body after the line
  where that construct closes; a syntax error inside `a=(…)` cancels the line's here-docs.
- For `!(x)#` and `f@()#`, where the `#` is literal with `shopt -s extglob` and a comment
  without it, the parser now reports the commands of both readings, so a command after the `#`
  is checked either way. `HOOK_HEREDOC_BODIES` still lists each here-doc body once, in source
  order.

## [0.84.3] - 2026-11-02

### Fixed

- `block-root-delete-target` refuses five home deletes it allowed: `$SHELL -c "rm -rf ~"` and `"$SHELL" -c ...` (a `$SHELL` or `$BASH` command word is read as `sh`), `cmd /k del /s /q %USERPROFILE%` (a `del` or `erase` with `/s`, run together too as in `/qs`, in a `cmd /c` line is judged like `rd /s`, and a `%NAME%` cmd expands is judged as `$NAME`), `bash -c "rm -rf ~"` and `wsl rm -rf ~` from the PowerShell tool (judged as the Bash tool judges them; a bash, sh, dash or mksh child's `*` skips dot names, so `bash -c 'rm -rf *'` at the toplevel stays allowed), and `cmd /c "powershell -c Remove-Item -Recurse ~"` from the PowerShell tool (a `pwsh` or `powershell` in a `cmd /c` line is walked as PowerShell). In-tree and read-only equivalents stay allowed.

## [0.84.2] - 2026-11-02

### Fixed

- The pre-commit and pre-push content checks and the hardcoded-path hook no longer block the home
  directory of the `runner` user on GitHub-hosted Linux runners, or a path under it. Every hosted
  runner uses that home directory, so it does not identify a person or a machine. A merge commit that
  brings in a file containing it now passes. A longer segment such as `runner2`, and any other user
  home on the same line, still blocks.

## [0.84.1] - 2026-11-02

### Fixed

- **A shared git-hook install stages every copy that starts with a shebang as `100755`.**
  `install.mjs copy --scope shared` staged the check lib and shebang assets at `100644` and wrote
  them `0644` on disk, which a consumer's hygiene check rejects. Copies with a shebang are now
  executable on disk and in the index, every other copy is `100644`, and a rerun repairs a copy
  whose exec bit is wrong
  ([#9426](https://github.com/melodic-software/claude-code-plugins/issues/9426)).

## [0.84.0] - 2026-11-02

### Changed

- The `SessionStart` probe and node-notice rows are gone (#6633): `prerequisites.json` declares `session_probe`, and harness-ops' one `SessionStart` runner starts this plugin's probe, so a missing tool or a drifted git-hook entry is still reported at session start while harness-ops is enabled. A missing `node` is reported by harness-ops' row.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.83.1] - 2026-11-02

### Fixed

- **block-unresolved-pr-merge**: a PR that fixes a broken reusable workflow or action can be merged again. When the PR's diff changes a file under `.github/workflows/` or `.github/actions/`, the guard reports a failing check that the base branch's rules do not require as a warning and does not block on it, when the check's GitHub Actions run shows it loaded the base branch's copy: a reusable workflow the PR changes, or, for a changed action, one of the repository's own reusable workflows, called at the base branch. Such a check may still run the base branch's broken copy. A failing check still blocks when it is required, when it is a commit status, when its run's own workflow file is one the PR changes or it loaded a changed workflow from the PR's head, since the PR's own copy then ran, or when its run cannot be read. When the changed files or the base branch's rules cannot be read, or the rules require no check, every failing check blocks as before. Unresolved review threads and change requests still block in every case.

## [0.83.0] - 2026-11-01

### Added

- `block-github-post-content` on the Bash and PowerShell row blocks a `gh pr|issue comment|review|create|edit`, a writing `gh api`, or a curl post to the GitHub API whose body holds a secret pattern or a hardcoded machine-specific path, with the secret-pattern-detection and hardcoded-path-check pattern sets. A secret block names the pattern class, never the value. Escape: `block_github_post_content_enabled`.

### Fixed

- The README note about installed mods no longer says a mod can always approve a call these
  guards blocked. That now depends on the setup, so the note links to where hooks run in the mod
  chain and to the precedence among rules, hooks and mods, with an as-of date and a recheck
  trigger.

- `block-fix-request-post` now reads the command a script wrapper runs after `--` (`bash gate.sh run KEY -- gh ...`, split on bare `+++`), which it passed unread before, and curl short flags written together (`-sSd`) and `--expand-data`. Its body parse moved to `lib/github-post/github-post-body.sh`, shared with the new guard.

## [0.82.0] - 2026-11-01

### Added

- `fix_request_post` (`block` default, `allow`) in `docs/conventions/guardrails.yaml` sets whether `block-fix-request-post` blocks the PR-fix lane fix request for sessions working in that repository. It is read from the session's repository at its local `origin/HEAD`, never the working tree or index, so an edit and `git add` do not lift it. Under `allow` the guard lets the post through, whichever repository it targets. No such ref or file, a missing key, a file that does not parse, or any other value keeps it blocking. The hook's known gaps name what still lifts it: a rewritten local `origin/HEAD`. New schema: `schemas/guardrails.schema.json`.

## [0.81.0] - 2026-11-01

### Added

- A `pre-push-content` git-hook entry runs the `pre-commit-content` secrets and machine-specific path scan at push time, on every pushed ref. It covers commits the commit-time check never judged: commits made before the hooks were installed, commits from a tool or clone without them, and commits rebased or cherry-picked in. Each pushed commit is judged on the lines it adds to its parent, so a token that one commit adds and a later commit of the same push removes still fails the push. A merge is judged on the lines it adds against every parent. Commits a remote-tracking ref already holds are not judged again. Each finding names its commit. The entry honors `checks.guardrails.pre-push-content.declined`, and the lefthook remote runs it as a second sequential `pre-push` job.

### Changed

- `pre-commit-content` now runs its scan from `git-hooks/content-scan.sh`, which `pre-push-content` shares; installs copy that file beside the entry as an asset. What it judges and reports is unchanged.
- The setup skill's lefthook guidance now says that lefthook gives the pushed refs to every `use_stdin` job while the `pre-push` jobs run one after another, and that under `parallel: true` the jobs read one shared stream.

## [0.80.0] - 2026-11-01

### Added

- `block-cross-domain` denies a call that switches gh's account or removes `GH_TOKEN` from a session whose domain has a `gh_config_dir`, whatever `GH_CONFIG_DIR` the call runs with. Denied: `gh auth switch`, `gh auth login` and `gh auth logout`; `unset GH_TOKEN`, `export -n GH_TOKEN` and `env -u GH_TOKEN` in each spelling; an assignment that empties `GH_TOKEN` (`GH_TOKEN=`, PowerShell's `$env:GH_TOKEN = ''` or `= $null`); and PowerShell's `Remove-Item Env:GH_TOKEN`. A plain `gh` call, `gh auth status` and `gh auth token` included, is still judged by the config-directory rule alone. Sessions in a domain with no `gh_config_dir`, and neutral sessions, are not affected. The deny's telemetry `form` is `auth-deny`.

## [0.79.0] - 2026-11-01

### Added

- The commit-convention gates, `block-convention-violation` and the `commit-msg` hook, enforce an operator's own `subject_pattern` in a repository whose team tracks none. The pattern lives in `docs/conventions/source-control.local.yaml`, which the resolver reads only while git ignores it (a `.gitignore` rule, `.git/info/exclude` or `core.excludesFile`) and only when the team layer supplies no `subject_pattern`. It is never merged with a team pattern: a team pattern always wins, and a broken or non-ERE team value disables enforcement rather than falling back to the personal one. PR titles never read it. A personal file git does not ignore, a tracked one included, is reported and not read. When the personal pattern rejects a subject, the `commit-msg` hook names the personal file to edit instead of asking for a pull request, and `block-convention-violation`'s pattern cache re-resolves when the file appears or changes.

### Changed

- `block-convention-violation` reports a rejected commit subject as not matching "the commit convention" rather than "the team convention", and asks for a subject that matches the printed pattern, since the pattern may be the operator's own and `/source-control:commit` drafts against the team convention only.

### Fixed

- The git hook check now fails, naming the tool and saying the change was not fully checked, when git or awk fails while it lists the changed lines or filters findings to them. A crashed awk run used to leave every finding filtered out and the hook passing.
- A push over a remote commit this clone has not fetched is checked from its merge-base with the default branch, with a notice saying to fetch, instead of failing on the missing object.

- The reference-verify pre-push check now fails, naming the tool and saying the change was not fully checked, when git or awk fails while it lists the lines a copied file adds, merges them into the changed lines, or narrows a branch that merged the default branch to its own lines. A crash in any of those steps used to leave findings filtered out and the push passing; the check now keeps the wider set of lines instead.

- `block-root-delete-target` no longer refuses a PowerShell delete target whose every `$` is literal (single-quoted or backtick-escaped), such as `Remove-Item -Recurse '$env:TEMP'`, `'$HOME\x'`, `'$(x)'` or `cmd /c rd /s /q '$env:TEMP'`: such a target names a path of that name and is judged as that path. The same target inside an expanding outer string (`pwsh -c "..."`, `iex "..."`, `Start-Process pwsh -ArgumentList "..."`) is still judged as an expansion, because the outer string expands it first ([#7372](https://github.com/melodic-software/claude-code-plugins/issues/7372)).

- `block-root-delete-target` judges a variable that the command assigns a literal as that literal in the forms `$S`, `$S/x`, `${S}` and `${S}/x`, quoted or unquoted. It used to bind only `"$S"` and `"$S/x"`. So `S=/tmp/run; mkdir -p $S/x; rm -rf $S` is judged as a delete of `/tmp/run`, not refused as a bare variable. The assignment can also follow other statements, when each statement before it ends in `;` or a newline. Those statements must hold no `&&`, `||`, `|`, `&`, comment, heredoc, group, subshell, quote, escape, expansion, or compound command such as `if` or `while`. A reassigned, substituted or unassigned variable stays refused, and so do a prefix assignment such as `S=/a true` and a use before the assignment. One case remains: an IFS set before the command runs, for example by a `BASH_ENV` file, can still split an unquoted use.

## [0.78.0] - 2026-11-01

### Added

- `block-cd-prefix` denies a Bash command that opens with `cd <path>` followed by `&&`, `;` or a newline and then runs `git` or writes to a relative path, which no permission allow rule matches. The reason says to run `git -C <abs path> ...` with absolute paths, and to write a multi-line commit message to a file for `git commit -F <file>`. `cd .` and a `cd` to the current directory pass. Kill switch: `block_cd_prefix_enabled`, on by default.

## [0.77.2] - 2026-11-01

### Fixed

- The pre-commit content check now fails the commit, with a message saying the scan did not finish, when a text tool it runs (awk, grep, sed, sort or cut) fails. A crashed awk run used to leave the staged text unscanned and the commit passing.
- The pre-commit content check no longer takes over 30 seconds on a single large added file: its whitespace-only test ran in time that grew with the square of the file's size. A 1,300-file merge now takes about 30 seconds instead of about 100.

## [0.77.1] - 2026-10-31

### Fixed

- **block-root-delete-target outside-tree fix line.** The refusal now says to put scratch work under the working tree, for example a gitignored `.work/`. It used to name the session scratchpad, which sits under the OS temp directory that every concurrent session shares.

- The `workflow-resilience-check` description says the fan-out it flags has no wave cap of its own, in place of calling it un-throttled, and points at the workflow runtime's concurrency limit.

## [0.77.0] - 2026-10-31

### Added

- `block_root_delete_target_allowed_roots` accepts a segment entry, `<dir>/*/<name>`, such as `D:/worktrees/*/.work`. A recursive delete passes only when its target is strictly under `<name>` exactly one directory level below `<dir>`, so agents can clean the scratch under every worktree without the whole worktree root being allowed. The named directory itself, its siblings (`<dir>/wt-a/src`), the same name at another depth and a symlink stay refused, and the protected trees are still judged first. An entry whose `*` shares a segment with other text, or that holds a second `*`, still grants nothing, and every existing entry shape behaves as before.

## [0.76.0] - 2026-10-31

### Added

- `block-root-delete-target` judges a delete run through `eval`, `watch`, `wsl`, `cmd /c` or a shell that reads its program from stdin the way it judges a recursive `rm`: one aimed at a root or at HOME is refused, and when the payload carries a cwd the target must sit under the git toplevel or strictly under a temp root, the session scratchpad or an allowed root. That covers the words `eval` joins, the command `watch` runs through `sh -c` (or as its argv with `-x`), the command line `wsl` hands the distribution's shell, `rd /s`, `rmdir /s` and `robocopy` in the line `cmd /c` or `cmd //c` runs from the Bash tool, a heredoc or here-string a shell reads as its program (`bash <<'EOF'`), and the text `echo`, `printf` or a `cat` of a heredoc pipes into a shell (`echo 'rm -rf /' | sh`). A mechanism named inside quoted prose, such as a `git commit -m` message, stays allowed.

## [0.75.0] - 2026-10-31

### Added

- `block-root-delete-target` judges a move and a content destroyer the way it judges a recursive `rm`: one aimed at a root or at HOME is refused, and when the payload carries a cwd the target must sit under the git toplevel or strictly under a temp root, the session scratchpad or an allowed root. That covers each source an `mv` moves away, a move onto `/dev/null` included, each file `truncate` or `shred` names, the file `dd of=` writes, and on the PowerShell tool each `Move-Item` and `Clear-Content` path and a `Set-Content` that writes several files (a comma list, or a wildcard in `-Path`). A `Set-Content` of one file, a `dd` writing to `/dev/null`, and a mechanism named inside quoted prose, such as a `git commit -m` message, stay allowed.

## [0.74.0] - 2026-10-31

### Added

- `block-root-delete-target` judges a PowerShell delete run through another command as the delete itself, so its target must sit strictly inside the git toplevel, the session scratchpad or an allowed root, and one aimed at a root, at HOME or outside them is refused. That covers the string `Invoke-Expression` or `iex` runs, the `-Command` text of `pwsh` or `powershell`, an `-EncodedCommand` decoded from base64 of UTF-16LE, the program and argument list of `Start-Process`, a pipeline removal (`gci X | Remove-Item`, `gci X | % { $_.Delete() }`) judged by the `Get-ChildItem` or `Get-Item` path that feeds it, and a .NET delete (`[IO.Directory]::Delete`, `[IO.File]::Delete`, `(Get-Item X).Delete()`) judged by its path argument. A removal fed by anything but such a listing is refused, and an `-EncodedCommand` that is not literal base64 of printable ASCII text is denied whether or not the session is attended. A mechanism named inside quoted prose, such as a `git commit -m` message, stays allowed.

### Changed

- `block-root-delete-target` no longer refuses every PowerShell pipeline into `Remove-Item -Recurse` with no path: when a `Get-ChildItem` or `Get-Item` feeds it, that listing's path is judged instead, so `gci build | Remove-Item -Recurse` from a repository passes.

## [0.73.0] - 2026-10-31

### Added

- `block-root-delete-target` refuses a decoder feeding an execution sink outright, whatever the decoded text targets, and denies it in an attended session too, because the decoded text never appears in the command. On the Bash tool that is `base64 -d`, `base32 -d`, `basenc -d` or `xxd -r` whose output a shell reading stdin, `source /dev/stdin`, `eval`, a `-c` operand or a substitution in command position runs, so `echo <b64> | base64 -d | sh`, `eval "$(echo <b64> | base64 -d)"` and `bash <(xxd -r -p dump.hex)` are refused. On the PowerShell tool it is `[Convert]::FromBase64String` reaching `Invoke-Expression` or `iex`. Decoded output written to a file or shown in a pager (`base64 -d x > out.bin`, `base64 -d x | less`) passes, and so does a decoder named inside quoted prose, such as a `git commit -m` message.

### Fixed

- `block-root-delete-target` drops a `/` entry in `block_root_delete_target_allowed_roots`, or a name-prefix entry whose directory is `/`, on every host. Under Git Bash `/` maps to the Git install directory, so the entry was kept and allowed a recursive delete of every path under that directory, such as `/opt/...`.

- The plugin description's Blocks list now names the PR-fix lane request that `block_fix_request_post_enabled` blocks, and lists cross-domain paths with the other blocks. The guard count stays fifteen.

## [0.72.0] - 2026-10-31

### Added

- `block-root-delete-target` judges the code a `python -c`, `node -e`, `perl -e` or `ruby -e` runs, and a script such an interpreter reads from a heredoc or here-string. A call to its language's deleter (`shutil.rmtree`, `os.remove`, `fs.rmSync`, `FileUtils.rm_rf`, `File::Path` `rmtree` and their siblings) has its string-literal path judged the way a recursive `rm` operand is, so `shutil.rmtree('/')`, one aimed at `$HOME` and one outside the allowed roots are refused, and one strictly inside the git toplevel, the scratchpad or an allowed root passes. A deleter whose path is not a plain string literal (`shutil.rmtree(sys.argv[1])`) is refused, because the guard cannot place it. A command the code runs (`os.system`, `subprocess.run`, `child_process.execSync`, `system`, a backtick) is judged as the shell or the program would receive it. The mechanism named only inside quoted prose, such as a `git commit -m` message, stays allowed.

## [0.71.0] - 2026-10-31

### Added

- `block-root-delete-target` judges `git worktree remove --force` (or `-f`) the way it judges a recursive `rm`. The `<worktree>` operand is a target, and so is every registered worktree whose path ends in it, since git looks a worktree up by its trailing path components first. So `git worktree remove --force /`, one aimed at `$HOME` and one outside the allowed roots are refused, and one strictly inside the git toplevel, the scratchpad or an allowed root passes. A registered worktree root stays protected unless it is not the git toplevel and sits strictly under a temp root, the scratchpad or an allowed root.

## [0.70.0] - 2026-10-31

### Added

- `block-root-delete-target` judges robocopy deletes the way it judges a recursive `rm`, from the Bash and the PowerShell tool (`cmd /c robocopy` included). With `/MIR` or `/PURGE` the destination, the second operand, is a target; with `/MOVE` or `/MOV` the source, the first, is. So `robocopy src / /MIR`, a move out of `$HOME` and a mirror outside the allowed roots are refused, and one strictly inside the git toplevel, the scratchpad or an allowed root passes.

## [0.69.0] - 2026-10-30

### Added

- `block-cross-domain`: a `shared_exceptions` entry is now `{"path": <dir>, "from": [<domain>], "to": <domain>}` and opens that directory of `to` to sessions in the `from` domains, one way. A command from a `from` domain is allowed when every other domain's path it names is inside the directory and its text holds no `..` (a glob, brace or expansion right after the directory's name denies it too); a session in `to`, or in a domain `from` does not list, is still denied. A `path` that is not a path of `to` on this host, or an entry left as a plain string, grants nothing and is named in a once-per-session notice, without making the map malformed.
- `/guardrails:setup apply identity-domains`: `--shared-exception` now takes `FROM[,FROM...]:TO=PATH` and refuses a `PATH` outside `TO`'s tree and owner directories, or a `FROM` that lists `TO`.

## [0.68.1] - 2026-10-30

### Changed

- The setup skill's reconfiguration short form names `claude plugin configure guardrails@<marketplace> --values-stdin` as the preferred headless route and the `claude plugin install --config` rerun as its fallback before Claude Code 2.1.285, and carries the scope and failure-signal caveats for both routes, per the plugin-reconfiguration convention. The `apply` eval expects that order.

## [0.68.0] - 2026-10-30

### Added

- `block-root-delete-target` judges rsync deletes the way it judges a recursive `rm`. With `--del`, `--delete` or a `--delete-<mode>` option the destination, the last operand, is a target; with `--remove-source-files` every source before it is. So `rsync -a --delete src/ /`, a delete into `$HOME` and one outside the allowed roots are refused, and a delete strictly inside the git toplevel, the scratchpad or an allowed root passes. A remote operand (`host:path`, `rsync://`) is left alone.

### Changed

- Shared `exec-bash.mjs` synced: `--skip-unless-marker` also skips when every `<session>.launched` it finds holds a launch token that `<session>.seen` beside it repeats. No hook in this plugin uses that flag; no other change to this plugin.

## [0.67.2] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.67.1] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.67.0] - 2026-10-30

### Added

- `block-root-delete-target` judges `xargs` and `parallel` running a recursive `rm` or a deleting `find` ([#9754](https://github.com/melodic-software/claude-code-plugins/issues/9754)). The command's own operands and parallel's `:::` items are judged as written. Items read from a pipe are judged only when a confined listing produced them: a `find` without `-printf`, `-ls` or an `-exec`-family action has its start points judged, and `git ls-files` is judged as a name under the directory it runs from, through `grep`, `sort`, `uniq`, `head` or `tail` at most. Items from a file, from the shell's own stdin or from any other command are refused, so `cat list | xargs rm -rf` is refused and `find build -name '*.o' | xargs rm -rf` passes.

## [0.66.0] - 2026-10-30

### Added

- `/guardrails:setup apply install-git-hooks scope=user` installs the `commit-msg-convention`
  entry once for the user as a git config hook (git 2.54 or later), loaded under an `includeIf`
  the operator chooses. It covers every clone and linked worktree the condition matches and runs
  beside lefthook, husky, the pre-commit framework or a `core.hooksPath` setup. The stable copy
  lives under `~/.config/git/checks/guardrails/`, the hook is named
  `guardrails-commit-msg-convention`, and `checks.skipmissing` stays the only skip
  ([#9775](https://github.com/melodic-software/claude-code-plugins/issues/9775)).

### Fixed

- `reference-verify` pre-push entry: a push from a linked worktree no longer flags a cited path that history once deleted and the tree has again. Git exports `GIT_DIR` to the hook, which made the checks resolve the repository root to the cited file's folder; the checks now run with git's directory variables cleared and find the repository from the file.

## [0.65.0] - 2026-10-30

### Changed

- Every `PreToolUse` guard row except `Workflow` sets `"onFailure": "block"`, so on Claude Code 2.1.295 or later a guard that cannot start because `node` or bash is missing, or that reaches its 60 s timeout, denies the call instead of letting it run unguarded ([#9982](https://github.com/melodic-software/claude-code-plugins/issues/9982)). An older client ignores the key and behaves as before. The hook-budget contract lists which rows set the key and why the rest do not.

## [0.64.0] - 2026-10-30

### Added

- `block-cross-domain` denies a command that writes the machine's git identity, from every session: in a domain, from a neutral directory, and on a host with no domain map ([#9748](https://github.com/melodic-software/claude-code-plugins/issues/9748)). That covers a `git config` with `--global`, `--system` or `--file <identity file>` that sets, adds, replaces or unsets `user.email`, `user.signingkey`, `user.useConfigOnly`, `credential.helper`, `core.sshCommand`, `core.hooksPath` or an `includeIf` key, and a shell write (a redirection, `tee`, `cp`, `mv`, `sed -i` and the like, or a PowerShell writer) to `~/.gitconfig*`, a `*.gitconfig` file or a path the map's `identity_files` lists. Reads pass: `--get`, `--list`, `git config get` and `list`, and a command that only reads the file. With no map the guard now reads each command and parses one whose text holds both `git` and `config`, still starting no process. The compiled map cache moves to format 4, so each map is compiled once more after the update.

### Changed

- The `pre-commit-content` git hook reads and scans the staged files in batches, so a commit of many files, such as a merge of the default branch, no longer starts several processes for each file ([#10591](https://github.com/melodic-software/claude-code-plugins/issues/10591)). It reads each staged file once, finds the files a secret pattern can match with one search over all of them, and checks the files that may hold a machine path together, then one by one only where that check finds something. It still reads every line it read before and reports the same findings. A staged file the hook cannot read out, or cannot write to its temporary directory, now blocks the commit with a message instead of going unscanned.

## [0.63.4] - 2026-10-29

### Fixed

- **`verify-cli-flag.sh` and the retirement check no longer pipe into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). The help-cache freshness fallback reads `find` through process substitution, and `lib/check-retirements.sh` checks each record's fields with a here-string, so under `set -o pipefail` a match can no longer read as a miss when grep exits before the producer finishes writing.

## [0.63.3] - 2026-10-29

### Changed

- A clean Write, Edit or NotebookEdit costs the PreToolUse guard row 7 processes on Linux instead of 14. With telemetry off (the default), hardcoded-path-check decides clean content with its builtin prefilter before running `git rev-parse` or `git check-ignore`. secret-pattern-detection opens a capture subshell only when a pattern matched. No verdict changes.

## [0.63.2] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.63.1] - 2026-10-29

### Changed

- reference-verify judges a stacked branch only on what it adds to the pushed branch below it

  The pre-push reference-verify entry now moves each range's base up to the nearest of the remote's tracking refs between that base and the tip. A new branch stacked on a pushed branch no longer re-verifies every file the branches below it changed, so each push in a stack of branches verifies only its own files. The README row states that those tracking refs are trusted as verified, another author's included. The README's reference-verify row also documents the ssh `ServerAliveInterval` setting. It keeps a long push's idle connection open; a dropped connection leaves a push that reports success but creates no ref.

### Fixed

- `block-dangerous-git` lets a plain `git reset --hard` or `git clean -f` through on the Bash tool when git places both the work tree's top level and the common git directory under the system temp directory (`$TMPDIR`, `$TMP`, `$TEMP` or `/tmp`), the scratch repositories agents create and throw away ([#9779](https://github.com/melodic-software/claude-code-plugins/issues/9779)). `/var/tmp` persists across reboots, so a repository there still blocks unless one of those variables names it. The command has to be that one git invocation alone. It still blocks when `HOME` is under a temp root, in a linked worktree of a repository outside it, in a repository outside it, when the command carries a `-c` global, runs git through a wrapper or alias, or holds a separator, quote, escape, expansion, redirection or glob character, and on the PowerShell tool.
- `block-root-delete-target` reads `rm -rf "$S"` as the literal `S` was set to when the command opens with `S=<literal>` and one `&&`, `;` or newline, even with other statements between the assignment and the delete (#9779). The binding still needs every `$S` to be a whole double-quoted word and the rest of the command to hold no quote, backslash, `$`, backtick, glob or brace character, and a second assignment to `S`, arithmetic, `let`, `unset`, `for`, `getopts`, a zsh setter such as `foreach`, `vared` or `print -v`, a `{S}>` redirection or any other builtin that sets a variable by name drops it, so the operand blocks as a bare variable as before.

## [0.63.0] - 2026-10-29

### Added

- `block-cross-domain` now checks the `gh` and `az` config directory of a Bash or PowerShell call made from a session whose directory is in an identity domain ([#9747](https://github.com/melodic-software/claude-code-plugins/issues/9747)). When the domain has a `gh_config_dir`, a `gh` call that does not run with it is denied, whether the command sets `GH_CONFIG_DIR` or the hook's own environment carries it. When the domain has none, a `gh` call that runs with another domain's directory is denied. `az` is judged the same way with `AZURE_CONFIG_DIR` and `az_config_dir`. `gh --version` and `az --version` are exempt, and from a session outside every domain nothing is denied. A denied call starts no process, and the guard still exits 0 on every call.

- `block-root-delete-target` judges a `find` that deletes the way it judges a recursive `rm` ([#9752](https://github.com/melodic-software/claude-code-plugins/issues/9752)): `find -delete`, or an `-exec`, `-execdir`, `-ok` or `-okdir` whose command word is `rm`, `rmdir` or `unlink`. Each start point is a target, `.` when none is given, read the way GNU and BSD find both read their leading options, and under `-H`, `-L` or `-follow` a start point that is a symlink is judged by where it points. A start point at a root, at home, outside the allowed roots or on a protected tree is refused, and one strictly inside the git toplevel, a temp root, the session scratchpad or an allowed root passes. A find delete started at the git toplevel is refused as a directory holding a `.git` whatever its filters, because find descends into `.git`.

## [0.62.1] - 2026-10-29

### Changed

- Synced the shared `yaml-subset.awk` parser, which now refuses what `yaml-subset.mjs` refuses: a key repeated in one mapping (before, only under `-v STRICT=1`), an unknown backslash escape in a double-quoted string, a nested flow sequence such as `a: [[1, 2]]`, a `%` directive line (before, skipped), and a sequence-item map whose later keys sit more than two columns past the dash. A config file holding one of these is now a parse error.

## [0.62.0] - 2026-10-29

### Added

- `/guardrails:setup apply identity-domains` writes the `block-cross-domain` map, `identity-domains.json` in the plugin data directory, from the identity domains `/harness-ops:machine-profile` recorded ([#9749](https://github.com/melodic-software/claude-code-plugins/issues/9749)). Each domain's tree becomes its root, and a `gh` directory the profile records becomes its `gh_config_dir`. Owners, identity markers, `az_config_dir` and shared exceptions come from the operator or are left out. The map is written only after the operator confirms, and a different map already there is replaced only with `--replace`.

- `block-cross-domain` now denies a Bash or PowerShell command, from a session whose directory is in one identity domain, that names a path of another domain: one of its roots, or `~/src/github.com/<owner>` or `~/worktrees/github.com/<owner>` for an owner the map lists under it. A read is denied as well as a write. The guard matches a path in any case and spelled as a Windows drive path with either slash or escaped backslashes, in its MSYS, Cygwin and WSL drive forms, or below `HOME` after `~`, `$HOME` or `%USERPROFILE%` ([#9744](https://github.com/melodic-software/claude-code-plugins/issues/9744)). The decision is a PreToolUse `deny` on stdout whose reason names the session's domain and the others, and the exit stays 0. A marker alone never denies, and from a session outside every domain's paths nothing is denied. With no map the guard still does nothing, and `block_cross_domain_enabled` turns it off.

- `block-cross-domain` now denies, from a session whose directory is in one identity domain, a Bash or PowerShell command that puts another domain's `identity_markers` entry in an identity position: the URL of `git remote add` or `set-url`, the value of `git config` or `git -c` for `user.email`, `user.name`, the `author.*` and `committer.*` keys or `remote.<name>.url`, `git commit --author`, and an assignment to `GH_CONFIG_DIR`, `AZURE_CONFIG_DIR` or a `GIT_AUTHOR_*` or `GIT_COMMITTER_*` variable. The same marker in a commit message or an `echo` is allowed, as is every call from a neutral directory. The deny is a stdout decision document, and the guard still exits 0 on every call ([#9746](https://github.com/melodic-software/claude-code-plugins/issues/9746)).

### Changed

- The README's hook budget accounting now records the measured `Bash|PowerShell` row cost of `block-cross-domain` ([#9743](https://github.com/melodic-software/claude-code-plugins/issues/9743)) and of the `block-root-delete-target` protected trees ([#9751](https://github.com/melodic-software/claude-code-plugins/issues/9751)) on the Windows reference host: both within the ±0.3 S noise of the untouched rows.

- `block-cross-domain` classifies the session directory by an owner's `~/src/github.com/<owner>` and `~/worktrees/github.com/<owner>` directories as well as by roots, the longest path winning, so a session inside an owner's clone is in that owner's domain. It also drops quotes from the command text before its prefilter, so `"$HOME"/<path>` is parsed like `$HOME/<path>`. The compiled cache now changes with `HOME` as well as with the map.

### Fixed

- The `reference-verify` pre-push entry reports each finding at the line that holds the flag, path or skill reference it names. Before, every finding in a file carried the file's first added line, which for a new file was line 1. When no line the push adds holds that text, the finding falls back to the first added line.
- A declined `reference-verify` entry (`checks.guardrails.reference-verify.declined`, else `checks.git-hooks.declined`, read the way `install.mjs` reads them) now exits 0 without checking, including when the plugin's lefthook remote runs it from the fetched copy. Before, declining removed only the registrations the installer wrote, so a lefthook-remote consumer kept running the check.

## [0.61.3] - 2026-10-28

### Changed

- The `remotes:` entry `install.mjs plan --scope remote` writes into a consumer's `lefthook.yml` now sets `refetch_frequency: 1h` instead of `24h`, so a hook fix merged to `main` reaches each clone's commits and pushes within an hour. A consumer that already committed the entry keeps `24h` until it edits the line.
- `/guardrails:setup` and the README now say the shared lefthook remote is refetched hourly.

## [0.61.2] - 2026-10-28

### Fixed

- `reference-verify` pre-push entry: files in a `samples/` folder below an `evals/` folder, at the repository root or nested, are no longer handed to `cli-flag-verify`, `skill-reference-verify` and `stale-path-verify`. Those files are recorded model output, so a flag, skill reference or path in them is data, and editing them to pass would corrupt the eval. An eval suite's prompts, graders and fixtures, and a `samples/` folder outside `evals/`, are still checked.

## [0.61.1] - 2026-10-28

### Fixed

- The pre-push reference check judges a file over 128 KiB instead of skipping it: the file's text reaches jq as a file, not as one command-line argument, which the kernel refused ("Argument list too long").
- The pre-push reference check judges a file added as a copy of a file the push also changes (a doc moved with a stub left at its old path) on the lines it adds, as it does a renamed file, so citations the doc already held are no longer reported as new.
- `stale-path-verify` reads its deleted-path list in one pass (a rebuild took about 25 s on this repository's history, now well under a second) and lists the tracked files only for a root-level citation that has an extension.

## [0.61.0] - 2026-10-28

### Changed

- The commit-subject and PR-title convention that `block-convention-violation` and the `commit-msg-convention` git-hook entry enforce now resolves from `docs/conventions/source-control.yaml` first, read with the shared YAML-subset parser, which ships beside the resolver and installs as a second asset of the entry. For one release, a key that file lacks is read from the legacy surfaces: the `convention_source` neutral file or the well-known folder-form `commit-convention.yml`, then `.claude/source-control.md`. The YAML counts only while git tracks it, and a tracked file that does not parse, carries a key with an empty value, declares a dialect other than `posix-ere`, or is a symlink turns enforcement off with a diagnostic instead of falling back.
- A `commit-msg-convention` copy installed before this release keeps its old resolver, which does not read `docs/conventions/source-control.yaml`. Once the legacy surfaces are removed, such a copy enforces nothing until it is refreshed. `verify` reads it as `stale`, and the session-start notice names the refresh: run `/guardrails:setup apply install-git-hooks` before the legacy surfaces go.
- A commit-msg rejection names the file that holds the pattern, from the resolver's new `--layer` option, instead of always naming `.claude/source-control.md`.

### Fixed

- A git-hook entry installed before its manifest listed an asset now reads `stale` rather than `modified` in `verify` and `plan`, so `copy` refreshes it and adds the asset without `--force`. Deleting an asset the install's stamp covers still reads `modified`.

## [0.60.4] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.60.3] - 2026-10-27

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [0.60.2] - 2026-10-27

### Changed

- `resolve-convention-pattern.sh` reads the neutral convention file (`docs/conventions/source-control/commit-convention.yml` or a `convention_source` pointer) once per run with shell builtins, where it ran a `grep` (and a `tr`) for every key lookup and a `dirname` for its directory check. A `git commit` judged with the well-known file tracked and no convention cache skips 12 `grep` and 2 `dirname` processes (#9526). Resolved patterns and exit codes are otherwise unchanged.

### Fixed

- An unreadable neutral convention file now disables enforcement (exit 1) with its own diagnostic, as a missing file or a symlinked pointer does. Before, the resolver fell back to the `.claude/source-control.md` H2 pattern the neutral file was meant to replace.

## [0.60.1] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.60.0] - 2026-10-27

### Added

- `hooks/exec-bash.mjs` takes `--require-verdict`, a per-row opt-in for a blocking hook row: the launcher names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line). A row without the flag behaves as before.

### Fixed

- A guard row no longer lets a call through when its dispatcher dies before reaching a verdict. Windows Git Bash reports a crashed bash (a stack overflow, 0xC0000005) as exit 0 with empty output, which read as an allow. Every guardrails row now passes `--require-verdict`, and `run-guards.sh` writes the marker as its last action at each deliberate exit, so a crash denies the call. An abort in the dispatcher's own code, which used to allow the call with a notice, writes no marker either and is now denied. A `--report` process, whose parent gives the answer, never writes it.

## [0.59.4] - 2026-10-26

### Fixed

- `block-unresolved-pr-merge` no longer refuses a command just because merge-shaped text and a backtick appear in the body of a quoted heredoc fed to a program that is not a shell, such as `python3 - <<'EOF'` or `git commit -F - <<'MSG'` (#8949). The backtick and line-continuation refusals now read the command with those bodies cut out, as the shared parser bounds them. A body is cut only when all of these hold:
  - it ends at its own plain-word delimiter;
  - it holds no backslash-newline and names no GraphQL merge mutation;
  - no word of the command names a shell, `sudo`, `su`, `ssh` or `at`;
  - the command word is not `eval`, `source`, `.` or a `.sh` script, and it can be read;
  - no backtick, `$(`, `${`, `$[`, `((` or `[[` comes before it.

  An unquoted heredoc body is never cut, because bash runs its backticks.
- hook-utils: `hook::bash_parse_segments` leaves the byte span of each here-doc body it skips in `HOOK_HEREDOC_BODIES`, along with whether its delimiter was quoted. `run-guards.sh` replays that array along with the rest of a shared parse. A here-doc delimiter word now ends at `(` or `)`, as it does in bash, so `(cat <<'E')` no longer hides the commands after its body.

## [0.59.3] - 2026-10-26

### Added

- The git-hook installer's shared plan (`lib/git-hooks/install.mjs plan --scope shared`, plain hooks, `core.hooksPath` not yet `.githooks`) returns a `shared-entries` decision before `hooks-path`, listing what setting `core.hooksPath` would also run that this plugin did not install: `<event>.d/` markers other than its own, any `.githooks/*.pre-checks` hook, any other hook file there that is not the dispatcher, and every tracked file under `.githooks/local/` ([#7613](https://github.com/melodic-software/claude-code-plugins/issues/7613)). Setup shows the list and sets `core.hooksPath` only on the user's yes. With none present the plan is unchanged.

## [0.59.2] - 2026-10-26

### Fixed

- `secret_pattern_detection_allowed_roots` now grants a Windows write whose path reaches an allowed root through a junction into the temp folder, as it does on Linux. Git Bash answers such a junction in the `/tmp` mount spelling, and the long drive spelling of that answer is now taken from the existing ancestor alone, before the components still to be created are joined. A path that resolves outside every root, or that cannot be resolved, is still scanned.

## [0.59.1] - 2026-10-25

### Fixed

- **block-root-delete-target:** a one-line `git commit -F - <<'EOF'` or `git tag -F - <<'EOF'` whose message names a root delete target is no longer refused: its quoted heredoc body is read as data, as for `cat` and `gh`. A git global option ahead of the subcommand (`git -c …`, `git -C …`), any other git subcommand or alias, `--file=-`, a `-F -` after `--` or in a prefix holding a quote or backslash, a pipe after the opener, and an opener on a later line are still scanned.

## [0.59.0] - 2026-10-25

### Added

- **secret-pattern-detection:** `secret_pattern_detection_allowed_roots`, comma-separated absolute directories. A Write, Edit or NotebookEdit that holds a token is not blocked when its target's real path is strictly under one. An entry that is relative, empty, UNC, holds a glob character, a line break or a `..` component, is not an existing directory, or resolves to a filesystem root, a home directory or a directory holding one grants nothing, and with no usable home no entry grants. A link under a root that points outside it, a target spelled with a `.` or `..` segment, and a file with a second hard link are still scanned. Empty by default.
- **secret-pattern-detection:** `secret_pattern_detection_skip_gitignored`, off by default. When `true`, a Write, Edit or NotebookEdit that holds a token is not blocked when the repository holding the target reports it ignored, asked from the target's nearest existing directory, so a session started at home is covered too. Tracked files, files in no repository and symlinks are still scanned.
- With neither option set, the hook starts no extra process; with one set, the target is resolved only once the scan has found a token. Neither option applies to the GitHub MCP write lane or to the `pre-commit-content` git hook, which still judges a force-added file where that hook is installed.

### Changed

- `workflow-resilience-check`'s advisory also names `CLAUDE_CODE_OVERLOADED_RETRY_MAX_DELAY_MS`, the variable that sets Claude Code's own 529 retry backoff ceiling, and links the [Tune retry behavior](https://code.claude.com/docs/en/errors#tune-retry-behavior) section for its default and range. It is offered beside wave caps and `agentRetry`, not in place of them: the docs do not say whether workflow subagents honor it ([#6756](https://github.com/melodic-software/claude-code-plugins/issues/6756)).

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.58.0] - 2026-10-25

### Added

- `block-root-delete-target` refuses a recursive delete of a protected tree ahead of every root it allows, so even inside the working tree, a temp root, the session scratchpad or a listed root: a `.git` (and a glob straight inside one, `rm -rf .git/*`), a directory holding a `.git`, the git toplevel itself, every worktree root git has registered for the cwd's repository (read from its `worktrees/*/gitdir` files), anything under `~/.claude`, and Claude Code's temp tree outside this session's own scratchpad (another session's scratchpad, a project or session directory, the base). A directory holding one, or a glob whose matches reach one, is refused too, a glob matching dot names on the PowerShell tool or after `dotglob`; a path named under the toplevel, a worktree or `.git` is not, nor is the toplevel's bash `rm -rf *` ([#9751](https://github.com/melodic-software/claude-code-plugins/issues/9751)).
- `block_root_delete_target_protected_trees`: comma-separated absolute directories the guard protects the same way, read from the hook's own environment.

### Changed

- `rm -rf .` at the toplevel, a delete of a sibling worktree under a listed root, and a delete of a throwaway clone under temp, which the allowed roots used to pass, are now refused; the README's Option details list what stays allowed.

### Fixed

- **Git hooks:** no git hook file the plugin installs starts a `bash` by name, which on Windows can be System32's WSL launcher. `commit-msg-convention` and the convention resolver it runs are POSIX sh, run with `sh`, so they need no bash beside git's sh. `pre-commit-content` and `reference-verify` start under `sh`, and the vendored check lib reruns them under the first bash on `PATH` outside System32; with none, bash is a missing tool under the check-placement contract (`checks.skipmissing`, else fail for an agent and a notice for a person). `reference-verify` starts `run-guards.sh` through the check lib's `checks_bash_run`, never a bash found by name, and the lefthook remote runs its scripts with `sh`. The vendored installer's plain dispatcher runs an entry that starts `#!/bin/sh` with `sh` (an older copy by its own first line until it is refreshed), its lefthook and husky run lines read `sh <path>`, and it replaces a dispatcher an earlier release wrote instead of refusing it as modified. Rerun `/guardrails:setup apply install-git-hooks` to pick it up ([#9774](https://github.com/melodic-software/claude-code-plugins/issues/9774)).

## [0.57.0] - 2026-10-25

### Added

- **`block-cross-domain`, a guard on the Bash and PowerShell row that classifies each call against a machine-local identity-domain map (#9743).** It reads `${CLAUDE_PLUGIN_DATA}/identity-domains.json`: `domains.<name>` with per-OS `roots`, `owners`, `identity_markers` and optional `gh_config_dir` and `az_config_dir`, then top-level `identity_files`, `shared_exceptions` and `messages`. It compiles the map with `jq` once per change into `identity-domains.cache` and reads that back with builtins, classifies the session cwd into the domain whose root holds it or neutral, and parses a command only when its text names a configured root or marker. It never denies a call: the result goes to the telemetry envelope (`cwd` and `form`, never a domain name), and a malformed map tells the user once per session. With no map it reads and parses nothing. The `block_cross_domain_enabled` option turns it off.

### Fixed

- `block-unresolved-pr-merge` closes four target-resolution gaps (#8657). A quote-split `gh pr mer"ge" 5` is parsed, and a `gh pr` subcommand or a `-X` method taken from a variable on a merge route is blocked as unresolvable. A `gh pr merge` with no `-R` is blocked when the command runs `cd`, `pushd` or `popd` or names `GH_REPO`. A `-R HOST/OWNER/REPO` is read without its host, and a 404 on a repo the command wrote is blocked instead of run unchecked. A branch name is percent-encoded into the pulls `head=` query (`plugins/guardrails/hooks/block-unresolved-pr-merge.sh`).

## [0.56.3] - 2026-10-24

### Fixed

- cli-flag-verify treats a quoted argument as one argument: no word inside a quoted prompt (the prompt given to the print option, or a positional prompt) or a quoted flag value is read as a flag or a subcommand. The machine-health setup skill's scheduled prompt no longer reports its slash-command argument as an unknown Claude CLI flag.
- The reference-verify pre-push entry judges a pushed branch that merged the default branch only on the lines the branch itself adds, not on the lines the merge brought in, so a finding on the default branch no longer blocks every branch that merges it, and the push checks only the branch's own files.

## [0.56.2] - 2026-10-24

### Fixed

- `block-unresolved-pr-merge` now lets a GraphQL merge mutation through with the two-channel "not checked" notice when its pull request id is a literal `PR_...` value and gh is missing or unauthenticated, as the owner decided on #6463. A non-literal id (a variable, `$(...)` or a file reference) is still blocked, with or without gh, and so is a literal id whose node cannot be read for any other reason.

## [0.56.1] - 2026-10-24

### Fixed

- The commit-msg convention hook no longer rejects the subjects git writes itself: `Merge ...` from `git merge` and `Revert "..."` from `git revert` now pass before the team pattern check. Every other subject is still checked.

## [0.56.0] - 2026-10-24

### Added

- `apply install-git-hooks scope=shared` in a lefthook repository, or one with no hook manager yet, now adds one `remotes:` entry to the committed `lefthook.yml` instead of committing copies under `.githooks/guardrails/`: lefthook fetches `git-hooks/lefthook-remote.yml` and its scripts from this marketplace repository's `main` branch and refetches them every 24 hours, so every clone runs the hooks as merged to `main`, with no refresh pull request and no lint exclusion. `install.mjs plan --scope remote` returns the snippet; `verify` reports each entry `ok` once the config carries the remote, `lefthook install` has written the event hook and the remote is fetched, and `missing` with "run lefthook install" otherwise, so the session-start notice also catches a first install made offline. A repository holding the earlier shared copies gets a `migrate` decision (`from: shared`) naming `.githooks/guardrails/` and the old `guardrails-<entry>` jobs to remove. Husky and plain hooks keep the shared copies, and so does a lefthook config that sets its own `source_dir` (a `remote-source-dir` decision), because lefthook then looks for the remote's scripts in a directory the fetched copy does not have.

## [0.55.4] - 2026-10-22

### Fixed

- **`block-unresolved-pr-merge` no longer reports a superseded contract-only `ci-status` as failing (#8716).** When a full run is in flight on the head, the contract-only `ci-status` run fails with the annotation `superseded by full run <url>/actions/runs/<id> in flight on <sha>`, and the guard counted that red run as `Failing checks: ci-status`. A failed run whose only failure annotations are that marker for the PR's head and the runner's `Process completed with exit code <n>.` line no longer counts: the named full run's `ci-status` decides, and until that run exists the check is pending, so an immediate merge waits and an auto-merge or merge-queue request goes ahead. Any other failure annotation, such as a contract step's own error, leaves the failure standing. The guard reads annotations only for failed check runs, three at most; a failed read leaves the failure standing.

- A guard row launched through `exec-bash.mjs` now blocks (exit 2) when its bash child crashes or is killed, instead of exiting 1 and letting the tool call through. Every `run-guards.sh` row in `hooks.json` passes the new opt-in `--fail-closed` flag, so a non-zero exit other than 2 (such as 139 from a SIGSEGV), a signal death, or a spawn error denies the call with one stderr line naming the script and the cause. A missing bash still exits 1. Under `--fail-closed` on Windows, where Git Bash reports a signal death as an exit code (2816 for SIGSEGV), the line names the signal.

- **`block-unresolved-pr-merge` no longer refuses a read-only command that names "PR Merge" in prose beside a backtick (#8657).** The backtick refusal matched `pr merge` anywhere in the text, so a `jq` filter testing for "Gated PR Merge" next to a backtick in a `grep` pattern, or a heredoc `gh issue comment --body-file -` body that named the guard and used a backtick, was refused as a merge. A `pr merge` now counts only when the word before `pr` is `gh` once quotes and backslashes are dropped (`gh`, `/usr/bin/gh`, `gh.exe`, `g""h`), or holds a `$` or backtick so the command word cannot be read (`$GH`, `gh${IFS}pr`); those still fail closed. Words bash drops before argv are stepped over first, so empty quotes or a backslash glued to `pr` (`gh ''pr`, `gh \pr`) and a redirection between `gh` and `pr` (`gh 2>&1 pr`, `gh > /dev/null pr`, `gh</dev/null pr`) still read as gh. The REST merge route and GraphQL mutation names still refuse wherever they appear.

### Security

- Secret-pattern detection now blocks a stateless GitHub App installation token (`ghs_` followed by a JWT, with no app id) whose JWT header holds a `-` or `_`, using GitHub's recommended `ghs_` regex.

## [0.55.3] - 2026-10-20

### Fixed

- **`block-unresolved-pr-merge` fails closed when it cannot resolve the merge target (#8598).** A `gh pr merge` or REST merge whose repository or PR number came from a shell variable (`-R $R`, `$n` in a loop), `$(...)` or backticks used to run unchecked with a notice, so any variable skipped the thread, change-request and check gate. Those merges, and a bare `gh pr merge` whose current branch cannot be read or has no open PR, are now blocked with the fix: write `gh pr merge <number> -R owner/repo` literally. A Bash command whose text is merge-shaped (`pr merge`, a `pulls/.../merge` route, a merge mutation name) and holds any backtick, quoted or not, is blocked too, since a backtick substitution can change or hide the target the guard reads (pass a body that holds one with `--body-file`), and so is a `pr merge` or REST merge route continued with a backslash-newline (write the merge on one line), and so is a command holding more than one merge, of which only the first used to be checked: run each merge as its own command. A literal target is checked as before, whatever other flags (`--body`, `--match-head-commit`) take from a variable.

## [0.55.2] - 2026-10-20

### Fixed

- **`run-guards.sh` no longer loses a deep guard's deny on a small stack (#7667).** A guard's `exit` ran the next guard from inside the `exit` call, on top of the finished guard's whole stack, so a guard that exited deep (`block-dangerous-git`'s alias walk at its 128-analysis cap) left too little stack for the rest of the chain; the process crashed after the deny was printed (exit 139 on Linux, exit 0 on Git Bash, which does not block the call). `exit` now records the status and unwinds the guard back to the dispatcher's loop, and after a deep exit the rest of the chain runs in a forked process, so a later guard that runs out of stack cannot take the verdict with it: a rest that reports nothing denies the call. Not covered: a stack so small that the first guard's own alias walk overflows it (under about 700 KB on Linux), which needs a smaller walk, not a dispatcher change.

## [0.55.1] - 2026-10-20

### Fixed

- `block-dangerous-git` and `block-noncanonical-commit` cap how deep their git alias walk nests, sized to the process's stack, and deny past the cap. A long inline alias chain used to overflow a small stack (512 KB) and crash the guard with exit 139, which Claude Code lets through; it now exits 2 with the alias-chain deny. Without `/proc` (macOS, Git Bash) or with an unlimited stack the cap falls back to 25 levels, and no stack raises it past 409. The test overrides can only lower the cap.

## [0.55.0] - 2026-10-20

### Changed

- The `reference-verify` pre-push entry reads pushed files through the shared check library's `checks_file_text` and `checks_regular_file` instead of its own copies; what it reports is unchanged.

### Fixed

- `pre-commit-content` decides a file is binary from a NUL byte in its content, not from `--numstat`, and reads the range diff with `--text`, so a tracked `-diff` attribute (`*.yml -diff`) no longer turns the content scan off for a text file.
- `block-no-verify` allows `git config core.hooksPath .githooks` only at local scope and only while `.githooks/` holds the guardrails dispatcher; `--global`, `--system`, `--worktree` and `--file` are refused.
- `reference-verify` verifies a changed file whose name git quotes (`"`, `\` or a control byte) in full instead of skipping it.
- `block-no-verify` allows `git config core.hooksPath .githooks` only when `.githooks/` is a real directory and the dispatcher file it reads is a regular file, not a symlink, so a marker from outside the clone no longer counts.
- The shared git-hook check library drops a file whose content holds a NUL byte in its first 8000 bytes from the changed-line ranges, so `reference-verify` never reads binary content as changed lines.

- The `pre-commit-content` git hook no longer skips a staged file holding a NUL byte. It scans that file's whole raw content for the secret patterns and blocks on a match, so one NUL byte can no longer hide a token. A second pass with the NUL bytes removed catches a token in UTF-16LE text, such as a Windows `.reg` export or PowerShell `>` output. An ordinary binary with no match still commits, and such a file is not judged for machine-specific paths.

## [0.54.0] - 2026-10-20

### Added

- **`block-fix-request-post`: an agent can no longer post the PR-fix lane fix request (#8438).** The address-feedback lane acts, with push credentials, on a comment line starting `PR-fix lane: please fix this finding` from someone with write access, and a local session posts with the owner's token. The guard blocks that line in `gh pr|issue comment|review|create|edit`, a writing `gh api` (GraphQL only for a mutation), `curl` with a body to a GitHub API route, and the GitHub MCP server's comment, review, issue and pull-request write tools. It reads the body inline, from heredocs, and from body files (`--body-file`, `-F k=@file`, `--input`, `-d @file`, `cat`, `<`). A line after `>`, inside a fence, or a mention later in a line passes, as does a command that only reads or greps the phrase. On by default; `block_fix_request_post_enabled` turns it off.

### Changed

- The vendored `hook-utils.sh` comments no longer name the retired `block-hook-bypass` guard. Comment-only change; no runtime behavior changes.

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

### Fixed

- `block-convention-violation` and the `commit-msg-convention` git hook no longer read a failing convention resolver as "no convention tracked". Exit 1 with empty stderr stays quiet; exit 1 with a diagnostic (a non-ERE pattern, a broken `convention_source`) or exit 2 now fails open for that key alone with a notice naming the check that did not run, carrying the resolver's diagnostic: once per session on both channels from the guard, on stderr from the git hook. A key that resolved still enforces, and a failed resolution is not cached.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.53.0] - 2026-10-18

### Added

- Git-hook drift notices honor a decline key at any git config scope: `decline --global` declines an entry in every clone, `checks.git-hooks.declined` set true declines every entry of every plugin, and an entry's own key set to `false` in a clone opts it back in.

- **`merge_guard_ignored_checks` option: `block-unresolved-pr-merge` no longer waits on the pr-merge lane's own `merge` check.** That job is the merger, not a gate on the PR, and the lane queues serially, so a manual guarded merge waited behind the whole queue with "Pending checks: merge". The option is a comma list of `<app slug>:<check name>` pairs the guard never judges as pending or failing; the default is `github-actions:merge`, and empty judges every check. A check run does not name its workflow, so the default ignores every GitHub Actions job named `merge`; a `merge` check from another app is still judged.

### Changed

- Setup links the marketplace adoption guide for what each install scope means to the user.

### Fixed

- **`block-unresolved-pr-merge` no longer blocks on a matrix job cancelled before its matrix expanded (#7797).** Such a run carries the bare job name (`test-bash`), while the next run's legs carry `test-bash (0)`, so the two never grouped and the cancelled run counted as failing. A cancelled newest run is now superseded by a newer successful check run of the same app, in another check suite, named `<name> (...)`; a skipped, neutral or failed leg does not clear it, and a sibling in the same workflow run never clears it. An unrelated workflow's `<name> (...)` job in another suite also clears it, which the check-runs payload cannot tell apart from a matrix leg. A failing leg still blocks under its own name, and a cancelled run with no newer leg still blocks. Not covered: the reverse shape, an older cancelled `name (0)` followed by a newer bare `name`, which has not been observed.

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.52.0] - 2026-10-16

### Added

- A SessionStart notice names `/guardrails:setup apply install-git-hooks` once per session when this clone lacks a guardrails git-hook entry or holds a drifted one. A declined entry stays quiet, and the `git_hooks_notice_enabled` option (on by default) turns it off.

- Three git-hook entries in `git-hooks/entries.json`, registered with
  `/guardrails:setup apply install-git-hooks [scope=local|shared]` through the shared installer
  (lefthook, husky or plain hooks; local to this clone or committed under `.githooks/guardrails/`):
  `commit-msg-convention` checks the subject against the team-tracked `subject_pattern`,
  `pre-commit-content` checks secrets and machine-specific paths on the lines a commit adds, and
  `reference-verify` runs cli-flag-verify, skill-reference-verify and stale-path-verify on the
  lines the pushed commits add, as a `pre-push` entry because it costs about 10 s on a 44-file
  change. Each fails the commit or push on a finding and is declined per clone through
  `/guardrails:setup`, which also removes an installed entry's registration. A cli-flag
  finding's failure names that way out, since such a finding is unverified, not proven wrong.
- `block-no-verify` refuses a persistent `git config core.hooksPath <dir>` in any scope unless
  `<dir>` is exactly `.githooks`, and allows the check-placement skip key
  `git -c checks.skipmissing=<tool>`.

- `/guardrails:setup apply install-read-deny [local|shared] [user] [remove]` prints the
  `Read()` deny rules for `.env` files (and, with `user` and your yes, `~/.ssh/**` and
  `~/.aws/**`) and adds or removes them in the settings file you choose.
- `block-dangerous-git` and `block-root-delete-target` ask instead of deny when a person is
  at the session (`CLAUDE_CODE_SESSION_ATTENDED` exactly `1`) and the guard read what would
  run, through the new `hooks/refuse.sh`. A command a guard cannot read is still denied.
- `run-guards.sh` keeps a permission decision when it merges several guards' output: deny
  over ask, the asking guards' reasons joined, and any guard's exit 2 still denies the call.

### Changed

- cli-flag-verify, skill-reference-verify and stale-path-verify no longer report after every
  Write or Edit; they run at push time in the `reference-verify` git hook. Their
  `cli_flag_verify_enabled`, `skill_reference_verify_enabled`, `stale_path_verify_enabled`,
  `cli_flag_verify_bins` and `cli_flag_verify_skip_bins` options are gone: decline the entry
  to turn it off, and set `CLAUDE_PLUGIN_OPTION_CLI_FLAG_VERIFY_BINS` or
  `CLAUDE_PLUGIN_OPTION_CLI_FLAG_VERIFY_SKIP_BINS` in the pushing environment to change the
  scanned binaries.

- `block-credential-read` is now off by default: measured on local session logs, 6% of its
  refusals were right, below the ADR 0003 bar. Turn it back on with its
  `block_credential_read_enabled` option. The per-guard figures are in
  `docs/conventions/hook-precision/guard-precision.md`; `block-hook-bypass` is removed (see
  Removed).
- `block-noncanonical-commit` now blocks a `git commit -m` message holding a `$` or a backtick
  the shell expands (double quotes or none in Bash, double quotes or `@"` in PowerShell), and no
  longer blocks a message only because it spans several lines.
- `block-credential-read` covers interpreter reads (`python3 -c`, `node -e`, `ruby -e`,
  `perl -e`, `php -r`, and a heredoc fed to one) of credential files, now including
  `~/.ssh/id_*` and `~/.aws/credentials`. `cat` of those files is left to native `Read()` deny
  rules.

### Removed

- `block-hook-bypass` and its `block_hook_bypass_enabled` and `block_hook_bypass_scratch_roots`
  options. A file a shell command writes is checked when it is committed, by the
  `pre-commit-content` git hook.
- `check-bash-file-changes` and its `bash_file_change_check_enabled` option; its path rules
  are in the `pre-commit-content` git hook.
- `/guardrails:setup apply install-commit-msg` and `apply install-pre-commit-content`, replaced
  by `apply install-git-hooks`. A hook either one installed is reported as a foreign hook the
  setup agent replaces, and `retirements.yaml` records the four files they wrote under
  `.git/hooks/` (`guardrails-r001` to `guardrails-r004`): `/guardrails:setup check` reports them
  and `apply` offers the gated cleanup.

### Fixed

- `lib/check-retirements.sh` finds and cleans a `.git/` leftover, such as a retired git hook,
  when run from a linked worktree: such a path resolves under `git rev-parse --git-common-dir`.
  `/guardrails:setup` step 8 now reports the retired hooks from a linked worktree too.
- The `commit-msg-convention` git hook checks a `git commit -m "#123 fix"` subject: with no
  editor, git keeps lines that start with the comment character, so the hook does too
  (`commit.cleanup` is honored).

- The guardrails dispatcher no longer lets a crash become an allow. A guard's `exit` ran the next
  guard on top of its own frames, so an attended `git reset --hard` followed by an over-budget git
  alias chain ran two alias walks on one stack. On Git Bash's 2 MB stack bash died, and the hook
  read as exit 0 with no output. Past 64 frames the rest of the chain now runs in a fresh process,
  and a rest of the chain that reports no verdict denies the call (it was exit 1, which Claude Code
  does not treat as a block). Once a guard has blocked, an abort in the dispatcher's own merge
  denies too; it used to exit 0 with a notice.

- The pre-push range reader treats an all-zero object id of any width as zero, so in a SHA-256 repository a new branch is checked from its merge-base and a deletion is skipped instead of the hook checking nothing.

- `block-root-delete-target` no longer blocks `X=build && rm -rf "$X"`: when the whole
  command is exactly `NAME=LITERAL`, one `&&`, `;` or newline, then an `rm` whose only
  expansions are `"$NAME"` or `"$NAME/..."` (a plain suffix inside the double quotes), the
  variable is judged as that literal. An unquoted `$NAME` binds nothing, since an inherited
  IFS can split it. Any other command, including a comment, a second statement, a
  braced `${NAME}` or a name the shell sets itself, still blocks the variable.
- An attended ask is the verdict on the whole command: any denying segment, budget or parse
  cap anywhere in it denies, and one ask names every asking segment.
- `block-noncanonical-commit` reads the literal spelling of the `-m` argument itself, not a
  matching spelling elsewhere in the command.
- `block-noncanonical-commit` leaves `-m "$msg"` and `-m "$(...)"` alone: a value that is one
  variable or one command substitution is meant to expand. Text after the substitution inside
  the quotes (`-m "$(true) $HOME"`, or after a quoted heredoc's `)`) still blocks, as does a
  PowerShell `$` after an escaped `""`.
- `block-credential-read` no longer treats a shell name inside an argument, such as a grep
  pattern, as a shell that runs the rest of the command.

## [0.51.6] - 2026-10-16

### Fixed

- `block-hook-bypass` block message: an agent with neither Write nor Edit whose instructions allow a write is told to write to a literal path under an exempt root, unquoted or, on PowerShell, single-quoted.

## [0.51.5] - 2026-10-16

### Changed

- Shared `check-lib.sh` synced where this plugin carries it: it gains `checks_refuse_config_drift`, which the guardrails entries do not call; no other change to this plugin.

## [0.51.4] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`.
- Vendored the shared git-hook installer and check lib under `lib/git-hooks/`; nothing uses them until this plugin ships its own git-hook entries.

## [0.51.3] - 2026-10-16

### Fixed

- **`block-unresolved-pr-merge` no longer blocks on a cancelled run whose newer run of the same check was skipped (#7549).** When the newest run of a check is skipped or neutral, the guard looks back for an older completed run with a real conclusion; it counted a cancelled run as one, so an older cancelled run blocked the merge. A cancelled run no longer counts in that look-back. An older failure behind a skipped run still blocks, and a newest run that was cancelled or failed still blocks.

## [0.51.2] - 2026-10-14

### Fixed

- **`block-unresolved-pr-merge` no longer counts a check run that a newer run of the same check superseded (#7473).** The head commit's check-runs endpoint can list two runs of one check, such as a draft run that failed and the run after the ready flip that passed, and the guard blocked on the older failure while GitHub reported the PR clean. It now judges only the newest run per check name and app, by creation order (run id), never by timestamps a caller can set; a skipped or neutral run never supersedes a completed run with a real conclusion, though it does supersede a pending one. A newest run that failed still blocks, and a newest run still pending still blocks an immediate merge.

## [0.51.1] - 2026-10-14

### Changed

- The README no longer says the `block-windows-drive-tmp` matcher covers the legacy `MultiEdit` tool, and dates the file-path lane's measured sweep.

## [0.51.0] - 2026-10-13

### Added

- `block-unresolved-pr-merge` guard (#6463): blocks a pull-request merge while the PR has an unresolved review thread, a changes-requested review, or a failed check, and blocks an immediate merge on pending checks. It matches `gh pr merge` (`--admin` and `--auto` included), a `PUT` to the REST merge route or the Claude Code cloud `ccr/auto_merge` route through `gh api` or `curl`, the GraphQL merge, auto-merge and merge-queue mutations, and an MCP `merge_pull_request` or `enable_pr_auto_merge` tool. PR state is read over REST, with review threads from GraphQL or, where GraphQL is refused, the cloud `ccr/review_threads` route. It fails open with a visible notice when `gh` is missing, a read fails or its 35 s read budget runs out, except that a GraphQL merge mutation whose pull request cannot be resolved is blocked. Off switch: `block_unresolved_pr_merge_enabled`.

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- Hook comments in `run-guards.sh`, `abort-boundary.sh`, `block-hook-bypass.sh`, `block-dangerous-git.sh`, `flag-commit-pr-skill-bypass.sh`, `skill-reference-verify.sh` and `stale-path-verify.sh`, and the edit-write-guards plan, no longer restate Claude Code hook, Edit tool, settings-precedence and plugin-manifest behavior. Each states the guard's own reasoning and carries a pointer record (section anchor, as-of date, recheck trigger); `stale-path-verify.sh` cites the Edit-tool record in `skill-reference-verify.sh`. No guard logic changed.

### Fixed

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The setup and check skills load under `claude -p` again.** Each pre-computed tool probe was a brace group
  holding a quoted fallback (`{ command -v jq 2>/dev/null || echo "absent"; }`), which Claude Code's
  shell permission check refuses (`Contains brace with quote character (expansion obfuscation)`).
  Outside auto mode that aborts the whole skill with no output and exit 0. The rows are now
  `command -v <tool> 2>/dev/null || echo absent`, which render the same value, and each `command -v`
  probe is pre-approved in the skill's `allowed-tools`, without which the render still aborts in
  default permission mode. Probed headless on Claude Code 2.1.296.

- **`block-root-delete-target` judges a PowerShell target holding a literal `$`.** A single-quoted or backtick-escaped `$` is no longer read as an expansion, so `Remove-Item -Recurse -Force 'D:\outside\a$b'` is judged as the path it names and refused outside the allowed roots, where it was let through. A Win32 stream suffix on such a target (`'D:\outside\dir::$INDEX_ALLOCATION'`, `:$I30:$INDEX_ALLOCATION`) is judged as the directory before it, and `'C:\::$INDEX_ALLOCATION'` is refused as a drive root. The literal reading is added to the old one, so it only adds refusals: a target refused when every `$` read as an expansion (`'$env:TEMP'`, `'$HOME\x'`, `'$(x)'`) is refused still. A `$` PowerShell expands is still left alone, and a single-quoted `'$X'` alone is still refused as a bare variable. `cmd /c rd /s` and `powershell -Command Remove-Item` issued from the Bash tool are now listed as a declared gap: the Bash lane matches `rm` only ([#6626](https://github.com/melodic-software/claude-code-plugins/issues/6626)).

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

- **`block-root-delete-target` no longer refuses a backticked `rm -rf /` quoted inside a heredoc whose delimiter is quoted (#6625).** Bash expands nothing in a `<<'EOF'`, `<<"EOF"` or `<<\EOF` body, so where the whole command is one `cat` or `gh pr|issue|api|release` line feeding that body (no pipe, redirection or substitution, nothing before it or after the body), `gh pr create --body-file - <<'EOF'` with an example command in Markdown backticks now runs. Every other heredoc body is still scanned, including one fed to a shell (`bash <<'EOF'`, `cat <<'EOF' | sh`, `bash -c "$(cat <<'EOF' ...)"`, a compound piped into a shell), so a substitution holding a root delete there is still refused.

## [0.50.3] - 2026-10-11

### Changed

- **Shared `exec-bash.mjs` launcher synced.** The launcher gains `--run-if-any-set`, `--run-if-settings-mention`, `--skip-unless-marker` and `--marker-root`, which the autonomy and disk-hygiene Stop rows use to skip starting bash on a turn where their script would exit at once. Its `readStdin` now resolves `{ input, stalled }`, and `check-bash-file-changes.mjs` reads that shape, so a stalled payload still records and checks nothing.

## [0.50.2] - 2026-10-11

### Fixed

- **`check-bash-file-changes` exited silently on an unexpected error.** It now gives the notice the shell hooks' abort boundary gives a fail-open hook, "guardrails check-bash-file-changes: guard did not run (internal error, rc=1); this call was not checked", on stderr and as a `systemMessage`, and still exits 0. A normal run stays quiet ([#6905](https://github.com/melodic-software/claude-code-plugins/issues/6905)).

## [0.50.1] - 2026-10-10

### Fixed

- **`check-bash-file-changes` said nothing when it left a change unexamined.** It now reports each skip as `additionalContext` ("N changed files not examined: `<reason>`"), and adds it to the block reason when a finding blocks: files past the first 20 in path order or past the time budget, commits past the last 20 one command made, a `git status` that failed or listed more than 10000 paths (at the snapshot or the check), a new symbolic link, which is never followed, no snapshot recorded before the command, no bash to run the guards, and a `run_in_background` command, whose later writes are not checked. A run that skips nothing stays quiet ([#6709](https://github.com/melodic-software/claude-code-plugins/issues/6709)).

## [0.50.0] - 2026-10-10

### Added

- **`check-bash-file-changes` gates what a shell command wrote, not how it was spelled.** A PreToolUse fire on Bash and PowerShell records `git status` and each dirty path's size and mtime for the repository holding the call's cwd; the PostToolUse and PostToolUseFailure fires run the guards of the PreToolUse Write | Edit row (secret-pattern-detection, hardcoded-path-check, block-windows-drive-tmp) on each file the command changed, as the Write of a new file or the Edit of the lines a tracked file adds. `node x.js` or `python3 x.py` writing a repository file now meets the same checks as an Edit of it, and a finding reaches Claude with the guard's own message. It fails open outside a git repository, and `bash_file_change_check_enabled` switches it off. `block-hook-bypass` is unchanged (#6674).

## [0.49.1] - 2026-10-09

### Changed

- **block-root-delete-target outside-tree message.** The block now names the allowed roots and the session scratchpad first, says "do not retry the delete with another tool (find -delete, rmtree, git clean)", and keeps the user hand-off as the last resort.
- **block-dangerous-git lease-width hint.** When the repository's hash format cannot be read, the hint is now `git -C <repo> push --force-with-lease=<ref>:<full-sha>`, a form the width probe follows, in place of "Run the push from inside the repository", whose `cd <repo> && git push` spelling the guard itself refuses from a session root that is not a repository.

### Fixed

- **block-credential-read missed jq and two credential files.** `cat`, `Get-Content`, `gc` and `type` of `.credentials.json` or `.docker/config.json`, `jq` of either file, and `jq env` / `jq '$ENV'` (which print every variable) now block. The pre-filter admits `docker` and `env`, so these shapes reach the matcher. `jq . package.json`, `jq -n '$ENV.HOME'`, a `.env` jq filter, a `$env` jq variable and an `--arg`/`--argjson` value still pass.

## [0.49.0] - 2026-10-08

### Added

- **block-root-delete-target name-prefix entries ([#6542](https://github.com/melodic-software/claude-code-plugins/issues/6542)).** A `block_root_delete_target_allowed_roots` entry that ends in one `*` after a literal name, such as `D:/worktrees/.tmp-*`, now allows a recursive delete of a direct child of that directory whose name extends the prefix by at least one character, compared by real path. The directory, the bare prefix, a sibling, anything below a matching child, a glob, a `..` escape, a matching symlink, a name ending in a dot or a space (Windows trims them), and a trailing-slash operand whose child does not exist yet all stay refused. An entry holding a glob character granted nothing before, so no entry that already allowed something changes meaning.

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

- **Test suite only; nothing shipped changes.** The no-jq cases of `run-guards.test.sh` and `block-hook-bypass.test.sh` no longer hide a failed `ln -s` behind `2>/dev/null || true`: the first failed native link prints its error and the group reports a visible SKIP instead of running against an empty shim. No copy fallback.

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.48.1] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** Two comments no longer cite the retired statusline tee.

## [0.48.0] - 2026-10-04

### Fixed

- **A blocked force push no longer advises a form the same guard blocks ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** `git push --force`, `-f` and a `+refspec` said "use --force-with-lease", which `block-dangerous-git` denies without an expected value. They now name `--force-with-lease=<ref>:<full-sha>` or `--force-with-lease --force-if-includes`, both of which pass.
- **Without jq, the Bash row's deny reason names jq once per call, not once per guard.** Five fail-closed guards each printed the same four lines, and the dispatcher echoed the dropped notice documents into the same deny reason. On a block, dropped documents are no longer echoed to stderr.
- **`block-exported-msys-pathconv` no longer denies every call on Linux and macOS when jq is missing.** Its host check now runs first, so on a non-Windows host it exits 0 before its jq, NUL and payload-parse checks. The call-level verdict on such a payload is unchanged: the other guards still refuse it.
- **Skill names in deny reasons and advisories are the plugin-qualified ones:** `/source-control:commit` and `/source-control:pull-request`, not `/commit` and `/pull-request`, which can resolve to a different skill.

### Changed

- **Deny reasons carry what the agent acts on ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225), [#4679](https://github.com/melodic-software/claude-code-plugins/issues/4679)).** Rationale lines are cut from the `block-dangerous-git`, `block-no-verify`, `block-hook-bypass`, `block-root-delete-target`, `block-windows-drive-tmp`, `block-exported-msys-pathconv`, `block-credential-read`, `block-convention-violation`, scanner and PowerShell sink messages. No deny reason tells the model to set an `<x>_enabled` option; the kill switches stay in the README and in the user-channel notices. Allow-list tokens stay, phrased as the user's action.
- **Refusals several guards share are printed once per call:** the NUL-payload and unparsable-payload refusals, the git alias refusals, and the PowerShell unparsable-command and sink-budget messages. The PowerShell message names only the token for the trigger that fired.
- **The jq notice is one per session for the whole plugin.** Every fail-open guard passes the plugin name to `hook::require`, so the first guard to skip tells the model and the user once, and the user is not told again when the `SessionStart` prerequisites probe already did.
- **Notices the model cannot act on go to the user only:** the "guard did not run" abort notice, a kill switch that is neither true nor false (now once per session), the missing bundled CLI-flag verifier, and the stale-path-verify shallow-clone and failed-history notices. None says the skip lasts the session.
- **The `block-hook-bypass` levers notice is once per session**, not once per agent, and stderr no longer carries the README pointer: the `systemMessage` renders on a block.
- **The three post-edit verifiers report a repo-relative path, list at most ten findings, and drop the per-finding fix and skip lines and the "Detect-then-judge" trailer.** `cli-flag-verify` says in one clause that a finding is unverified.
- **`flag-commit-pr-skill-bypass` tells the model once per session and agent.** `workflow-resilience-check` is one line that names the helpers which clear it and points at the workflow-authoring skill.
- `hardcoded-path-check` caps each matched line at 160 characters in its report.

## [0.47.9] - 2026-10-04

### Changed

- The SessionStart node-notice rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).
- The verify rows start the launcher with `--skip-if-all-false` over the three verifier options, so an edit with all three verifiers off starts node only and no bash (#6252). A test fails if a PreToolUse or `block-*` guard row carries a skip flag.
- The shared `exec-bash.mjs` launcher copy also gains `--skip-unless-stdin-contains`; no guardrails row uses it (#6253).

## [0.47.8] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced ([#5924](https://github.com/melodic-software/claude-code-plugins/issues/5924)); no change to this plugin's hooks.**

## [0.47.7] - 2026-10-04

### Changed

- **Shared hook notice text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** Skip notices from the shared hook helpers are never renewed: each tells the model once per agent and the user once per session, and says the notice will not repeat. A missing-tool notice no longer carries the hook's PATH; that goes to the debug log. Without jq, a blocking guard's deny reason is one line naming jq and its install page, without the kill switch, which stays in the README. A hook payload cut short in transit is reported to the user only, in one line. The SessionStart notice for a missing node goes to the user only, in one shorter line. The jq `degrade` text in `prerequisites.json` no longer says the skip lasts the session or that the hook says so once.

## [0.47.6] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.47.5] - 2026-10-03

### Changed

- The README notes that an installed mod can stop this plugin's `PreToolUse` hooks from running and can approve a call they blocked, with links to the two mods events sections. Nothing the plugin runs changed.

## [0.47.4] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [0.47.3] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.47.2] - 2026-10-03

### Changed

- `hooks/abort-boundary.test.sh`, `hooks/coverage-manifest.test.sh`, `hooks/require-jq-notice-isolation.test.sh`, `hooks/require-jq-posture.test.sh`, and `hooks/run-guards.test.sh` declare the files they read without naming them in `# test-scope:` headers, so CI's test selection runs them when one of those files changes. Nothing the plugin runs changed.

## [0.47.1] - 2026-10-03

### Changed

- **Shared `hook-utils.sh` synced ([#5838](https://github.com/melodic-software/claude-code-plugins/issues/5838)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.47.0] - 2026-10-03

### Added

- A `SessionStart` hook row reports a missing `node` once per session, on both hook channels, and works on Windows without Git Bash. The notice names `/guardrails:check`. The row is shared across plugins, so a session with several of them sees one notice.
- `lib/prerequisites.mjs`, `lib/prerequisites.sh` and `lib/prerequisites.ps1`, the generated copies of the shared prerequisites checker and its `node-notice` stubs.

### Changed

- The `SessionStart` node notice is the shared row instead of an inline bash command, so it also works without Git Bash and appears once per session across plugins.
- The shared hook helper has `hook::require <id>` in place of `hook::require_jq`. Its skip notice is built from the plugin's declared `prerequisites.json` entry and names `/<plugin>:check`, not `/harness-ops:prerequisites`.
- Hooks call `hook::require jq` where they called `hook::require_jq`.

## [0.46.14] - 2026-10-02

### Changed

- **Shared `exec-bash.mjs`, `resolve-convention-pattern.sh` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's hooks.**
  Each is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copies.

## [0.46.13] - 2026-10-03

### Changed

- `prerequisites.json` is converted to the schema `docs/conventions/prerequisites/` owns: a `requires` list whose entries carry `id`, `kind`, `need`, `for`, `detect`, `degrade`, `install` and `check`, in place of the retired `tools` list ([#5840](https://github.com/melodic-software/claude-code-plugins/issues/5840)). The plugin now ships the shared checker, `lib/prerequisites.mjs` with its `lib/prerequisites.sh` and `lib/prerequisites.ps1` stubs, generated from the repository's canonical copy.

## [0.46.12] - 2026-10-03

### Changed

- The shared hook library's missing-prerequisite notice says to run `/harness-ops:prerequisites` if the `harness-ops` plugin is enabled, where it said installed: an installed but disabled plugin exposes no skills, and `harness-ops` now installs disabled ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.46.11] - 2026-10-03

### Fixed

- Secret detection catches GitHub App installation tokens in the `ghs_<APPID>_<JWT>` format
  GitHub rolls out from 2026-04-27 (about 520 characters, length varies). The new pattern matches
  `ghs_`, a numeric app ID, `_`, and three dot-separated base64url segments, the first starting
  `eyJ` as every JWT header does; the 36-character `ghs_`/`ghu_` form is still detected. The scan
  runs grep under `LC_ALL=C`: in a UTF-8 locale GNU grep took 25 to 60 seconds on a 300 KB line
  against the combined pattern set.

## [0.46.10] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.46.9] - 2026-10-02

### Changed

- **`block-windows-drive-tmp` is registered on `Write|Edit|NotebookEdit`.** The `MultiEdit`
  alternative is dropped from the `hooks.json` matcher, so the guard no longer runs for a tool the
  current tools reference does not list. The registry assertion in the contract test, the hook
  comments, the option description and the README match.
- The shared hook helper's posture comment no longer names a fixed member count.

## [0.46.8] - 2026-10-02

### Changed

- Option titles and descriptions follow the plugin-option-naming convention
  (`docs/conventions/plugin-option-naming/`): each guard's switch is titled `<Guard-name> guard`,
  its companion lists carry the guard's name, every description fits 300 characters of plain text,
  and the detail cut from the longest ones moved to the README's `### Option details`. Options are
  reordered so each guard's lists follow its switch. No key, type or default changed.

## [0.46.7] - 2026-10-02

### Changed

- **The README's hook-behavior notes state our decisions and point at the hooks page.** The guard
  timeout tail, the plugin-bundled GitHub server matcher, the decision not to set `async: true` on
  the three advisory verify guards, and the `node` and `jq` prerequisites are each a decision with
  a pointer to the anchored hooks section, an as-of date and a recheck trigger, and none of the
  page's wording is stored. No guard behavior changes.

## [0.46.6] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.46.5] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.46.4] - 2026-10-01

### Changed

- Dropped citations of the removed topic-docs convention and the `docs/specs` tree.

## [0.46.3] - 2026-10-01

### Changed

- Shared `hooks/hook-utils.sh` resynced from the repository library, the comments beside each `hook::require_jq` call in the hooks and their tests now say the missing-`jq` notice is once per session and agent, and the `cli-flag-verify.sh` comment says the same of the missing-verifier notice (comment wording only, no behavior change).

## [0.46.2] - 2026-10-01

### Fixed

- **`run-guards` no longer counts the body of a quoted-delimiter heredoc toward the substitution cap.** A `cat <<'EOF'` body (also `<<"EOF"`, `<<\EOF`, `<<-'EOF'`) holding more than 256 `$(`, `<(`, `>(` or backtick spellings was refused, though bash expands nothing there. The operator, delimiter and rest of its line still count. An unquoted or expanding heredoc, a heredoc the scan does not model, and any command that names a shell, `eval`, `su`, `env`, `source`, `. file` or `alias` still count whole. `block-root-delete-target` is unchanged and still reads such a body as commands, so `bash <<'EOF'` with a `$(rm -rf /)` body is still refused. The full 10-guard row finishes in about 3 s on a 16,384-character quoted-heredoc body.

## [0.46.1] - 2026-10-01

### Fixed

- **`block-windows-drive-tmp` lets a provable read of a drive-root temp path and a quoted mention through.** A single plain python run (`python`, `python3` or `py`, plain flags only) whose code is its `-c` string or a heredoc on stdin, with nothing after it, and whose every `open(` is a bare read of a plain path (`.read(`, `.readline(`, `.readlines(` or wrapped whole in `json.load(`) no longer blocks, and neither does a `gh issue|pr create|comment|edit`, `git commit`, `git tag`, `echo` or `printf` command that only quotes `open('/tmp/x','w')` or `write_text(` as text. Both reliefs judge the whole unsplit command, so a decoy read followed by `os.system` or `shutil.copy` still blocks, and so does a read inside a pipeline, a second command, a redirect, an argument, a wrapper or another interpreter (`echo "open('/c/tmp/x').read()" | cut -d "'" -f2 | xargs tee`), and any backslash, `$`, backtick, indirection, wildcard import (`from x import *`, which can rebind `open`), unlisted command or read argument that is not a plain path (Ruby's `open('|cmd')`, `%x[cmd]`, `"#{cmd}"`). Replaying the guard's test corpus on `origin/main` fails the 23 cases that expect an allow and none that expect a block. That counts corpus cases, not every command the reliefs allow: a read beside a write to a path assembled at run time through an API the guard does not list is also allowed, as the same write already was without the read.

## [0.46.0] - 2026-10-01

### Added

- **`block-root-delete-target` lets a recursive delete strictly under a user-listed root through.** The new `block_root_delete_target_allowed_roots` option takes comma-separated absolute directories, empty by default, and a target whose resolved real path sits strictly under one is allowed on the same rule as a temp root. Only the user sets it: it is read from the hook's own environment, never from the command text, so a `VAR=...` prefix or a flag grants nothing. The listed root itself and its glob stay refused, and so do a name-prefix sibling, a `..` escape and a symlink that points outside the root. Every other refusal runs before the allowlist and ignores it: a filesystem root, `~`, `$HOME`, a drive root, a UNC share, `--no-preserve-root`, an empty or bare-variable operand and a glob escape. An entry that is relative, empty, UNC, holds a glob character, a line break or a `..` component, or resolves to a filesystem root or HOME grants nothing, and no listed root lets through HOME or a directory holding it. The outside-tree block message names the option.

## [0.45.0] - 2026-09-30

### Added

- **`/guardrails:check` reads whether `node` and `jq` resolve for the guardrails hooks.** The skill is model-invocable, read-only and never installs. `prerequisites.json` now points its `node` row at it and declares `jq`, and the SessionStart `node` notice names it. The `jq` notices in `hook-utils.sh` name `/claude-ops:prerequisites` when the claude-ops plugin is installed.

## [0.44.2] - 2026-09-30

### Fixed

- **`setup` spokes no longer name the git-hook and detection-library sources through the literal plugin-root token.** The token is not substituted in a `context/` file, so the copy source in `install-commit-msg` and `install-pre-commit-content` resolved to nothing. The paths now read `<plugin-root>/lib/...`, and the skill gains a `## Spoke paths` section saying `<plugin-root>` is the plugin root directory.

## [0.44.1] - 2026-09-30

### Fixed

- **`block-dangerous-git` lets read-only git through PowerShell grouping.** A `{}` or `()` group sent the whole command to the fail-closed sink, so `foreach ($d in 'a','b') { git -C $d status; git -C $d log --oneline -3 }` was refused. The sink now passes a command whose every git invocation is a built-in interrogator (`status`, `log`, `show`, `diff`, `rev-parse`, `ls-files`, `remote -v`, `stash list` and similar), optionally behind `-C <path>`. A `-c` override, `--exec-path`, a computed or obscured subcommand, an alias, `fetch`, `grep` and any mutating verb keep the command blocked, and dynamic-invocation, launcher and here-string triggers are unchanged. `scripts/check-guardrails-ps-differential.sh origin/main` shows 19 commands newly allowed, all read-only git, and no other cell moved.
- **The read-only group check refuses an environment write it cannot prove has a plain literal target.** `GIT_PAGER`, `GIT_EXTERNAL_DIFF` and `PATH` turn a read into execution, so a command that writes the environment or rebinds `git` keeps the group blocked. The check reads syntax instead of matching text, so a name built from pieces no longer slips through: `Set-Item`, `New-Item`, `Set-Content` and the other provider cmdlets need plain-literal operands (a path that is computed, held in a variable, splatted or piped in refuses), and an `Env:`, `Function:` or `Alias:` drive path, a `$env:NAME` assignment (alone, in a target list or as a foreach variable), a static `::` call, any method call, `ForEach-Object -MemberName`, a computed call target, a word spliced from quoted parts, a write beside a `Set-Location` or `cd` whose target is computed or piped in, and a function, filter or alias definition, and a native `env` wrapper (`env GIT_PAGER=... git log`) all refuse. `Set-Item -Path ('E'+'nv:') ...` and `$m.InvokeMember(...)` beside `& { git log }` are blocked. Code in a file, and a script block held in a variable and run by a cmdlet, are not read.
- **The PowerShell read-only git test judges `remote` and `stash` by arguments.** Both were listed as mutating stems, so bare `git remote`, `remote -v`, `remote show`, `remote get-url`, `stash list` and `stash show` were refused. Every other `remote` or `stash` form still blocks.
- **The PowerShell sink denial offers the commit form only for a commit and names the PowerShell rewrite first.** The fallback line for an unrecognized trigger leads with the rewrite too.

## [0.44.0] - 2026-09-30

### Added

- **A SessionStart notice warns when `node` is missing.** Every guard launches through `node`, so a host without it enforced nothing silently. A shell-form row now prints a system message and model context at session start when `node` is not on `PATH`. The README Requirements section documents the row.

## [0.43.3] - 2026-09-30

### Changed

- `block-windows-drive-tmp` skips its `cygpath` probe for a command that names no tmp path, removing two process forks from every benign Bash command on Windows.
- `secret-pattern-detection` pre-matches a Windows write target against the environment's temp spellings and adds the `cygpath` drive spellings only after a hit, or when a temp root has no `tmp` or `temp` component, so a write outside temp spawns no resolver process under the default temp roots.
- **Shared library sync: `hook-utils.sh` now adds cygpath spellings of the temp root on Windows shells.** No behavior change off Windows.
- The `block-hook-bypass`, `secret-pattern-detection`, `run-guards` and `coverage-manifest` suites run on Windows: CR-free `jq` output, `hooks.json` opened through `cygpath`, symlink fixtures made real or counted skips, and the 70 KB payload built on stdin.

## [0.43.2] - 2026-09-30

### Fixed

- **`block-hook-bypass` exempts one literal PowerShell write under an exempt root.** `Get-ChildItem | Export-Csv -Path C:\Users\<user>\.claude\plugins\data\<plugin>\out.csv` was refused because the scratch and plugin-data exemption applied on the Bash lane only. A PowerShell command that is exactly one `Out-File`, `Set-Content`, `Add-Content`, `Tee-Object`, `Export-Csv`/`epcsv`, `Export-Clixml` or `>`/`>>` write to one absolute literal destination is now judged by the same roots and symlink confirmation as a Bash redirect. A relative, variable-carried, double-quoted, wildcard or comma-listed destination, any other flag, a second write, and any subexpression, script block, call operator, here-string, comment, `;` or launcher keep the block.

### Changed

- Tests: PowerShell rows pin that a `-match` regex pipeline ending in `Remove-Item -LiteralPath $_.FullName -Recurse` is allowed, that a refusal never names the regex as a path, and that `& "C:\tools\tool.exe" arg` and `function f { Get-ChildItem }; f` are allowed while the same shapes beside `git status` print a `Trigger:` line naming a dynamic invocation and `{}/() grouping`.

## [0.43.1] - 2026-09-30

### Fixed

- **`block-no-verify` blocks a PowerShell env assignment of a hook-manager variable and a same-command git alias carrying a no-verify flag.** `$env:LEFTHOOK=0; git commit -m x` and `Set-Item env:HUSKY 0; git commit -m x` (also `si`, and `-Path`/`-Value` in any order) are refused when the same command runs a `git commit` or `git push`, using the configured hook-manager prefix set. `git config alias.c 'commit -n'; git c -m x` and `git -c alias.c='commit -n' c -m x` are refused: a `git config alias.NAME VALUE` segment is recorded, an inline `-c alias.NAME=VALUE` is read from the invocation, and the aliased command is checked. A `--config-env` alias fails closed. `git config --get`, `--unset` and the other read or remove actions record no alias. An alias defined in an earlier command or a config file is not seen.

## [0.43.0] - 2026-09-30

### Added

- **`block-credential-read` blocks a Bash or PowerShell command whose output is a credential.** It matches `git credential fill` and credential-helper `get`, `gh auth token`, `echo`/`printenv` of a token-shaped variable, and `cat` of `.git-credentials`, `.netrc` or `.env`. Presence checks (`gh auth status`, `test -n "$GH_TOKEN"`) pass. `block_credential_read_enabled` turns it off and `block_credential_read_allow` permits single families.

## [0.42.5] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now carries `hook::file_is_gitignored` and `hook::gitignored_out_of_scope`.** No behavior change.

## [0.42.4] - 2026-09-30

### Changed

- `block-root-delete-target` states its scope in the hook header: friction against accidental or casual root deletes, not a sandbox. The launcher grammar is not widened further without a filed bypass. Converging the walker with `lib/powershell/ps-command.sh` stays deferred, and any future convergence is checked against the delete lane in `scripts/check-guardrails-ps-differential.sh`. No verdict changes.
- `scripts/check-guardrails-ps-differential.sh` compares `block-root-delete-target` in the PowerShell differential, with a delete-lane corpus. The guard tokenizes on its own, and an outside-tree target is judged from one neutral payload cwd for both arms.

## [0.42.3] - 2026-09-30

### Fixed

- **`block-hook-bypass` allows a computed PowerShell call whose target resolves to a single-quoted non-writer literal.** `$p = 'git'; & $p 'status' bare` was refused by the positional-write arm. The arm now skips a call site whose variable resolves to such a literal; an unresolved target stays blocked and no allow token was added.
- **The computed-call positional arm has its own block reason.** It reports form `powershell-computed-positional` with a reason that names the computed call, instead of the cmdlet/redirect message with Write/Edit advice. The telemetry schema lists the new form token.

## [0.42.2] - 2026-09-30

### Fixed

- **The substitution cap no longer counts text inside single-quoted spans ([#4684](https://github.com/melodic-software/claude-code-plugins/issues/4684)).** A Bash command whose issue or PR body quotes `$(`, `<(`, `>(` or backticks in single quotes is no longer refused at 256, because bash substitutes nothing there. Unquoted, double-quoted and heredoc-body substitutions still count. A command naming a shell, `eval`, `su`, `env` or `alias`, or with quoting the scan does not model, counts whole. PowerShell is unchanged.

## [0.42.1] - 2026-09-29

### Fixed

- **`block-windows-drive-tmp` catches inline python `open (` and `getattr(__builtins__,'open')(`.** The inline-python write check required `open(` with no space and no `getattr` form, so a drive-root `\tmp` path opened either way passed. The README row names both shapes and the suite covers them.

## [0.42.0] - 2026-09-29

### Added

- **Node.js on PATH is a declared requirement.** Every hook row launches through `node`, so the README Requirements section names it, `/guardrails:setup check` reports a missing `node` as a FAIL row, and `prerequisites.json` lists it for `/claude-ops:prerequisites`. The README states a missing node's outcome only as far as the Claude Code hooks reference documents it: a hook that cannot start is a non-blocking error for most events, and an exec-form command absent from PATH is not documented. `/guardrails:setup` apply text follows the reconfiguration convention (the scope `claude plugin list` reports, read the command output, observe in the next session).

### Fixed

- **`block-windows-drive-tmp` blocks a drive-root `\tmp` on a usertemp host and judges more `curl`/`wget` shapes.** On a stock Git for Windows host where POSIX `/tmp` is the user temp, `echo x > "\tmp\x"` was allowed. It is now refused. Short-flag clusters (`curl -sSLo /c/tmp/x URL`, `wget -qO /c/tmp/a URL`), `curl --output-dir` destinations and an option after a bare `-O` (`curl -O -o /c/tmp/x URL`) are judged as writes. The usertemp mount fallback needs `usertemp` on the `/tmp` mount's own line. The suite feeds each command to the hook on stdin, so the 9 `/usr/bin` writer cases that were skipped when the payload carried the command in argv now run.
- **`block-root-delete-target` judges a PowerShell delete after a newline or inside a block.** `if (...) { Remove-Item -Recurse -Force C:\ }`, a delete after LF, CRLF or a bare CR, and a delete inside a scriptblock, grouping or `$( )` were skipped and are now judged. A `Remove-Item` whose target is a grouping stays refused in either argument order, and a delete of a bare variable inside a scriptblock (`ForEach-Object { Remove-Item -Recurse $_ }`) is refused like `rm -rf $X`.
- **`$env:NAME\subpath` is no longer refused as a bare variable.** `$env:TEMP\build` (and `${env:TEMP}\build`) gets the answer Bash gives `$TEMP/build`; `$env:TEMP`, `$env:TEMP\` and `$env:TEMP\*` stay refused.
- **The stale-path and skill-reference verifiers rebuild a partly written cache.** A cache another session is still writing, or one a crash cut short, is now a miss instead of a partial list that silently dropped findings. A cache written by an earlier version is rebuilt once, and a cache in an unwritable git directory no longer prints a permission error.
- **The PowerShell classifier keeps one untrusted-reduction flag instead of two, and skips its carriage-return scan for commands with no CR.** No verdict changes: `scripts/check-guardrails-ps-differential.sh origin/main` reports 613 commands and no cell lost. The sink-budget tests are rebuilt on four triggers plus a stuck launcher. An over-block from the earlier here-string and bare-CR release is unchanged and was never named in its entry: a git-free PowerShell command with a trailing-space here-string opener (`@"` then a space) is refused as `herestring-orphan-closer` with no allow token, because the opener is unconfirmed and its `"@` closer at column zero reads as an orphan.

### Changed

- README: `wsl` handling is dated to 0.38.11 and the guards that re-parse a `-c` or wsl operand are the six `block-*` guards, `block-hook-bypass` included; 8.3 temp handling is dated to 0.38.6; the `.work/.gitignore` redirect is no longer attributed to session-flow's procedure; the PowerShell here-string shapes refused with no allow token are listed with their rewrite; the plugin-scoped GitHub MCP matcher is shown; the contributor to-do and tracker state are removed.
- README: the exec-form dispatcher rows are dated to 0.41.3, not 0.41.0, and each fire is stated as two processes, node and then the bash it spawns.
- `/guardrails:setup check` probes the bash `hooks/exec-bash.mjs` resolves, not the Bash tool's own bash.
- `reference/edit-write-guards/PLAN.md` says the "no further process can be removed" floor was shown only for the PostToolUse cold-finding path, and marks the goal an unratified draft pending a human `/performance:goal` run. It also says its census rows and floor line were measured under shell form and not re-measured under exec form, and that no hook or skill reads it.
- Tests: `wsl` regression rows in the `block-hook-bypass`, `block-noncanonical-commit` and `block-convention-violation` suites. `exec-bash.test.sh` accepts the first bash on `PATH` (a Homebrew bash included) as well as `/bin/bash` and `/usr/bin/bash`, and the plugin's resolver test gains the PATH-first cases.
- **Released entries corrected in place, no heading removed.**
  - 0.41.7 keeps only what changed for guardrails, the vendored `hook-utils.sh` optional `prerequisite` notice class.
  - 0.40.0 drops the instruction to measure `RUN_GUARDS_PROFILE=1` on a Windows host and the "this Linux CI checkout" wording, and links #4235 instead of calling it open.
  - 0.38.11 lists all six wsl re-parsing guards and states that `wsl.exe -e bash -c "echo secret > ..."` blocks through `block-hook-bypass` since 0.38.9.
  - 0.38.1 is a changelog-only-bump note; the over-length fail-closed row, parse-once replay and linear tokenizer text moved to 0.38.0, which shipped that code.
  - 0.37.3 is reduced to "Not released as its own version; see 0.38.0."

## [0.41.9] - 2026-09-29

### Fixed

- **Shared launcher sync: `exec-bash.mjs` finds bash on `PATH`, runs through a symlinked path, and names the hook that did not run.** A launch failure prints one stderr line naming the script.

## [0.41.8] - 2026-09-28

### Fixed

- **Hook suites no longer fail when run inside a Claude Code session.** `guardrails-test-helpers.sh` now unsets `CLAUDE_PLUGIN_DATA` and `HOOK_TELEMETRY_SINK` for every suite that sources it. An inherited `CLAUDE_PLUGIN_DATA` latched the levers notice that `block-hook-bypass.test.sh` counts, and the sink's extra output broke two jq counts in `run-guards.test.sh`. Test-only; hook behavior is unchanged.

## [0.41.7] - 2026-09-28

### Changed

- **The vendored `hook-utils.sh` gains an optional `prerequisite` notice class (#4240).** `hook::notice_once` takes it as a
  third argument: the notice latches once per session instead of once per agent, and a renewal keeps its install route
  instead of cutting to the first line. No guardrails hook passes the class, so guard behavior is unchanged.

## [0.41.6] - 2026-09-28

### Changed

- README: a missing-tool skip says it fires once per session and agent, renewed every eighth skip, to both Claude and the user ([#4612](https://github.com/melodic-software/claude-code-plugins/issues/4612)).

## [0.41.5] - 2026-09-28

### Fixed

- hook-utils.sh: `hook::repo_relative_path_to` trims a trailing separator and, on Windows, compares the prefix case-insensitively, then falls back to the caller's own spelling when `cygpath` sends the two sides to different trees. Telemetry `data.file` stays `src/run.sh` instead of the basename ([#4527](https://github.com/melodic-software/claude-code-plugins/issues/4527)).
- **`block-windows-drive-tmp` treats `mkdir.exe` and a quoted `C:/Program Files/Git/usr/bin/mkdir.exe` as writers** ([#4527](https://github.com/melodic-software/claude-code-plugins/issues/4527)). The verb regex required the word to end at a space, so `mkdir.exe` never matched `mkdir` and a space in `Program Files` hid the verb. A path-qualified or `.exe` command word is now a writer. The suite allows POSIX `/tmp` on a host whose `/tmp` is the Git for Windows usertemp mount, and keeps `C:/tmp` blocked. `run-guards.test.sh` preserves fixture paths (`MSYS_NO_PATHCONV`) and shims `git.exe`, the name Git Bash resolves.

## [0.41.4] - 2026-09-28

### Fixed

- **`block-no-verify` honors the PowerShell sink tokens `block_dangerous_git_allow` already names** ([#4252](https://github.com/melodic-software/claude-code-plugins/issues/4252)). The fail-closed sink message told the operator to add `ps-unparsable-<trigger>` to that list. That cleared `block-dangerous-git` and left `block-no-verify` still blocking a mutating shape (`Invoke-Command -ScriptBlock { git reset --hard }`), so the next lever an operator reached for was `block_no_verify_enabled=false`. The same token now blanks the unreadable region in both guards; a visible `--no-verify` beside it still blocks. `herestring-comment-char` still has no token.

## [0.41.3] - 2026-09-28

### Changed

- **The dispatcher rows are exec form on `node`** ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)). Each `run-guards.sh` registration is `"command": "node"` with `hooks/exec-bash.mjs`, the dispatcher script, and that script's arguments in `args`. `exec-bash.mjs` spawns a real bash and forwards stdin and the exit code. On Windows it uses `CLAUDE_CODE_GIT_BASH_PATH` when that file is named `bash.exe`, `sh.exe`, `bash`, or `sh`, otherwise `Git\bin\bash.exe` or `Git\usr\bin\bash.exe`. It does not use `System32\bash.exe`. Bare `bash` with the script in `args` stays illegal. `workflow-resilience-check.sh` is the same exec form, with `--require-true WORKFLOW_RESILIENCE_CHECK_ENABLED` so the default-off checker exits in node before bash starts. Node is the hook parent; bash still sources every guard in one process.

## [0.41.2] - 2026-09-28

### Changed

- **PostToolUse path adjudication no longer starts awk, tr, or cut** ([#4390](https://github.com/melodic-software/claude-code-plugins/issues/4390)). A non-word anchor, including a path that contains `/`, is counted in-process, overlapping starts included. The skip-worktree tag is the first character of `git ls-files -v` after carriage returns are stripped in the shell. A cold finding fire fell from 25 to 19 process creations and execs, and the same fire at that HEAD from 19 to 13. The seven successful execs on the cold finding fire are the shell, the dispatcher, and five git processes. Those five are the check: repo root, the tracked list, HEAD, the deleted-path walk, and the skip-worktree tag. Verdicts are unchanged. The k × S goal is recorded in `reference/edit-write-guards/PLAN.md`.

## [0.41.1] - 2026-09-28

### Changed

- **PostToolUse verifiers reuse a deleted-path set, the tracked-file list, and the plugin index** ([#4390](https://github.com/melodic-software/claude-code-plugins/issues/4390)). `stale-path-verify` stores `git log HEAD --diff-filter=D` under the common git dir, keyed by the HEAD sha, and a later edit at that commit does not walk history. A shallow clone is still the `.git/shallow` file, not a second git process, and a failed walk is not cached. The tracked-file list is reused while the cache is strictly newer than the index. `skill-reference-verify` stores the one manifest jq under the git dir and skips it while every manifest is older than that file. A cold finding fire fell from 38 to 25 process creations and execs, the same fire at that HEAD fell to 19, and a cold no-finding markdown edit from 13 to 9: a fixed-string anchor is matched in-process, and the index is not listed until a candidate asks. Verdicts are unchanged. The verify rows stay synchronous: an async hook's `additionalContext` arrives on the next turn, `claude -p` kills a hook still running at teardown, and these findings are only useful beside the edit that produced them (hooks reference, re-fetched 2026-09-28; the same decision as spelling #4677). Blocking guards stay synchronous. The k × S targets are not set here.

## [0.41.0] - 2026-09-28

### Added

- **`block-root-delete-target` refuses a PowerShell recursive delete of the same
  target classes Bash already refuses**
  ([#4516](https://github.com/melodic-software/claude-code-plugins/issues/4516)).
  `Remove-Item -Recurse -Force C:\`, `ri -r $X`, `Remove-Item -Recurse ''`, and
  `cmd /c rd /s /q C:\` on the PowerShell tool used to exit 0 because the guard
  left on any tool_name other than Bash. It now refuses root, empty, bare-variable,
  and outside-tree targets for `Remove-Item` (aliases `ri`, `rm`, `del`, `erase`,
  `rd`, `rmdir`) with `-Recurse` on any unambiguous prefix (`-r`, `-rec`) or the
  bash-in-PS cluster `-rf`, for `cmd /c` / `cmd /k` `rd /s` and `rmdir /s`, and
  for a pipeline into `Remove-Item -Recurse` with no path. The PowerShell lane
  uses its own tokenizer (backtick escape, backslash literal) and does not load
  `lib/powershell/ps-command.sh`, so it stays off the classifier's sink-attempt
  budget. Existing Bash decisions are unchanged.

## [0.40.2] - 2026-09-28

### Fixed

- **PowerShell here-string reduction refuses five no-token shapes** ([#4683](https://github.com/melodic-software/claude-code-plugins/issues/4683)). A confirmed opener whose prefix carries `'`, `"`, `\`, or a backtick, a `<#` earlier in the command, a column-zero `'@` / `"@` with no confirmed opener, and a CR that is not part of a CRLF pair join `herestring-comment-char` under one reduction-untrusted flag. None of them has an allow token. `classify_git_command` returns 2 when the flag is up even if another sink trigger already fired and git-freedom said no, so a `{` plus a commented opener no longer skips the FLAG-keyed readers. `hook::jq_fields` strips every CR from COMMAND, so bare CR is read from INPUT. A CRLF here-string commit still passes. A verbatim here-string whose body merely names `git` stays data. `block-convention-violation`'s subject scan uses the library opener predicate.

## [0.40.1] - 2026-09-28

### Changed

- **`hardcoded-path-check.test.sh` and `block-windows-drive-tmp.test.sh` host-skip Git Bash path-form cases**
  ([#3683](https://github.com/melodic-software/claude-code-plugins/issues/3683)). The first suite
  probes whether `git rev-parse --show-toplevel` diverges from the bash mktemp spelling. The
  second preserves POSIX command spellings with `MSYS_NO_PATHCONV` and host-skips path-qualified
  `/usr/bin` writer cases when even that payload is rewritten. Linux CI is unchanged.

## [0.40.0] - 2026-09-28

### Changed

- **README names the PowerShell over-blocks and the rewrites that pass** ([#4236](https://github.com/melodic-software/claude-code-plugins/issues/4236)). `& $var script arg1 arg2` (two or more leading positionals, at least one a bare word) is blocked as a file write; call the program by a quoted literal path, or put a flag first. A `foreach { git … }` loop, and any other `{}` / `()` grouping the git guards cannot tokenize, is refused regardless of verb; unroll it into flat `git -C <path> …;` statements. [#4235](https://github.com/melodic-software/claude-code-plugins/issues/4235) lets some interrogation forms through that sink; the rewrite already works.
- **The dispatcher still runs every remaining guard after a block.** A command both `block-no-verify` and `block-dangerous-git` refuse prints both denials, so the operator sees every lever in one turn. The one exception is unchanged: an over-length command (`--max-command-len`) still ends the chain at the first ceiling block (#4528). Stopping the whole chain at the first deny is declined: it would hide the second reason on the dual-sink path this issue recorded.

## [0.39.2] - 2026-09-28

### Fixed

- **`block-windows-drive-tmp` no longer blocks a Bash-tool `/tmp` that already is `%TEMP%`** ([#4251](https://github.com/melodic-software/claude-code-plugins/issues/4251)). On a stock Git for Windows install `/tmp` is a `usertemp` mount of the platform temp (`cygpath -w /tmp` equals `%TEMP%`), so `mkdir -p /tmp/x` was a false positive. One cached probe per hook process: when `cygpath -w /tmp` matches `%TEMP%`/`%TMP%`, or the `mount` line for `/tmp` carries `usertemp`, the Bash command lane skips the POSIX `/tmp` arm. `/c/tmp`, `C:\tmp`, drive-root `\tmp`, PowerShell `/tmp`, and the Write/Edit file-path lane stay blocked. Linux CI's `/tmp` tmpfs has no `usertemp` flag, so the existing OSTYPE=msys fixtures still deny.
- **`curl -o` / `wget -O` destinations are judged.** `curl -sS -o /tmp/x https://example.com` and `wget -O /tmp/a.html https://example.com` exited 0 while `mkdir` and `cp` of the same path exited 2. A dest-flag walker reads `-o`/`--output` and `-O`/`--output-document` (space, `=`, and glued `-oFILE` forms); a URL that merely contains `/tmp` is not a write target.

## [0.38.13] - 2026-09-28

### Changed

- **`block-root-delete-target` records why three launcher lines stay refused** ([#4681](https://github.com/melodic-software/claude-code-plugins/issues/4681)). No verdict moves; the guard header and a pinned test table now carry the decision. Measured on util-linux 2.39.3 and GNU coreutils 9.4, and read against util-linux master:
  - `chrt -r rm -rf /`, `chrt -f rm -rf /` and `chrt rm -rf /`: chrt rejects a non-digit word after a realtime policy before exec ("invalid priority argument" through 2.41, "policy `<name>` requires a priority argument" from 2.42). They stay refused because the same line under `-o`, `-b`, `-i`, `-d` or `-e` runs `rm` from 2.42, where the priority is optional.
  - `runuser -u bob rm -rf /` without `--`: runuser's permuting getopt reads `-rf` as its own option and exits 1. It stays refused because under an inherited `POSIXLY_CORRECT` options end at `rm` and the delete runs.
  - `chroot <dir> rm -rf /`: chroot's `/` is host `<dir>`, so the delete empties `<dir>` and every host directory bind-mounted inside it (a bind-mounted host file was deleted in the measurement). GNU rm's default `--preserve-root` stops only the bare `/` spelling, not `/*` or `--no-preserve-root`.

## [0.38.12] - 2026-09-28

### Fixed

- **`block-hook-bypass` says which target spelling the scratch exemption takes** ([#4118](https://github.com/melodic-software/claude-code-plugins/issues/4118)). On the `cat`, `echo`/`printf` and staged-move lanes the roots line read "A bare target under these roots is exempt", which never said the target must be written out literally. An agent blocked on a project path was offered the temp tree without being told that `$TMPDIR/x` or a quoted path would be blocked too. The line now reads "An unquoted literal target under these roots is exempt: ..., the OS temp directory; a quoted or variable-carried one never is." When the reason line above it already says so (a quoted target, or one holding `$`, a backtick or `~`), the second half is left off. The temp tree is still listed only when the project root is outside it. The exemption itself is unchanged: following a shell variable would mean neutralizing quoting, which would re-block inert prose.

## [0.38.11] - 2026-09-28

### Fixed

- **A `wsl` / `wsl.exe` prefix no longer hides a command from the blocking guards** ([#4242](https://github.com/melodic-software/claude-code-plugins/issues/4242)). `wsl` runs its command line inside a Linux distribution, and no guard read past it, so `wsl git reset --hard`, `wsl.exe -e git reset --hard`, `wsl git clean -fdx`, `wsl.exe -- git push --force origin main`, `wsl git commit --no-verify -m x` and `wsl rm -rf /` all exited 0. `hook::shell_c_operand` now reads a `wsl` command word the way it reads `bash -c`, so the six guards that re-parse a child shell's operand (`block-no-verify`, `block-dangerous-git`, `block-hook-bypass`, `block-noncanonical-commit`, `block-convention-violation`, `block-root-delete-target`) re-parse wsl's command line, and each of those rows exits 2. The README `wsl` scope note owns the current guard list. The grammar is wsl's own, from `src/windows/common/WslClient.cpp` and `src/windows/inc/wsl.h` in microsoft/WSL. A leading distro GUID and a leading `~` are stripped. `-d`/`--distribution`, `--distribution-id`, `-u`/`--user`, `--cd`, `--shell-type` and `--parent-console` take an operand, `--` ends the options, and an option wsl does not run with is stepped over rather than trusted to end the command. Without `-e`/`--exec`, wsl hands the rest of its raw Windows command line to `$SHELL -c`, so the words are rebuilt the way Git Bash builds that line (MSVCRT quoting: a word with whitespace or `"` is double-quoted, every other word is bare). `wsl bash -c 'git reset --hard'` and `wsl git status '&&' git clean -fd` block, and `wsl 'git status && git clean -fd'` is one command word to the distro shell. With `-e`, `--exec` or `--shell-type none` the words are argv, so `wsl -e git commit -m 'a; git reset --hard'` stays allowed. On the PowerShell tool `wsl` joins `Start-Process`, `pwsh` and `cmd` as a launcher, so `wsl.exe -e git reset --hard` reaches the fail-closed sink and blocks, and `ps-unparsable-launcher` in `block_dangerous_git_allow` covers it too. `wsl echo hi`, `wsl git status`, `wsl --list --verbose` and a bare `wsl` stay allowed. Only `block-windows-drive-tmp` and `block-exported-msys-pathconv` do not re-parse a `-c` operand. `block-hook-bypass` has re-parsed it since 0.38.9 ([#4243](https://github.com/melodic-software/claude-code-plugins/issues/4243)), so `wsl.exe -e bash -c "echo secret > …"` blocks.

## [0.38.10] - 2026-09-28

### Fixed

- **The PowerShell launcher block names a form that passes.** The `ps-unparsable-launcher`
  trigger line said only "run the program directly": it now gives the in-session forms, the
  launched command itself (`git status`, not `pwsh -Command 'git status'`) and, for a repo
  script, `Set-Location <dir>; & ./<script>.ps1`, so a retry is one correction rather than a
  loop. A README scope note records the working shape for a repo script under PowerShell:
  in-session on the PowerShell tool, and `pwsh -NoProfile -NonInteractive
  -WorkingDirectory <dir> -Command "& ./<script>.ps1; exit $LASTEXITCODE"` where only Bash is available, with
  why `pwsh -File` from another directory fails its relative `Import-Module`, and the declared
  gap that the Bash lane does not parse inside a `-Command` string (#4261).

## [0.38.9] - 2026-09-28

### Fixed

- **`block-hook-bypass` re-parses a child shell's `-c` operand** ([#4243](https://github.com/melodic-software/claude-code-plugins/issues/4243)). Moving a write one level into `bash -c` / `sh -c` hid it: `bash -c 'echo secret > a.txt'`, `sh -c 'echo secret > a.txt'` and `bash -c 'cat > a.txt <<EOF …'` exited 0 while the same text at the top level exited 2, and a sibling guard in the same process already read `bash -c 'git reset --hard'`. Because `secret-pattern-detection` runs only on the file tools, that one move also skipped the secret scan. The guard now calls `hook::shell_c_operand` from its segment callback and records the operand's segments after the shell's own, the way `block-dangerous-git`, `block-no-verify`, `block-noncanonical-commit` and `block-convention-violation` already do, so every lane (cat and echo/printf redirects, inline python, the staged write-then-`mv`) judges them. Nested shells are followed. `bash -c 'git status'`, `bash -c 'echo x > /dev/null'`, `bash -c 'sort a > out'` and quoted prose naming `bash -c 'echo x > f'` stay allowed. `block-windows-drive-tmp` still does not re-parse a `-c` operand, which the README now states.

## [0.38.7] - 2026-09-27

### Fixed

- **`block-root-delete-target` unwraps `sg`, `setpriv`, `prlimit` and `systemd-run`, and reads more launcher spellings** ([#4685](https://github.com/melodic-software/claude-code-plugins/issues/4685)). Each row below was a recursive delete of `/` that exited 0, and each now exits 2 with or without a payload `cwd`:
  - `sg root -c 'rm -rf /'` and `sg root 'rm -rf /'`. sg runs the one word after the group (or after `-c`) through `sh -c`, so that word is re-parsed like `su -c`'s. `sg root rm -rf /` runs `rm` alone and stays allowed. `sg -` starts from the user's home, like `su -`.
  - `setpriv --reuid=0 rm -rf /`, `prlimit --nofile=10 rm -rf /` and `systemd-run rm -rf /`. Their own options are stepped over, and the ones that take an operand take it. prlimit's resource limits bind only when attached (`--nofile=10`), so `prlimit -n rm -rf /` is read as `rm -rf /`.
  - `env --spl='rm -rf /'`. Every prefix of `--split-string` is split and judged, and the plain reading still runs. `env -a` / `--argv0`, `--env0-from` and `--quoting-style` are judged as taking their operand too.
  - `nsenter --t 1 rm -rf /*`. An ambiguous long-option prefix is now judged as taking an operand when any candidate takes one, in addition to the plain reading. The real launcher rejects an ambiguous prefix outright.
  - `POSIXLY_CORRECT=1 su -s env x su -s env x rm -rf /`. su's and runuser's argv are also read the way getopt reads them under `POSIXLY_CORRECT`, which a command can inherit without showing it: options end at the first non-option, so a later `-s env` is an argument.
  - `sudo -R /mnt rm -rf /`, `sudo --chroot /mnt rm -rf /`, `sudo -Eu bob rm -rf /` and `sudo --us bob rm -rf /`. These were declared gaps. Each is now judged both as a flag and as taking the next word, and blocks if either reading does, so `sudo -R rm -rf /` stays refused. sudo's `-a` and `-c` are read the same way.

  `sg root -c 'ls /'`, `setpriv --reuid=0 ls`, `prlimit --nofile=10 ls` and `systemd-run ls` stay allowed. Replaying the 989 Bash commands the guard suites send, plus these rows, through `main` and this version (without and with a git-checkout `cwd`) found no command `main` refuses that this version allows. The new launchers go through the same depth, reading and deadline budgets. A relative operand under `systemd-run` is still judged from the payload `cwd`, although a service unit runs from `/` unless `--scope`, `-d` or `--working-directory` says otherwise.

## [0.38.6] - 2026-09-27

### Fixed

- **`block-hook-bypass` exempts an 8.3 short-name spelling of a temp path on Windows.** On a volume that generates short names, `TEMP`, and so the harness scratchpad, is spelled `C:/Users/<user>~1/...`, and the guard refused every `~` before the temp compare ran, so the temp default never fired for the path agents receive. A `~` is now accepted in a component of the 8.3 shape (`NAME~N`, `NAME~N.EXT`) on msys, cygwin and win32 hosts, at the temp default only. The target must match a temp candidate's raw spelling, normalized the same way and case-folded, so a miss spends no resolver process. It must then resolve to a path that passes the strict normalizer and sits under a resolved temp root. Still blocked: a short component nothing backs (a nonexistent `name~9` keeps its `~` after resolution), an 8.3 alias of a junction out of temp, a temp-rooted project, no project root, a leading `~`, `~user` and `~+`, `x~` and `a~b` components, an 8.3 path outside temp, and a `~` target that only a configured scratch root would match. Quoted, escaped and opaque operands stay refused, and on POSIX nothing changes. Resolves [#4678](https://github.com/melodic-software/claude-code-plugins/issues/4678).
- **The staged-move detector treats a short and a long spelling of one file as one path.** Once an 8.3 redirect is exempt, `jq . a > <8.3 temp>/x && mv <long temp>/x src/a.py` names one file two ways. The reverse spelling was already open. On Windows, when the lexical compare misses and either side carries a `~`, both are compared on their resolved forms. Both directions block.
- **`secret-pattern-detection`'s temp decline widens on the same spelling.** A `Write` to an 8.3 temp path is declined when the Bash redirect is exempt: the target must match a temp candidate's own spelling, and its resolved form must be fully expanded and under temp. Everything else about the decline is unchanged.

## [0.38.5] - 2026-09-27

### Fixed

- **setup:** the reconfigure scope caveat now gives the measured reason to pass the scope
  `claude plugin list` reports: a rerun at another scope adds a second install record there and
  enables the plugin at that scope, while the value itself always lands in user settings. It no
  longer says the write lands at a scope that does not load. The advice is unchanged.
  It also says a rejected `--config` value prints a warning yet exits 0, so read the output (#4651).

## [0.38.4] - 2026-09-27

### Fixed

- **`block-dangerous-git` refuses a PowerShell command it still cannot read once the sink-attempt budget is spent** ([#4682](https://github.com/melodic-software/claude-code-plugins/issues/4682)). With `ps-unparsable-*` allow tokens set, each round blanks one granted sink shape and re-reads the rest. After five rounds the guard used to exit 0 with the remainder unread, so a command carrying five sink triggers and `git reset --hard` passed under all five tokens. So did a granted shape whose blanking changes nothing, which spends every round on itself: `$a=& 'git reset --hard'` under `ps-unparsable-dynamic-invocation` alone. It now exits 2 (form `powershell-unparsable-budget-exhausted`), and no allow token clears it. Without tokens nothing changes, because the first unreadable shape is refused before any round runs.
- **`block-convention-violation` and `block-noncanonical-commit` refuse a commented here-string opener whatever trigger fired first.** Both refused only when the recorded trigger was `herestring-comment-char`, a name the classifier sets only when no other trigger fired. A commit whose opener line carried a `#` behind a `{` or an `iex` was reported under that other trigger, and both guards deferred. They now test the opener flag itself. A git-free command with a commented opener and a `{` is refused too, the same accepted over-block as the plain commented opener.

## [0.38.3] - 2026-09-27

### Fixed

- **A Bash or PowerShell command with thousands of substitutions no longer runs the guard row past its 60-second `timeout`** ([#4684](https://github.com/melodic-software/claude-code-plugins/issues/4684)). A `PreToolUse` command hook that times out does not block the tool call ([hooks: Timeouts](https://code.claude.com/docs/en/hooks#timeouts)). `echo` followed by 2,339 `$(: rm)` stays under every per-command cap, and it took 65 s through the row on Windows (30 s on Linux). Now `run-guards.sh` counts the command's substitutions before it sources the first guard and refuses (exit 2) past 256, which the row passes as `--max-substitutions 256`. The count is text-only and costs about 1 ms on a 16 KB command: each `$(` (including `$((`), `<(` and `>(` counts as one, backticks count in pairs, and quoting is ignored. A payload the dispatcher could not prime (one with a NUL in it) is counted whole. Both measured payloads are now refused in 39 ms. A command at the cap takes 1.2 s through the row, or 3.1 s with eight busy loops on four cores. The guard suites' largest command holds 40 substitutions. A command at or under the cap runs through the guards exactly as before.

## [0.38.2] - 2026-09-27

### Fixed

- **`hardcoded-path-check` now scans `NotebookEdit` cell source.** It read the target from `tool_input.file_path`, which `NotebookEdit` never sends (it sends `notebook_path`), so every `NotebookEdit` passed unscanned. The notebook path now gets the same project scope, allowlist, and gitignore exemption as a `Write`; `file_path` is read only when `notebook_path` is empty. The dispatcher primes `notebook_path` for this guard. The shared test helper's `NotebookEdit` payload now builds the real `notebook_path` shape, and the two PostToolUse cases that fed it to guards whose rows never match `NotebookEdit` are removed.

## [0.38.1] - 2026-09-27

### Changed

- Changelog-only bump with no code change. The over-length fail-closed row, the linear tokenizer and the
  parse-once replay for [#4528](https://github.com/melodic-software/claude-code-plugins/issues/4528)
  shipped in 0.38.0.

## [0.38.0] - 2026-09-27

### Changed

- **`block-hook-bypass` prints what the blocked agent can act on, and nothing else**
  ([#4679](https://github.com/melodic-software/claude-code-plugins/issues/4679)). A block printed about
  1,400 characters on stderr: the verdict, the Write/Edit remedy, advice to write under
  `block_hook_bypass_scratch_roots`, the operator lever list, and a scope note listing the write forms
  the guard does not inspect. The agent cannot use the lever list, the scratch-root advice was wrong on
  the PowerShell and python lanes (neither consults a scratch root), and the scope note handed every
  reader the list of unchecked forms. stderr is now:
  - On the `cat`, `echo`/`printf` and staged-move lanes: the verdict; the Write/Edit remedy; one line
    saying why the target was not scratch-exempt (a quoted or escaped target, a relative target after a
    directory change or with no known cwd, a target holding `$`, a backtick, `~` or a glob, no root
    configured and no project root, a temp-rooted project, a target outside every root, or one that
    resolves outside it); the roots that exempt a bare target in this session, when any applies,
    including the temp tree and the plugin data directory; and "If Write or Edit is refused for this
    path, stop and tell the user; the operator can add a root with `block_hook_bypass_scratch_roots`."
    The staged-move lane says "move destination" where the others say "target".
  - On the PowerShell and python lanes: the verdict, the Write/Edit remedy, and "If Write or Edit is
    refused for this path, stop and tell the user; this guard's switches are operator-only."
  - On every lane, a last line pointing the operator at the guardrails README. It stays until a human confirms
    interactively that an exit-2 `PreToolUse` `systemMessage` renders.
- **The operator levers moved to one `systemMessage` per session and agent.** They were on stderr and on
  a `systemMessage` on every block. The notice now fires on the first block of a (session, agent) pair,
  latched by `hook::notice_once`, and this guard declines that latch's every-8 renewal. It lists the
  levers narrowest first and says the guard is a deterrent over one command string, not a sandbox,
  with the README as the list of what it does not inspect. `hook-utils.sh` is unchanged, so the other
  guards' notices still renew. Without `jq` the guard allows before it could block, so the latch is not
  spent on a run that never delivered it.
- Exit code 2, the verdict text, the telemetry `form` strings and every pinned block are unchanged.
- hook-utils.sh: `hook::bash_parse_segments` splits a command in time linear in its length. It took one `${cmd:i:1}` per character, and bash measures the whole string on each of those, so a parse was quadratic: 1.27 s for a 10,000-character heredoc under en_US.UTF-8 against 84 ms now. The command is split in 4096- and 64-byte blocks under the C locale, and the caller's `LC_ALL` is put back afterwards. Every segment it reports is byte-identical to before under en_US.UTF-8, C.UTF-8 and C. The parse is also reachable as `hook::bash_parse_segments_uncached`, for a dispatcher that shares one parse across the hooks of an event ([#4528](https://github.com/melodic-software/claude-code-plugins/issues/4528)).

### Fixed

- **The "`systemMessage` is discarded on exit 2" claim is gone** from the README, the hook's comments and
  its suite. The hooks reference says Claude Code "still reads any valid JSON output on stdout" on exit
  2, and lists `systemMessage` as a "Warning message shown to the user", with no `PreToolUse` exception
  ([hooks: Exit code 2](https://code.claude.com/docs/en/hooks#exit-code-2), fetched 2026-09-27).
  `docs/conventions/hook-observability/README.md` is corrected to match and admits this notice to its
  carve-out list.
- **A long Bash or PowerShell command no longer runs the guard row past its 60-second `timeout`**
  ([#4528](https://github.com/melodic-software/claude-code-plugins/issues/4528)). Claude Code cancels a
  command hook at its `timeout`, and on `PreToolUse` a cancelled command hook does not block the tool call
  ([hooks: Timeouts](https://code.claude.com/docs/en/hooks#timeouts)), so a long enough command passed every
  guard on the row unchecked. On `main` the row took 7.23 s for a 10 KB heredoc and 12.6 s for 16 KB, and a
  ~70 KB one was still running at 120 s. Now it takes 132 ms, 203 ms and 64 ms.
  - The row passes `--max-command-len 16384` to `run-guards.sh`. That is the `MAX_COMMAND_LEN` ceiling above
    which five of its guards already refuse a command unread. Past it, the chain ends at the first guard that
    blocks, which is `block-no-verify` at the head of the row, before any guard tokenizes the command.
    Before, the dispatcher ran the other eight guards after that block, and the three with no ceiling that
    tokenize (`block-hook-bypass`, `block-noncanonical-commit`, `block-convention-violation`) each spent about
    44 s of a 70 KB run tokenizing the whole command only to add a reason. Each guard keeps its kill switch: with `block-no-verify` disabled,
    `block-dangerous-git` blocks next. At or below the ceiling every guard still runs and every reason still
    shows. `run-guards.test.sh` holds the row's value equal to each guard's `MAX_COMMAND_LEN`.
  - The event's command is tokenized once. Six guards on the row parse the same string; the first parse is
    recorded and replayed to the other five, `HOOK_SEG_*` arrays included. A parse that a guard cut short with
    `exit` is not kept, and a callback's re-parse of a substring is never cached.
  - hook-utils.sh: the tokenizer is linear in the command's length (see Changed).

## [0.37.3] - 2026-09-27

Not released as its own version; see 0.38.0.

## [0.37.2] - 2026-09-27

### Changed

- **`setup` probes `jq` at load time.** The `command -v jq` check runs as pre-computed context, so
  `check` reads the result instead of making a Bash call. The FAIL rules are unchanged, a
  policy-disabled injection falls back to the Bash probe, and any post-remediation re-check
  still probes live.

## [0.37.1] - 2026-09-27

### Fixed

- **The GitHub MCP write lane now covers a plugin-bundled GitHub server.** Claude Code names that server's tools `mcp__plugin_<plugin>_github__<tool>`, which the anchored `^mcp__github__(push_files|create_or_update_file)$` matcher never matched, so `secret-pattern-detection` and `hardcoded-path-check` let those writes through unscanned. The matcher now admits the scoped segment, and both guards route the scoped names into their MCP lane (widening the matcher alone would have fired the hook only for it to skip the call). `delete_file` stays uncovered in both shapes.

## [0.37.0] - 2026-09-26

### Added

- **`block-root-delete-target` refuses a recursive `rm` with an empty operand.** `rm -rf ""`, `rm -rf ''` and `rm -rf "" build` now exit 2 (form `empty-operand`). An empty word there is a path that failed to build. `rm -rf` with no operand, and `eval rm -rf ""` (eval joins it to no operand), stay allowed.
- **It refuses a bare variable operand** (form `bare-variable`): an operand made of expansions and nothing else, such as `$X`, `${X}`, `"$X"`, `"$X/"`, `"$X/*"`, `"$X"/*`, `$1`, `"$@"`, `$X$Y`, and every `${...}` form (`${X:-...}`, `${X?}`, `${X%/}`, `${!X}`, a substring), also when trailing nameless segments follow it (`"${X:-/}"/*`, `"${X%/}/"`, `"${X:-/}/."`) or a glob or dots directly follow it (`"${X:-/}"*`, `"${X:-/}"[a-z]*`, `"$X"*`, `"${X:-/}".*`), with or without a payload cwd. A nested `${...}` is one unit judged by its outermost operator, so `"${X:-${Y:-/}}"/*` is refused, and a `${` that never closes is refused. Unset or empty, such an operand reaches the working directory or a root. Only `${X:?...}` (`"${X:?}/"`, `"${X:?${Y}}"/*`, which abort on an empty value too) and a path that goes on past the expansion (`"$X/build"`, `"$X"-build`) stay allowed. The git toplevel lookup runs under `timeout` for the time left, like the batched resolvers, and refuses when it runs out: a stalled git had carried the hook past its timeout.
- **It refuses a target outside the session's allowed roots** (form `outside-tree`) when the payload carries an absolute `cwd`. A target must resolve under the git toplevel of the payload cwd, or strictly under a temp root (`TMPDIR`, `TMP`, `TEMP`, `/tmp`, `/var/tmp`) or the payload `scratchpad_dir`, which counts only when it sits strictly under a temp root. A temp root itself, its glob (`/tmp/*`), and the scratchpad itself are refused. `~`, `$HOME` and `${HOME}` prefixes expand from the hook's HOME for this arm, and `~name` is refused. A literal `cd` / `pushd`, `env -C` and `sudo -D` add a directory the delete may run from, judged against the same cwd tree, so `cd / && rm -rf *` and `cd <other checkout> && rm -rf x` are refused, and a relative operand must stay inside from every such directory. A cd whose target globs is followed to its one match (`cd q? && rm -rf k/`); with no match or several, a relative operand after it is refused. Unquoted braces are expanded the way bash expands them and every alternative is judged as its own operand, so `rm -rf {/c,x}` and `rm -rf {..,x}/y` are refused; a sequence (`{1..3}`), more than 64 alternatives, a partly quoted brace (`"$X"/{a,b}`), and a word over 4096 bytes or with more than 128 braces are refused (form `brace`), and a quoted brace is literal. A glob before the last component is expanded one component at a time against the filesystem, and each match is judged as a literal path (a `$` or bracket in a matched name is not read again), so a link it passes through is followed (`rm -rf */*`, `rm -rf q?/k/`); with no match the literal directory in front of the glob is judged (`/c/Users/*/.claude` is refused), and every glob operand is also judged as its own literal text, which is what bash passes when nothing matches (`rm -rf [b]/k/`). A `..` after a glob is refused. An operand ending in `/` is resolved whole, because rm then follows a symlink; the symlink matches of a `*/` glob are judged by where they point. Each parent is resolved physically (`realpath -m`, with a lexical fallback), a `\\?\C:\` device prefix is read as the drive path, and on Windows the /tmp mount, drive spellings and 8.3 short names compare as one directory.

### Changed

- An operand the guard cannot place is left alone rather than guessed: any expansion other than a leading `~` / `$HOME` / `${HOME}` (`"$X/build"`, `$X/{a,b}`, and a typed name holding a literal `$`), a drive-relative `C:foo`, and a relative operand after a directory change it cannot follow (`cd "$d"`, `cd -`, `popd`, a `su -` or `sudo -i` login shell). A relative operand after a relative `cd` while CDPATH is set (inherited, a prefix on the cd, assigned, exported, or through `env CDPATH=...`) is refused instead, because the command itself chose where CDPATH points.
- Without a payload cwd the outside-tree arm is skipped, and a cwd outside any git work tree allows only temp and scratchpad targets. A git that fails leaves the directory with no tree, so relative targets are refused.
- The judgment is bounded so it cannot outrun the hook timeout, which fails open: past 32 directories (counting the starting one), 512 directory-and-target pairs, 256 glob entries in total across all the levels of one glob (files count too), 25 seconds of wall time from the moment this check first has work (an operand to judge, a brace or glob to expand), or 50 seconds of the hook's whole run once it has, the guard refuses. On a heavily loaded Windows host an everyday `rm -rf ./build` took 4 to 8 s end to end, and under three concurrent suites a 12 s bound refused ordinary deletes; 25 s leaves about three times that, and 50 s keeps the whole run 10 s under the 60 s timeout the dispatcher shares, with this guard last in the chain. A command it has nothing to judge is never timed, so a slow but harmless parse behaves as before. An operand with a newline in it is refused, and an unexpected error while judging refuses instead of exiting 1. Trailing nameless segments are stripped in one pass over the operand, so a 16 KB operand of `/*` segments behind a `${X}` is judged in seconds rather than running past the hook timeout. A trailing `*/` glob reads entry names before testing any of them and refuses past 256 entries, so the same glob over a temp directory of 50,000 entries refuses in seconds (form `too-many-glob-entries`, which names the entry cap). An operand longer than 4096 bytes (PATH_MAX) or with more than 128 path separators is refused before any scan (form `operand-too-long`). The batched `realpath` and `cygpath` calls run under `timeout`, bounded by the time left, and refuse when it runs out: `realpath -m` over one path of 2,000 missing components took 90 s on Windows. Where `timeout` is absent (stock macOS) such a call cannot be cut short; the clock is checked on both sides of it, and the operand caps keep one call short. A NUL byte in the payload `cwd` or `scratchpad_dir` refuses a recursive delete there is to judge and leaves every other command alone (so `ls` passes); a NUL byte in the command itself still refuses every call.
- Refused although harmless, known false positives: a single-quoted `'$X'`, `~-`, `cd sub && rm -rf ../x`, `(cd ..) ; rm -rf build`, `env -C /opt true; rm -rf build` (a launcher's directory is treated like a cd), `cd <worktree> && rm -rf .work/x` from another checkout's cwd, a glob over a directory of many files, and a backslash-escaped brace.
- `.cwd` joins this guard's primed payload fields. `.scratchpad_dir` is read in a second extraction only when a target needs judging, so the dispatcher cache still answers every other Bash call.
- PowerShell `Remove-Item -Recurse` and `rd /s` are still not covered; tracked in [#4516](https://github.com/melodic-software/claude-code-plugins/issues/4516).

## [0.36.11] - 2026-09-26

### Changed

- hooks.json: the Write/Edit and Bash/PowerShell PreToolUse rows run `exec bash "${CLAUDE_PLUGIN_ROOT}"/hooks/run-guards.sh ...` instead of `bash ...`, as the PostToolUse rows already do: under a `sh -c` wrapper (Linux, macOS) bash replaces the shell instead of running as its child, one process fewer per call.
- hardcoded-path-check.sh: one `git rev-parse --is-inside-work-tree --show-toplevel` answers both the work-tree test and the toplevel the repo-path branch needs, instead of two git processes. Same verdicts inside and outside a work tree, in a bare repo and inside `.git`.
- hardcoded-path-patterns.sh: `hpp::scan_text`'s pre-filter first checks the content in the shell, under the C locale, and starts its two `grep` processes only when that check cannot decide. It answers "clean" only where the greps would: the OS-path literals are a byte-substring test, and the project-root segment is compared with ASCII case folding only when the content and the segment are both ASCII and the segment holds no newline. Non-ASCII content still goes to `grep -Fi`, whose locale folding is wider. On a clean ASCII Write or Edit the guard starts no `grep`. A readonly `LC_ALL` skips this check and the greps decide, and restoring a caller's `LC_ALL` that names a locale the host lacks no longer prints a setlocale warning.

### Fixed

- hardcoded-path-patterns.sh: a project root whose last path segment starts with `-` (`-foo`, `-e`, `--help`) was handed to `grep -qFi` and `grep -nFi` as an option instead of a pattern. `grep` errored or printed its usage, so a write carrying that project's own absolute path passed clean, or `--help` turned grep's usage text into a false violation. Those greps now take `--` before the pattern.

## [0.36.10] - 2026-09-25

### Fixed

- secret-pattern-detection.test.sh: the D1 seam width cases check that the library's Linux resolver (which the seam runs under a forced Linux OSTYPE) spells the /tmp seam dirs as given, instead of checking realpath. On Windows Git Bash that resolver's `cd -P` follows the /tmp mount, so the pair now skips there with a stated reason instead of failing; on Linux a failed check is a failure rather than a skip. Test-only; no hook behavior change.

## [0.36.9] - 2026-09-25

### Fixed

- **`block-root-delete-target` resolves the command word through `taskset` and the rest of the util-linux launcher family.** `taskset 1 rm -rf /` returned 0, because an unlisted launcher ended the walk with its own name read as the command word. Now unwrapped, each with the option grammar its upstream source declares: `taskset` (the mask), `chrt` (the priority, only when all digits), `flock` (the lock file, none under `--fd`, and its `-c` / `--command` operand re-parsed as a command), `unshare`, `nsenter`, `numactl` and `chroot` (NEWROOT). `chroot /mnt rm -rf /` is refused although it deletes `/mnt` on the host, a known overblock.
- **`runuser` is read the way its getopt reads it.** `runuser -c 'rm -rf /'` returned 0. runuser's getopt permutes, so its options may sit anywhere before the first `--`: every `-c` / `--command` / `--session-command` operand is parsed as a command, and with `-u` its non-option words are the command, so `runuser rm -u bob -- -rf /*` and `runuser -mu bob -- rm -rf /` are refused. Long options match on any unique prefix, and an option's operand is never mistaken for an option (`runuser --white -u,PATH bob -c '…'`).
- **su parses every `-c`-like operand, not only the first.** `su bob -c true -c 'rm -rf /'` returned 0, because su runs the last `-c` and the guard read the first. su's `--command` and `--session-command` also match on any unambiguous prefix now, and an operand attached to `-c` (`su -c'rm -rf /'`, one word `-crm -rf /`) is parsed too.
- **`--` no longer hides a launcher's positional.** For every launcher that takes a positional ahead of the command (`taskset`, `flock`, `chroot`, `chrt`, `timeout`), the word after `--` is still that positional, so `timeout -- 5 rm -rf /` is refused; chrt's priority must be all digits and timeout's duration must start like a number, so `timeout -- rm -rf /` stays refused.
- **Launcher long options match on any unambiguous prefix** (`flock --wa 5`, `nsenter --ta 1`, `timeout --k 1`), except sudo's, and a short cluster ending in an operand-taking letter takes the next word as getopt reads it (`flock -nw 1`, `chrt -dT 1000`); that reading is judged beside the plain one in every segment, so `nice --adj rm -rf /` stays refused, and past 256 such readings in one command the guard refuses rather than judging one reading only. A `-s` / `--shell` naming a program that is not a shell is judged as the command (`su root -s /bin/rm -- -rf /`), `-c -- '…'` is read as `-c '…'`, a `-c` operand of exactly `--` hands the next word to the shell (`su root --com=-- 'rm -rf /'`), a word runuser rejects is never its command word, flock's `-c` after `--` and its lock file is parsed, and timeout's duration after `--` is read in strtod's shape (`+5`, `' 5'`, `inf`).
- **Launcher, child-shell and eval nesting is capped at 24 levels, and past it the guard refuses.** Each level re-enters the parser, and 120 nested `runuser -u bob --` exhausted bash's stack inside the block's telemetry, so the BLOCKED message printed and the process exited 0; deeper nesting died on SIGSEGV. Nested evals are also charged to the tokenizing budget, so `eval` repeated hundreds of times refuses in seconds instead of outrunning the hook timeout, and every nested segment a launcher, child shell, eval or resolved walk re-enters is counted for the whole command, so past 1,024 the guard refuses rather than letting readings that double per level (`runuser -u x -s env --` nested 25 deep) outrun it.
- **Still declared gaps, all in sudo:** `sudo -R` / `--chroot`, a short cluster ending in an operand-taking letter (`sudo -Eu bob`), and an abbreviated long option (`sudo --us bob`). Reading them correctly changes how sudo lines refused today are read (`sudo -R rm -rf /` would take `rm` as the chroot directory), and this guard only adds refusals.

## [0.36.8] - 2026-09-25

### Changed

- hooks.json: the five PostToolUse verifier rows run `exec bash "${CLAUDE_PLUGIN_ROOT}"/hooks/run-guards.sh ...` instead of `bash ...`, so a `sh -c` wrapper replaces itself with bash instead of forking it: one process fewer per call where Claude Code runs the row through `sh` (Linux, macOS). Under a bash wrapper nothing changes.
- hook-utils.sh: `hook::_fast_fields` also answers a `.key` or `.key.sub` filter followed by `// false | tostring` without jq: an absent or null value gives `false`, a boolean gives `true` or `false`, a string itself. Same values as jq's; a number, array or object still goes to jq.
- skill-reference-verify.sh: the plugins-root gate runs before the payload read, so an Edit or Write outside a marketplace repo no longer starts jq for the `structuredPatch` filter the builtin parser cannot answer. Same output. With the builtin `replace_all` read above, the PostToolUse verifiers start no jq on a `.md` edit there.
- hook-utils.sh: the builtin JSON parse (`hook::_fast_file_path_to`, `hook::_fast_fields`, `hook::json_compact_to`) runs in the C locale and puts the caller's `LC_ALL` back afterwards. Under a UTF-8 locale bash split and scanned the payload one multibyte character at a time, and the cost grew faster than the payload; under C it is a byte walk. Every answer is still proven equal to jq's or handed to jq. A raw C1 character (U+0080 to U+009F) in a string is now proven by the builtin parse instead of sent to jq.
- hook-utils.sh: `hook::buffer_stdin_to` validates an object payload that the builtin JSON skeleton accepts without spawning `jq -e .`; any other payload still goes to jq.
- hook-utils.sh: `hook::begin` reads the file path from the payload it already buffered, through the new `hook::read_file_path_to`, instead of piping it through a capture subshell to `hook::read_file_path`, and takes the raw path with the new `hook::raw_file_path_to`. `hook::read_file_path` and `hook::raw_file_path` keep their print forms.
- hook-utils.sh: `hook::repo_relative_path_to` looks for `cygpath` only on a Windows bash (`OSTYPE` msys, cygwin or win32). Elsewhere the lookup always missed and probed every `PATH` directory, which on WSL includes the `/mnt/c` entries. Windows behavior is unchanged.
- hook-utils.sh: `hook::read_file_path_uncached_to` and `hook::repo_root_uncached_to` name the bodies behind `hook::read_file_path_to` and `hook::repo_root_to`, for a dispatcher that caches in front of them.
- run-guards.sh: the file path and the repository root are resolved once per event and served to every guard from then on (`hook::read_file_path_to` and `hook::repo_root_to` are cached in front of their uncached twins, keyed on the payload, the project dir and the scope setting, or on the working directory and the hint). `cli-flag-verify.sh`, `skill-reference-verify.sh` and `stale-path-verify.sh` read the path with `hook::read_file_path_to` on their buffered payload, so a Markdown Write or Edit runs one realpath and one `git rev-parse` instead of three each. Every guard's verdict is unchanged.
- run-guards.sh: a field a guard reads outside the primed set is added to the event's field cache once jq has answered it cleanly (status 0, no NUL), so `stale-path-verify.sh` reads `replace_all` from the jq that answered `skill-reference-verify.sh` instead of starting its own.
- hook-utils.sh: on Linux, `hook::physical_path_to` and `hook::_physical_prime` read a physical path with `cd -P` in one subshell (the new `hook::_physical_builtin_to`) instead of starting `realpath`, when every path is absolute and is an existing directory or an existing file that is not a symlink. Any other path, and every path on Git Bash and macOS, still goes to realpath. The answer is realpath's.
- stale-path-verify.sh: the code-span scan, the Edit reconstruction's token set, its anchor lines and its recovered context are computed with shell builtins when the text is printable ASCII and whitespace, instead of `grep`, `sed`, `sort` and `head` pipelines (up to nine processes on a Markdown Edit). Text with any other byte still goes through the pipelines. The candidate paths, and so every finding, are unchanged.
- hook-utils.sh: the builtin JSON skeleton finds a raw control byte and an invalid escape with one regex search each instead of glob scans and escape deletions, and the key walks in `hook::_fast_file_path_to` and `hook::_fast_fields` take a key's text from its split part when no escape was rewritten in it, instead of slicing the whole payload for every short string. Same verdicts and values; a large payload parses in about half the time.
- hook-utils.sh: the builtin JSON skeleton checks the grammar with a few whole-string rewrites instead of one regex match per token, and looks for an invalid escape and a raw control byte with one search over the whole payload instead of one per string. Same verdicts; a small hook payload parses in about a fifth of the time. A payload whose structure outside strings runs past 8192 characters now goes to jq instead of through the builtin walk.
- stale-path-verify.sh: the Edit reconstruction counts a word anchor's occurrences in the file by splitting each line on non-word bytes (one awk regex pass per line, under C) instead of a per-character walk, and skips the count for a word anchor holding `.` or `-`, which the walk never matched. Same counts; on a 33 KB file the count drops from about 14 ms to 2.
- `hooks/secret-pattern-detection.test.sh`: on Linux the D1 resolver-shim control calls the shim directly, since the temp-target decline now resolves its path with builtin `cd -P` and starts no resolver. Other hosts keep the temp-target spawn check. Test only.

## [0.36.7] - 2026-09-25

### Fixed

- **`secret-pattern-detection` now scans `NotebookEdit` cell source.** It read the target from `tool_input.file_path`, which `NotebookEdit` never sends (it sends `notebook_path`), so every `NotebookEdit` passed unscanned. The notebook path now gets the same project scope, allowlist, and temp-tree decline as a `Write`. The test helper's `NotebookEdit` payload carried `file_path`, which hid the gap; the suite now also builds the real shape. `hardcoded-path-check` has the same omission and is not changed here.

## [0.36.5] - 2026-09-24

### Fixed

- **`secret-pattern-detection` no longer blocks a temp-tree `Write` that `block-hook-bypass` exempts for Bash.** With a project root that is set and outside the temp tree but that the guard clears as a scope (home, a folder that is not a git work tree), a `Write` of a secret to a temp-tree file was blocked while `echo <secret> > <same path>` through Bash was exempt. The guard declines such a target under a gate no wider than that exemption: `CLAUDE_PROJECT_DIR` set, spelled as `block-hook-bypass` accepts it, and under temp neither as spelled nor physically resolved; the target under a temp root both as spelled and once its nearest existing ancestor is physically resolved, so a link under temp pointing elsewhere is still scanned. On a POSIX host the target must also be under temp once lowercased, as `block-hook-bypass` compares it. A builtin pre-match runs first, so a target with no temp-looking component spawns no resolver process.
  - **Refused, so still scanned:** an existing target file with more than one hard link, or whose link count cannot be read; below Bash 4 on a POSIX host, a target carrying a capital; a relative target; a target carrying any character outside letters, digits and `._/:+,=@%-` (so whitespace, quotes, `;`, `&`, `|`, `<`, `>`, parens, `#`, `$`, a backtick, `*`, `?`, `[` and `~`: a Bash redirect needs quoting for those, and `block-hook-bypass` never exempts a quoted target); a target carrying `//`, `/./`, `/../`, or a trailing `/.` or `/..`; on a Windows host any target not spelled with a drive letter (the `Write` tool resolves `/tmp/x` and `/c/x` to other places than Git Bash does); on a POSIX host a drive spelling, or a target or root carrying `\`; a root carrying `$`, a backtick, `~`, `*`, `?`, `[`, or an unnormalized spelling; a relative root; a root that is `/` or a drive root.
  - **Residuals.** A target spelled with an 8.3 short name (`ABCDEF~1`) is still scanned on `Write`, and blocked for Bash, so a harness scratchpad path spelled that way is covered by neither exemption. On Windows a `/`-spelled temp target is scanned. A `TMPDIR` inside the project tree makes a project file look like temp to both guards. A git repository that lives under temp is not scanned when the root is home or a non-git folder, matching the Bash exemption. A link created under temp after the hook resolves the path is a time-of-check race shared with `block-hook-bypass`. On macOS the `/tmp` and `TMPDIR` spellings resolve under `/private`, so the lexical under-temp check misses and the target is still scanned; `block-hook-bypass` has the same miss. On a POSIX host a temp tree spelled with capitals is scanned.

## [0.36.4] - 2026-09-24

### Fixed

- `hooks/abort-boundary.test.sh`: `pipe_run` is now `feed_run` and feeds the payload from a file instead of a pipe. It stays off here-strings for the 64 KiB deadlock its comment already cited. The forced-abort and kill-switch cases exit before reading stdin. A `printf` still writing then failed on the closed pipe, and `pipefail` failed the case intermittently (#4458). Test only; nothing the plugin ships changes.

## [0.36.3] - 2026-09-24

### Changed

- Hook registrations run `hooks/run-guards.sh` and `hooks/workflow-resilience-check.sh` through
  `bash` with `"shell": "bash"`, the #4421 shape, so each fire no longer execs `/usr/bin/env` (the
  `#!/usr/bin/env bash` shebang) before bash. Hook behavior is unchanged (#4442).

## [0.36.2] - 2026-09-23

### Fixed

- **`block-hook-bypass`'s shipped temp-tree default grants on a Windows host.** It never did: the redirect target reached `hook::under_temp_root` in the Git Bash `/c/...` spelling while the temp candidates normalized to `C:/...`, so no drive path matched. The target is now normalized the same way on Windows Git Bash hosts, and a bare, forward-slash, long-name target under `TEMP` is allowed when the project root is known and outside the temp tree, a home-directory project root included. A project root that is itself under a drive-spelled temp tree now stands the default down. Still refused: an 8.3 short-name target (a path with a component such as `ABCDEF~1`), because the guard refuses any operand carrying `~`; a quoted target; a backslash target. The normalization does not apply on POSIX hosts.
- **A redirect target starting with `//` is refused by the scratch-root compare**, for the temp default and for configured roots alike. It was collapsed to a single `/`, so `//c/Users/...` (the share `Users` on a host named `c`) compared as the local temp tree. A leading `//` names a network host on Windows and is implementation-defined on POSIX, so the compare no longer reasons about it.

## [0.36.1] - 2026-09-23

### Fixed

- **`secret-pattern-detection` scans writes outside a project root that is home, an ancestor of home, or not a git work tree.** It honored any set `CLAUDE_PROJECT_DIR` as its scope, and Claude Code sets that variable to the directory a session starts in, so a session started in home or in a non-repository folder skipped nearly every write. Such a root is now treated as unset. A root that is a repository keeps its scope.
- **The root check rejects relative, unnormalized and aliased roots and bare `.git` entries.** A relative root, or one carrying `//` (a trailing `//` included), `/./`, `/../`, a trailing `/.` or `/..`, or `~`, is cleared. So is a root that is the same directory as `HOME` or `USERPROFILE` (through a link or another spelling), or a parent of either as spelled, and any root when neither variable is set. A linked `HOME` is walked as spelled, so a root that is the parent of the link's target keeps its scope, as on 0.36.0. A `.git` entry counts only when it holds `HEAD` or is a file whose first line is `gitdir:`.
- **Telemetry `data.file` anchors on the root the guard honored.** When the root is cleared, the path is relative to the file's own checkout, as when no root is set. The envelope's project directory still records the raw `CLAUDE_PROJECT_DIR`.

## [0.36.0] - 2026-09-21

### Added

- **`block-root-delete-target`, a fifteenth guard: a recursive delete whose target is a filesystem root is now refused.** Until this release no guard in the set inspected the target of a delete at all. `rm -rf` appeared only in the suites, as fixture cleanup, and the gap was measured rather than assumed: fed to the shipped dispatcher with its full eight-guard argument list, `rm -rf "\\"`, `rm -rf /`, `rm -rf ~` and `rm -rf C:\` each returned rc 0. The motivating incident is anthropics/claude-code#92593, where a subagent ran `rm -rf "\\"` in Git Bash meaning to remove a stray directory named `\`; MSYS path translation resolved the bare backslash to the root of the current drive and the delete ran for about seven minutes. A `deny` permission rule is not a substitute, because the quoted-backslash form does not look like `rm -rf /*` to a prefix-matched pattern, and a pre-execution control is the only dependable one: the same issue records that a command past the Bash timeout is auto-backgrounded and keeps running, and that stopping the task ends the shell without the process tree.
- **It decides on parsed argv, not on the shape of the command text.** The command goes through `hook::bash_parse_segments`, the tokenizer `block-no-verify` and `block-dangerous-git` already share, and each simple command is judged on three questions: is the command word `rm`, does it carry a recursive flag, and does any operand normalize to a root. Command-word resolution steps over `NAME=value` assignments, over the reserved words a compound command puts at the head of a segment (`{`, `}`, `!`, `then`, `do`, `else`, `elif`, `if`, `while`, `until`, and `function` with the name it introduces), and over `sudo`, `env`, `command`, `exec`, `time` and `nohup` with their own option words, then basenames the word, folds its case and drops an `.exe` suffix, so `/bin/rm`, `rm.exe`, `rm.EXE`, `\rm`, `env rm` and `{ rm` all resolve alike while `perm`, `rmdir` and `git rm` do not. Recursion is `-r`, `-R`, `--recursive` and any short cluster containing `r` or `R`; `--` ends option parsing as rm reads it. Operand normalization folds backslashes to slashes, lowercases, collapses slash runs, drops one trailing glob suffix and trims trailing slashes, and the root set is `/`, `~`, a literal `$HOME` / `${HOME}`, `<letter>:`, `/<letter>`, `/mnt/<letter>` and `/cygdrive/<letter>`. A recursive `rm` carrying `--no-preserve-root` is refused whatever it targets, because that flag exists only to switch off the one protection coreutils ships against this mistake.
- **Quoted prose stays allowed as a consequence of parsing argv, not as an exemption.** In `git commit -m "rm -rf /"` and `echo "rm -rf /"` the whole text is a single argv word of a `git` or `echo` command, so the command word is never `rm` and the flag parse is never reached. An operand that normalizes to the EMPTY string is not a root, which is what separates `rm -rf ""` (allowed) from `rm -rf "\\"`, whose single backslash normalizes to `/` (refused).
- **Not host-gated, and that differs deliberately from the two Windows-only guards beside it.** `block-windows-drive-tmp` exits at once on a non-Windows host because a POSIX `/tmp` is the real temp directory there. Here `/`, `/*`, `~`, `$HOME` and `--no-preserve-root` are unrecoverable on every host this plugin runs on, and CI is Linux, so every arm is active everywhere; the drive-root arms simply never match where there are no drive letters.
- **The trigger is narrow on purpose, and does not inherit the measured objection to a path-shape matcher.** `block-exported-msys-pathconv`'s header records that a guard keyed on path shape across every Bash command fired on 45.7% of 14,234 real commands and was rejected on that measurement. This guard reads a cheap substring first, so a command whose text does not contain `rm` never reaches the parse. It is a SUBSTRING match and not a token one, so `npm run format` does reach the tokenizer and is allowed there on its command word. The path question is asked only once a recursive `rm` is established.
- **What it does NOT cover, declared in the guard header rather than left implied.** PowerShell `Remove-Item -Recurse -Force` and `rd /s` are the same hazard through the other shell and are out of scope: the guard exits on any tool_name other than Bash, which also keeps it off the PowerShell classifier's load path and out of that classifier's shared sink attempt budget. Also uncovered: `find -delete`, `rsync --delete`, `xargs rm`, `shred`, a delete performed from inside an interpreter, an expansion-built target such as `rm -rf "$UNSET/"` (detection never evaluates an expansion, so `$HOME` is matched as the literal text it is written as), a home directory named for another user (`rm -rf ~bob`), a target resolving above the session working directory, and nesting inside a child shell beyond what the shared tokenizer unwraps.
- **Eight bypasses were found by review before this shipped, and each is pinned in the suite.** A DANGLING trailing backslash, `rm -rf \`, is the incident string minus its quotes: bash passes a literal `\` when one ends the input and MSYS resolves it to the current drive root, but the tokenizer has no character left to emit, so the operand arrives EMPTY. Quoting provenance is what separates it from `rm -rf ""`, whose empty operand comes wholly from a quoted span and stays allowed. The substring prefilter folded case, because the command word is compared case-insensitively and on Windows `RM` runs rm, so a case-sensitive prefilter exited allow before the matcher ever ran. Trailing path segments that carry no NAME are now reduced away rather than one glob character being stripped, which closes `/*/`, `/**`, `/./*`, the dotfile idiom `/.[!.]*`, and the Windows trailing-space and trailing-dot spellings, while `/tmp*` and `~/proj*` stop at their first named segment and stay allowed (the earlier one-character strip had over-blocked `/c*` and `~*`). A launcher's operand-taking options are consumed with the option, so `sudo -u bob rm -rf /` no longer reads `bob` as the command word; `timeout`, `nice`, `ionice`, `stdbuf`, `setsid`, `doas` and the multi-call `busybox` joined the launcher set. A child shell's operand is unwrapped through `hook::shell_c_operand` and re-parsed, the shape `block-no-verify` already uses, so `bash -c 'rm -rf /'` and `sudo bash -c '...'` are checked. Long options match on any unambiguous prefix, because coreutils uses `getopt_long` and only `--recursive` starts with `r` and only `--no-preserve-root` with `n`, so `rm --r -f /` and `rm --no-p` were real options the exact-spelling match had missed. A UNC share root (`//server/share`, `\\server\share`) is refused, the same class of loss as a drive root; a leading two-slash prefix therefore survives slash collapsing while `\\` still reduces to `/`.
- **Two more, from the PR's own automated review, both P1 and both real.** A COMMAND SUBSTITUTION runs before the word it builds is used, so `echo "$(rm -rf --no-preserve-root /)"` performs the delete and then echoes nothing; the shared tokenizer keeps a substitution inside the enclosing argv word, which is right for its own purpose and left the segment callback seeing only `echo`. Every `$( … )` and backtick body is now lifted out and parsed on its own, recursively, with `$(( … ))` skipped as arithmetic. And three launchers had operand-taking options the first pass did not declare, so their argument was read as the command word: `stdbuf -o L rm -rf /`, `/usr/bin/time -f FMT rm -rf /` and `exec -a foo rm -rf /` all returned 0 and now return 2.
- **And one more from the independent verifier: `eval`.** `eval "rm -rf /"` and `eval rm -rf /` both returned 0. `eval` runs its arguments in the SAME shell, so there is no `-c` and no new process, and the child-shell unwrap that catches `bash -c 'rm -rf /'` never applied to it. Its arguments are now joined with a space, exactly as eval joins them, and parsed; nesting is bounded because each level drops at least the `eval` word. The join is by TEXT, so an argument a trailing backslash produced, which reaches the tokenizer as an EMPTY word, is restored to a literal `\` from that word's quoting provenance before the join, the same provenance test the operand loop uses. Two residuals the same pass names and does not close: an expansion-built COMMAND WORD (`$(printf 'r%s' 'm') -rf /`, whose substitution body is parsed but whose result is not), and the manifest in `hooks/coverage.json`, which describes fourteen of the fifteen guards because adding a row for this one would fail that suite's baseline cross-check.
- **Four more from an independent gate, every one of them a full bypass at 0/0/0.** A RESERVED WORD ahead of `rm` became the command word: the tokenizer splits on `;`, `&`, `|`, `(` and `)`, so `{ rm -rf /; }` arrives as the segment `{ rm -rf /`, `if true; then rm -rf /; fi` as `then rm -rf /`, and every loop body as `do rm -rf /`, while `(rm -rf /)` and a `case` arm already blocked because their separators are the ones the tokenizer splits on. `! rm -rf /` and `function f { rm -rf /; }` are the same shape. `f() { rm -rf /; }` needs no arm of its own, since `(` closes the name's own segment and `{` is what opens the body. Through `eval` the dangling backslash came back: the tokenizer emits that operand as an EMPTY word carrying escape provenance, and joining by text handed the re-parse `rm -rf` followed by nothing, so `eval rm -rf \` and `eval "rm -rf" \` passed where `eval rm -rf "\\"` and `eval 'rm -rf \'` already blocked. `rm.EXE -rf /` passed because the `.exe` strip ran ahead of the case fold, leaving the name reading as `rm.exe`. And `su -c 'rm -rf /'` passed: `su` runs its operand through the target user's shell, which is one process for every command inside it, but it was neither in the unwrap set nor declared a gap. Its grammar is not a shell's, since the operand follows the flag and a user name may sit ahead of it, so it is resolved in the guard rather than in the shared `hook::shell_c_operand`. All four are pinned in the suite, alongside the shapes that must stay allowed: `{ rm -rf ./build; }`, `su -c 'rm -rf ./build'`, `su bob ls /`, `rm.EXE -rf ./build`, and `eval rm -rf ""`, whose empty operand comes wholly from a quoted span and is not a dropped backslash.

- **Five more from the review on the pull request, each reproduced against the previous head before it was fixed: three of them at rc 0, and the quoting false positives at rc 2, since that one over-blocked rather than under-blocked.** The substitution scanner walked raw characters with no quoting state, so it called `echo '$(rm -rf /)'` and `echo "\$(rm -rf /)"` deletes when the shell expands neither, and it took the first `)` it saw as the terminator, so `echo "$(printf '%s\n' ')'; rm -rf --no-preserve-root /)"` was cut off at the quoted paren and the delete standing behind it was never parsed. One quote-aware machine now answers both questions, tracking single-quoted spans (which expand nothing), the four characters a backslash escapes inside double quotes, `$'…'`, and the fresh quoting context a substitution body starts. The descent is gone with it: parens ride a stack in one linear pass, so a body inside another is reached by the same walk, and the stack is capped at 32. A payload well under the 16 KB ceiling can spell thousands of levels, and because the abort boundary is fail-OPEN the cap REFUSES rather than allows, which is the only answer that is not an allow on exactly the input built to exhaust the scanner. `coproc rm -rf --no-preserve-root /` read `coproc` as the command word, so it joins the reserved-word step-over, along with the optional NAME of `coproc NAME command`, stepped over only when a command still follows it. And `sudo --user root rm -rf /` read `root` as the command word, because only the short `-u` was in the operand-taking table: every launcher's short forms now carry their long aliases beside them, while the `--opt=value` spelling stays absent from the table because it consumes no following word.

- **Three more from the merge gate, two bypasses and one fail-open.** The `coproc` step-over walked past any identifier that had a word after it, which is not bash's rule: the NAME is accepted only ahead of a COMPOUND command, and ahead of a simple one the first word IS the command, so `coproc bash -c 'rm -rf /'`, `coproc eval "rm -rf /"` and `coproc su -c 'rm -rf /'` each had their real command word swallowed. The NAME is now stepped over only ahead of a compound opener, and `coproc shredder rm -rf /` is correctly ALLOWED, because bash runs a command named `shredder` there. GNU `env`'s `-S` operand was consumed as an option argument, but env SPLITS it and RUNS it, so `env -S 'rm -rf /'` passed; it is now split with `hook::env_s_split` and spliced back into the argv, the treatment block-no-verify's git resolver already gives it. And the depth cap bounded the NESTING but not the WORK: because the tokenizer splits on unquoted `(`, `)` and `;`, a 16 KB command nested just under the cap yielded as many segments as a flat one AND a body to re-tokenize per level, running 40 s alone and 48 s under the dispatcher against a 60 s hook timeout. A hook the harness cancels on that timeout is cancelled WITHOUT a block, so the slow path failed OPEN. Two changes bound it: the SUBSTITUTION BODIES tokenized for one tool call may now total one `MAX_COMMAND_LEN`, and the substitution scan runs BEFORE the top-level parse so the budget can refuse ahead of it. Charging the command's own length against that budget as well was tried first and withdrawn: it refused any command past about half the ceiling that carried one ordinary substitution while leaving a flat command just under the ceiling alone, which is a size limit on the wrong thing. Sibling bodies cannot exhaust the budget as it stands, because each one's text sits in the command and the command has its own ceiling; NESTING can, since a nested body is charged once per level enclosing it, and nesting is the shape that was slow. The payload that ran 40 s now refuses in about 5 s, well inside both the suite's `timeout 10` backstop and the harness timeout. A body whose text does not contain `rm` is not tokenized at all, for the same reason the prefilter in front of the guard exists.

- **One gap this does not close, declared rather than left implied.** The launcher table is an allow-list of names, so a launcher absent from it (`runuser -c '…'`, `taskset <mask> rm -rf /`) ends the walk with its own name read as the command word. Queued as follow-up item `20260922-070000`.

- **Refusal-only and additive.** No existing decision line in any other guard is modified, no allow token is introduced, and `run-guards.sh`'s `PRIME_FILTERS` is unchanged because both fields the guard declares (`.tool_input.command`, `.tool_name`) were already primed. The guard is switchable on its own with `block_root_delete_target_enabled`, like every other.

## [0.35.3] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.35.2] - 2026-09-20

### Fixed

- **A PowerShell here-string opener sitting behind a `#` on its own line no longer blanks the live commands under it.** PowerShell tokenizes `Write-Output x # @"` as `Generic, Identifier, Comment`, so the `@"` is comment TEXT and opens nothing: the next line is a live top-level command. Verified against pwsh 7.6.6 with `[System.Management.Automation.Language.Parser]::ParseInput` rather than assumed. `ps::blank_herestrings` accepted any line ending in `@'` or `@"` as an opener and never considered the `#`, so it opened a phantom here-string, dropped the following line as body, and let a column-zero closer close it, leaving a balanced reduction with no sink trigger at all. `Write-Output x # @"` / `git push --force` / `"@ fine"` was therefore ALLOWED (rc 0) through block-dangerous-git at default configuration with no allow token, as were its `@'` / `'@ fine'` spelling, a CRLF-line-ended copy, the `git reset --hard` form, the `git commit --no-verify -m x` form through block-no-verify and the `Set-Content f.txt x` form through block-hook-bypass. The fix is ONE additive refusal: where the library's own logic CONFIRMS an opener, a `#` anywhere in the RAW line before the two-character opener suffix refuses the command outright. It is a plain substring test. It decides nothing about whether the `#` is a comment, sits inside a string, or is glued to a token, and it pairs no quotes anywhere. That is what closes the apostrophe-straddle spellings too, `Write-Host "it's" # don't "x @"` / `git push --force` / `"@"` and the minimal `echo "'" # ' " @"`, which defeat a per-style quote strip by deleting the span that holds the real `#`: the raw test never looks at a quote, so there is nothing to defeat.
- **A broader approach was tried on this branch first and withdrawn.** It rewrote the library's quote pairing (a left-to-right walk, an unconfirmed opener state, a four-quadrant rule over two reductions), and across six review rounds it kept producing shapes that the base BLOCKS and it would have ALLOWED, each one behind a green suite, so it was reverted to the base in full and replaced by the single refusal above.
- **The new trigger is `herestring-comment-char`, and it has NO allow token.** This refusal is refusal-only in every guard that acts on it, block-dangerous-git, block-no-verify, block-hook-bypass, block-noncanonical-commit and block-convention-violation: no value of `block_dangerous_git_allow`, and no value of any other allow option, reaches it. A token for it cannot be made safe, because block-dangerous-git's sink loop spends ONE SHARED `_ps_sink_attempts` budget across every token-granted round, and the arm at the bottom of that loop exits 0 once the budget is past four. A sixth grantable trigger therefore adds a fifth round to a command that settled in four, and the command exits 0 with a plainly visible destructive sibling never checked. Measured on `Write-Host {a}; iex 'b'; pwsh -File c.ps1; git reset --hard` over a commented opener and a closer-carried second opener: with five sink tokens set, the base blocks (rc 2) and an earlier draft of this branch that carried the token allowed (rc 0); with the four existing sink tokens, both block; with ALL twelve existing tokens at once the base allows it (rc 0, the visible `git reset --hard` waived by `reset-hard`) and this branch blocks it. Removing the token makes the superset property hold by construction rather than by sampling. The refusal lives on the FLAG, not on the trigger name, at the TOP of the sink loop ahead of the allow-list question, so the shape never enters a token-granted round and never spends an attempt. Inside the loop rather than before it, because the loop's own reduction is not idempotent: a closer line carrying a second opener (`'@ @'`) is joined onto the first opener's prefix and never rescanned, so a command whose raw text has no `#` on any opener line can acquire one on a later round (`x @"` / `$(y)` / `"@ # @"` / `git reset --hard` / `"@`). A check placed before the loop would already be behind that round. In the classifier the trigger still sits AFTER the whole existing chain, so a command that already routed to the sink reports the construct it always reported; with no token in play, that ordering decides the remediation text only, never whether the command is refused. Refusing on the flag does move the HOOK's reported trigger for a command that carries a commented opener AND an earlier sink construct: the hook names `herestring-comment-char`, which is the shape actually holding the command, while the classifier's own attribution is unchanged. An operator whose command is refused rewrites it: drop the comment, or move the here-string opener to a line of its own with no `#` on it, or run the command via the Bash tool. The stderr remediation says exactly that instead of naming a token.
- **The two commit-shape guards refuse this trigger instead of deferring on it.** block-noncanonical-commit and block-convention-violation exit 0 on any nonzero classifier rc, which is sound for the other five triggers because a sibling guard still fail-closes on the same input. It is not sound for this one: the lines the reduction dropped may be live commands, and the sibling is looking at the same reduced text. Measured, a commented opener over `git commit -m` was rc 0 in both of those guards on the base. Each now refuses this trigger by name, ahead of its deferral arm, with no allow-list consulted.
- **What this over-blocks, plainly.** Any command whose CONFIRMED here-string opener line carries a `#` before the opener suffix, whatever that `#` means to PowerShell. `Write-Output "#1" @"` and `a#b @"` both open a real here-string in PowerShell and carry no comment at all, and both are refused. Modeling where a comment actually starts needs a token-start rule and a separator class, and an under-inclusive class leaves `;# @"` and `|# @"` live, which is the fail-OPEN direction; the over-block is the cost taken instead. The quoted-`#` shape is pinned in all five guard suites and the glued-bareword shape in block-dangerous-git's, so a later narrowing flips a case rather than passing silently. Nothing else moves: a here-string body containing a `#`, the canonical `@'` commit here-string, and a trailing comment on an ordinary command are all unchanged, and an enumeration of 162,336 generated opener lines shows the reduction, the unbalanced flag, the opener quote and both expandable flags byte-identical to the base on every one.
- **What this does NOT close: one named pre-existing residual inside the guard itself.** block-dangerous-git's sink loop still exits 0 when `_ps_sink_attempts` passes four (the `if ((_ps_sink_attempts > 4))` arm, `hooks/block-dangerous-git.sh:1425` on the base and `:1452` here), so a token-granted reduction that makes no progress ends in an allow with whatever the loop had left unchecked. That arm is untouched here and is the reason this refusal takes no token. It is REACHABLE, and a command reaches it identically on the base and on this branch: `x @"` / `$(y)` / `"@ @"` / `$(w)` / `"@ # @"` / `git push --force` / `"@` under `ps-unparsable-special-construct` runs five rounds with the command text unchanged on every one, trips `_ps_sink_attempts > 4` and exits 0 with the visible `git push --force` never checked (traced with `bash -x` on both trees; rc 0 on each). The new refusal does not reach that shape on any round, so it neither closes it nor feeds it. Narrowing the arm means giving the loop a progress test rather than an attempt count, which is a change to an existing decision path and not this one.
- **What this does NOT close, in the library.** Nine shapes stay exactly as they are on the base, allowed there and allowed here, measured through the real hooks at default configuration with no allow token: a doubled-quote opener line (`Write-Host 'a''b @'` / `& $g push --force` / `'@ fine'`); a backslash-escaped quote before an opener (`Write-Output "\"a" @"` / `& $g push --force` / `"@"`); an orphan closer swallowing the line after it (`Write-Output x` / `hello` / `'@` / `git push --force`); closer-suffix re-pairing (`Write-Output x @"` / `hello` / `"@; Write-Host "y"` / `& $g push --force`); a block comment opened on an earlier line (`<# x` / `@'` / `& $g push --force` / `'@`); a here-string written with lone-CR line terminators; the looser opener copy in `hooks/block-convention-violation.sh`, which feeds that guard's own subject extraction rather than this library's reduction; a bare `$(& $g push --force)` with no here-string anywhere; and, new with this change's ordering, a `#` opener line that ALSO carries another sink construct over a VERBATIM body (`Write-Host {x} # @'` / `git push --force` / `'@`), where the earlier trigger settles the command with a git-freedom proof taken over text the body was already removed from. Closing the last one means teaching the sink's proof that a body was dropped, which is a change to an existing decision path and not this one.

## [0.35.1]

### Fixed

- **A PowerShell EXPANDABLE here-string body carrying a `$( … )` subexpression no longer reaches the git guards with that body silently removed.** `ps::blank_herestrings` replaces every properly-delimited here-string body with an inert placeholder before `ps::classify_git_command` tests for a sink trigger. For a VERBATIM `@'` … `'@` body that is sound, because the body is inert text. An EXPANDABLE `@"` … `"@` body is evaluated where it is written, so a `$( … )` in it is a COMMAND POSITION, and dropping it removed the very text a trigger would have fired on. `Write-Output @"` / `$(git push --force)` / `"@` therefore tripped none of the four triggers, never reached the expandable-here-string refusal 0.35.0 added inside the `[[ -n "$PS_SINK_TRIGGER" ]]` block, and was ALLOWED (rc 0) through the full guard. So were `$x = @"` … `"@`, a body whose `$(` and git token sit on different lines, a body followed by a pipeline after the closer, a subexpression written inside inner single quotes (which PowerShell still expands), and a CRLF-line-ended copy of any of them, since `hook::jq_fields` strips CR from the command before the line scan runs. 0.35.0 closed only the OPERAND spelling (`-eq @"` … `"@`), where the surrounding `{ }` group supplies a trigger of its own; the bare form had none. A FIFTH trigger, `herestring-subexpr`, now fires when a DROPPED expandable body line carried the literal two characters `$(`. Those two characters are the whole gate because they are the only construct that reaches a command position inside such a body: `${name}` is a variable reference, `@( … )` is not expanded inside a string, a method call or property access on an interpolated variable is not evaluated, and a backtick before `$` makes the `$` literal, each checked against PowerShell 7 rather than assumed. The gate therefore OVER-approximates by one shape, the backtick-escaped `` `$( ``, which is the fail-closed direction and cheaper than modeling escapes inside text the library has already decided it cannot parse. The trigger is LAST in the chain, so every command that already carried a construct keeps reporting the construct it carries and no existing telemetry or allow-token attribution moves.
- **The new trigger carries its OWN allow token, `ps-unparsable-herestring-subexpr`.** Reusing `special-construct` would have been a smaller diff and was the first choice; it was reversed because the allow token is derived from the trigger name, so an operator holding `block_dangerous_git_allow=ps-unparsable-special-construct` (the only relief there is for `{ }` grouping and `--%` tails, and therefore a plausible standing setting for reasons unrelated to here-strings) would have silently allowlisted this class too, making the whole refusal a no-op for exactly the operators most likely to meet it. Measured on a patched tree driven through the real hook: under that token every bypass shape above returned rc 0 again. With its own token the two opt-ins stay separate, and the remediation line names the construct actually present instead of pointing at a `{}` group the operator does not have.
- **The allow path blanks the here-string itself, so an allowlisted sink shape still cannot fail-open a visible sibling.** `ps::blank_sink_opaque_regions` gains a `herestring-subexpr` arm that runs `ps::blank_herestrings` and hands back the reduced command. The existing `special-construct` arm cannot stand in for it: `ps::_skip_double_quote_to` pairs the `"` of an `@"` opener with the `"` of its `"@` closer, so `ps::_blank_special_construct_regions` is the IDENTITY on any command containing a here-string. Without the new arm, `Write-Output @"` / `$(hi)` / `"@; git reset --hard` under the matching token made no progress through block-dangerous-git's bounded re-classification loop, exhausted its four attempts and exited 0 with the visible `git reset --hard` never checked, which is the exact invariant #2667 pinned.
- **What this does NOT close, stated so the class is not read as settled.** The fix is scoped to the HERE-STRING spelling, because that is the one whose body the guard removes before it looks. The same "an expandable string is a command position" hole keeps two simpler spellings, both allowed before this change and both allowed after it, at default config with no allow token: an ordinary double-quoted `"$( … )"` argument, whose `(` `ps::blank_quoted_spans_to` erases before `ps::has_special_constructs` is ever handed the text, and a here-string written with lone-CR line terminators, which PowerShell accepts as line breaks while `ps::_split_lines_to` splits on LF alone, so no opener is recognized and the command falls to that same quoted-span blank. Closing them means raising the trigger on the CONSTRUCT rather than on the here-string drop, and normalizing CR to LF at intake. Both are wider decisions than this fix and neither is taken here. Separately, the no-progress loop the bullet above describes stays reachable through the `special-construct` token for a here-string the opener scan does not recognize as one, an opener with trailing whitespace or a second opener sitting on a closer line the scan never rescans. Those shapes refuse at default config and fail open only under that token; making the path safe needs the caller's exhaustion branch turned from `exit 0` into `exit 2`, which is a decision about every allowlisted sink shape rather than about this one.
- **What this now over-blocks, plainly.** Any PowerShell command carrying an expandable here-string whose body contains `$(`, whether or not it names git. String interpolation is what an expandable here-string is FOR, so this is the mainstream use of the construct rather than an edge case: a markdown table row built with `$($Column -join ' | ')`, a PR body built from `$(git log --oneline -5)` and passed to `gh pr create --body`, and `@"` / `$(git status)` / `"@` are all refused. The way out is in the message the guard prints: a verbatim `@'` … `'@` body, or computing the value into a variable before the here-string. Relief is NOT symmetric across the guards. block-dangerous-git honors the new allow token; block-no-verify consults no allow-list at all and the expandable short-circuit runs before its `readonly-ok` narrowing, so the only lever there is the guard's own kill switch. block-noncanonical-commit and block-convention-violation DEFER on a classifier rc 2, so for a `-m` or subject value of this shape their own gates stop evaluating and the refusal moves to the two blocking guards; that is the deferral those files already document, pinned now in both suites alongside the sibling assertions that keep it sound. Named as a configuration rather than left implied: with `ps-unparsable-herestring-subexpr` allowed AND `block_no_verify_enabled` off, a multi-line `git commit -m @"` ... `$( … )` ... `"@` reaches git, where before this change `block-noncanonical-commit` refused it. At DEFAULT configuration that same command stays refused, by `block-dangerous-git` and by `block-no-verify`. This therefore WIDENS the residual those suites already pin, and the residual loop was extended to cover the new shape rather than left covering only the old two.

## [0.35.0]

### Changed

- lib/powershell/ps-command.sh spawns nothing. Every `$(ps::…)` capture is now an out-parameter helper that assigns with `printf -v` (`ps::blank_quoted_spans_to`, `ps::opaque_quoted_spans_to`, `ps::call_site_operand_region_to`, `ps::blank_bracket_interiors_to`, `ps::fold_escaped_brace_closers_to` and the three `ps::_skip_*_to` index walkers, the `_to` convention hook-utils.sh already uses), and every `printf | sed` pipeline and `< <(printf …)` line reader is a pure-bash substitution or split (`ps::_gsub_to`, which applies an ERE per line exactly as sed hands its regex one line at a time, and `ps::_split_lines_to`). On Windows Git Bash the PowerShell lane's PreToolUse chain went from 80 process creations to 3, the harness's `bash -c`, the `env` of the shebang, and bash itself, and from 2422 ms to 300 ms isolated p50; a PowerShell command that carries a script block and a git token, so it reaches the fail-closed sink, from 44 creations and 1433 ms to 3 and 299 ms. The Bash lane, which never loads this library, stays at 3 creations and 288 ms to 274 ms. Every deny and allow is byte-identical (rc, stdout and stderr) over 34 Bash and PowerShell invocations of the perf baseline's 17-command corpus and over 653 commands harvested from the guard suites on each lane. Two host behaviors the captured forms carried are reproduced rather than dropped, because a PowerShell command arrives with Windows line endings and PS_SAFE_COMMAND goes on to a Bash tokenizer: `$(…)` here eats a trailing CRLF whole, not just its LF, and this host's `sed` reads in text mode, so a CRLF line ending loses its CR.
- A quoted `git` string literal in COMPARISON-OPERAND position no longer engages the PowerShell fail-closed sink. `Get-Process | Where-Object { $_.Name -eq 'git' }`, `… -ceq 'git'`, `… -in @('git.exe','bash.exe')`, `… -notin @('git','node')` and `… -like 'git*'` are read-only pipelines that merely NAME git, and the script block alone routed them to "cannot be parsed with confidence and could reach git"; they are now allowed. The literal is blanked before the git probe only when BOTH hold: its nearest preceding non-whitespace token is a PowerShell comparison operator (`-eq -ne -in -notin -contains -notcontains -like -notlike -match -notmatch -lt -le -gt -ge`, with an optional `c`/`i` case prefix, reached through an optional `(` / `@(` and through `,`-separated earlier elements of the same list; RIGHT-hand operands only, because `& 'git' -eq $x` is a call, not a comparison), AND the whole command is provably a READ-ONLY CMDLET PIPELINE. That second half is an ALLOWLIST, not a list of known executors: with every quoted string replaced by an opaque placeholder, the command is refused outright when it carries ANY EXPANDABLE STRING anywhere (a double-quoted `"…"` span, or a `@"…"@` here-string), on a surviving backtick, `<#`, `--%`, `::`, `[`, `&` or a `.` before `(`, and is then walked token by token so that every token standing at a command position (the start of input, or after `|`, `;`, `{`, `}`, `(`, `=` or a newline) is an allowlisted interrogator: any `Get-*` verb, `gps`/`ps`/`gcim`/`gwmi`/`gci`/`ls`/`dir`/`gi`/`gc`/`cat`/`type`/`gsv`/`gcm`/`gmo`/`gv`/`gl`/`pwd`, `Where-Object`/`?`, `Select-Object`, `ForEach-Object`/`%`, `Sort-Object`, `Measure-Object`, `Group-Object`, the `Format-*` and `Out-*` set, `Write-Output`/`Write-Host`/`echo`, `Select-String`/`sls`, the path helpers, `Compare-Object`/`diff`, the `ConvertTo-*`/`ConvertFrom-*` pair, and the `if`/`else`/`elseif`/`in`/`return` keywords. `$variable` chains, `-parameter` tokens, string placeholders, numbers and ARGUMENTS (`Get-CimInstance Win32_Process`, `Select-Object ProcessId`) are inert; any other command word refuses. The expandable-string disqualifier is there because such a string is EVALUATED where it is written: `"$( … )"` runs its subexpression to build the value, so the operand itself is a command position, and the very placeholder that keeps the scan honest about message text is what hides it. A fresh security review reproduced the whole executor family through that one hole, under `-eq`, `-ceq`, `-like`, `-in`, inside a second `Where-Object`, behind `Get-Content`, and interpolated beside `${env:ComSpec}`: `"$(cmd /c git push --force)"`, `"$(bash -c 'git push --force')"`, `"$(powershell -c 'git reset --hard')"`, `"$(Start-Process git -ArgumentList push,--force)"`, `"$(& 'git' push -f)"`, `"$(Start-Job { git push -f })"`, `"$(Invoke-Item git.exe)"`, `"$(New-Object …)"`, `"$(node -e 'x')"`, `"$(schtasks /create … /tr 'git push -f')"` and a bare `"$(git push --force)"`. The refusal is on the `"` itself, so it does not depend on recognizing any of them. A `@"…"@` here-string is blanked out of the command at intake, taking its git token with it, so that form is refused at the fail-closed sink instead, where the blanking happened; a verbatim `@'…'@` body carries no command position and is untouched. VERBATIM `'…'` operands, which is every shape this bullet exempts, are unaffected. Inverting the test is what makes it sound: a blocklist of executors is structurally under-inclusive, and an unrecognized command word now costs an over-block instead of a bypass. Everything else keeps the quote-intact probe and stays blocked: `& 'git' commit --no-verify`, `git 'commit'`, `Start-Process 'git' reset --hard`, `saps 'git' -ArgumentList 'push -f'`, `cmd /c 'git push --force'`, `$n = 'git'; & $n push -f`, `'git' | % { & $_ push -f }`, `'git' -in $names` (left-hand operand), an operand list long enough to exhaust the bounded walk, a command past the scan's length ceiling, and every `… -eq 'git' … | % { <exec> $_.Name }` form, that is `&`, `.`, `iex`, `Invoke-Command`, `cmd /c`, `bash -c`, `npx`, `dotnet`, `cscript`, `explorer`, `ssh`, `wmic process call create`, `schtasks /tr`, `Invoke-Item`/`ii`, `Start-Job`, `New-Object`, `New-Service`/`nsv`, `New-ScheduledTaskAction`, `iwmi -Class Win32_Process -Name Create`, `Set-Alias zz $_.Name; zz push --force`, `[Diagnostics.Process]::Start($_.Name, …)`, `[scriptblock]::Create($_.Name).Invoke()` and `$ExecutionContext.InvokeCommand.InvokeScript($_.Name)`, none of them named by the rule and all of them refused by it. Bounded by a two-root differential against the pre-narrowing tree: the 653-command corpus harvested from the guard suites is byte-identical on the PowerShell lane (0 decision changes, and 0 predicted: no command in it carries a git literal in operand position, and none carries a double-quoted string together with a compared git literal) and on the Bash lane, which never consults this function, and the perf baseline's 17-command corpus is identical across both tool modes. The designed corpus of exempt, counterexample and executor shapes, 47 commands, flips exactly 5, every one BLOCKED→ALLOWED with the sink message gone, allows 6 on both roots and leaves the other 36 blocked byte-for-byte. Extended with the 18 reviewed expandable shapes, 65 commands, it flips 6: those same 5, plus the `@"…"@` here-string operand ALLOWED→BLOCKED, with 6 allowed on both roots and 53 blocked byte-for-byte.

## [0.34.0]

### Changed

- run-guards.sh runs its guards inside its own shell instead of one command-substitution subshell per guard. A sourced guard's `exit` is a dispatcher function that records the status and runs the next guard from inside the call; a guard's stdout document is collected through `hook::emit_document` rather than captured from a subshell; a guard that dies of a hard error hands its status to the abort boundary's new chain slot (`_GAB_CONTINUE`, abort-boundary.sh), which settles that guard's posture and runs the guards still owed in one subshell. With the library's builtin field parser answering the primed fields, a benign Bash tool call's chain spawns nothing: on Windows Git Bash the chain went from 23 process creations to 3 (the harness's `bash -c`, the `env` of the shebang, and bash itself), 880 ms to 297 ms isolated p50; the PowerShell lane from 100 to 80 creations, 3.3 s to 2.4 s, with its remaining forks inside `lib/powershell/ps-command.sh`. Every deny and allow is byte-identical before and after (rc, stdout and stderr) over 34 Bash and PowerShell invocations of the perf baseline's 17-command corpus and over the commands harvested from the guard suites. block-windows-drive-tmp masks quoted redirects in-shell (`mask_quoted_redirect_ops_to`); block-no-verify and flag-commit-pr-skill-bypass resolve their telemetry subject in-shell.
- hook-utils.sh: `hook::jq_fields` answers a well-formed payload's plain-string fields with the library's builtin JSON parser and spawns jq only for a shape it cannot prove (a NUL escape, a duplicate key, a non-string value); `hook::jq_fields_uncached` names the same body for the dispatcher's cache; `hook::emit_document` is the one function every stdout document goes through; `hook::extract_bash_subject_to` is the in-shell form of the telemetry subject.
- hook-utils.sh: the builtin field parser is gated on Bash 4.0, the floor its associative-array index needs. A 3.2 shell (what macOS ships, and the floor these hooks document support for) goes straight to jq instead of failing `local -A` on every `hook::jq_fields` call.
- hook-utils.sh: the builtin field parser skips a string body without decoding it only past six times the longest REQUESTED key name, the width of `\uXXXX` per identifier character, rather than past a fixed 60 bytes. A requested key longer than 60 characters is no longer proven absent while it is present, and a key of 11 or more characters spelled entirely with `\u` escapes is still recognized.

## [0.33.11]

### Changed

- The formatter and lint hook suites fold run_hook onto run_hook_env, drop a dead tool-probe guard line, and extract their repeated jq context reads and trace counts into small helpers; the statusline suites share one run_env; stale narration is trimmed from four hook comments. Every suite's output is byte-identical apart from timings, and the context-zone twins stay identical.

## [0.33.10]

### Changed

- The skill-reference-verify and stale-path-verify suites take their run wrappers, parity check, FILE_DIR seam assertion and exit-propagation self-test from guardrails-test-helpers.sh instead of two verbatim copies. Case labels, order and output are byte-identical.

## [0.33.9]

### Changed

- Share the alias recheck, dangerous-git wrappers, msys token helpers, multiline message and git-dir resolvers and the hardcoded-path label builder across the first half of the enforcement guards (behavior unchanged).

## [0.33.8]

### Changed

- hooks: secret-pattern-detection.sh scans content and refuses NUL bytes through shared helpers at both lanes, stale-path-verify.sh looks up tracked files by basename through one helper, skill-reference-verify.sh reads a SKILL.md name with one sed program, and the run-guards, skill-reference and stale-path suites drop a dead assignment, a duplicated skip-worktree call and one status intermediate. No behavior change.

## [0.33.7]

### Changed

- lib: ps-command.sh's blank and opaque quoted-span walkers share one walker with a mode argument, pre-commit-content-invariants.sh's secret allowlist delegates to the path allowlist and names the chained hook once, and verify-cli-flag.sh captures --help through one timeout-prefix array instead of two branches. No behavior change.

## [0.33.6]

### Changed

- Refreshes this plugin's vendored copy of the shared shell library from the marketplace's canonical lib/ source after a behavior-preserving simplification: hook-utils.sh folds two identical path-probe guards into one and shares the orphaned-redirect handling across the bash segment parser; index-regen.sh folds two identical frontmatter skip guards; resolve-convention-pattern.sh drops a redundant quote-match clause. Parser output, hook JSON, and every resolver result are byte-identical before and after.

## [0.33.5]

### Changed

- **`block-no-verify`: the three deny messages now name the cost of the bypass, not just the rule.** Each message read as a bare "not allowed with git commit/push"; a model deciding whether to push past the block had no reason stated. They now say what a bypass costs: `core.hooksPath` disables every hook, not just the one failing; a hook-manager env-var bypass lets the commit or push land unchecked; `--no-verify`/`-n` skips the hooks meant to catch problems before they land. Matches the phrasing sibling `block-dangerous-git` already uses. No form, exit code, or corrective line changed.

## [0.33.4]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.33.3]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.
- **The 0.5.0 entry names the variable instead of calling it a telemetry seam.** It now reads "Consumer-side telemetry through `HOOK_TELEMETRY_SINK` is unaffected", which tells a reader which variable to check. Wording only; the retirement it records is unchanged.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose (the README, this changelog, and the setup skill body) are rewritten as a comma, a period,
  a colon where a definition or list follows, or a restructured sentence. No guard, switch,
  default, exemption, matched form, or exit code changed, and no heading moved.
- **Two spans keep their em dashes because live code emits or cites them.**
  - The `[0.28.1]` entry reproduces `_BYPASS_SCOPE_NOTE_BASH` verbatim.
    `hooks/block-hook-bypass.sh` still emits that exact string, and
    `hooks/block-hook-bypass.test.sh` pins a substring of it. Rewriting the transcript would make
    this changelog misquote the guard it documents.
  - The `[0.7.1]` entry quotes a retired advisory notice as it was emitted, inside a marker naming
    it, with the marker at the list item's continuation indent so the item does not break.
- **`## Consumer seams` keeps its name.** `hooks/hardcoded-path-check.sh` and
  `hooks/secret-pattern-detection.sh` both cite that section by name in their header comments, and
  the README's own Contents links its anchor. Renaming it to satisfy a jargon finding would strand
  three references to fix one word.
- **Reflexive `load-bearing` and `seam` become the concrete thing each stood for** in eight
  released entries. `seam contract` keeps its name, being a term `docs/adr/0014` and the
  work-item-tracker contract define.
- **The README's generated options block is untouched.** It is owned by
  `scripts/sync-plugin-options-docs.py` and already ignore-fenced; its wording follows the
  manifest, which this release already corrected.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`,** so the gate defends
  it from here on.
- **Changelog, in-place wording corrections to released entries:** the same rewrite was applied
  inside 88 released entries, from `[0.32.1]` down to `[0.6.0]`. Wording only; no fact, number,
  path, flag, version, date, or issue number changed in any of them, and the `##` heading list is
  byte-identical to the fork point's.

## [0.33.2]

### Changed

- **The dispatcher and the guards now share one declaration of their
  contract.** Each guard declares the payload fields it consumes and whether
  it needs the PowerShell classifier; the dispatcher reads that declaration
  instead of carrying a hand-maintained union of every guard's filters. The
  dispatcher had been reading the tool name out of the primed values by
  position, so inserting a filter ahead of it would have made the dispatcher
  read a neighboring value. It is now read by name. The guards also share one
  spelling of the plugin root and one route to the classifier, which removes a
  redundant re-source of a large file the dispatcher had already loaded.
- **`block-hook-bypass` no longer carries its own command tokenizer.** It is
  now a predicate over the parse the shared library already produces, which
  carries redirect operators, targets and quoting. The private tokenizer and
  its literal-stripping and marker machinery are gone.
- **The guards' own suites drive each command to a verdict through one
  driver, both directly and through the dispatcher.** Thirty-six cases now run
  both ways, so a guard that behaves differently under the dispatcher fails.
  The empty-stdin and cut-short arms stay direct-only, because the dispatcher
  answers those once for the whole event before any guard is sourced.
- **The always-on verifiers no longer fork `jq` to emit accumulated context.**
  The accumulator's flush composes through the fork-free emitter that builds
  the same document.

## [0.33.1]

### Fixed

- **`verify-cli-flag.sh` publishes the `--help` cache by rename instead of rewriting it in
  place.** Bash's `printf` to a file is many `write(2)` calls, and the readers' gates are `-s`
  plus mtime, both of which a half-rewritten entry satisfies, so a second hook that started a
  fraction of a millisecond after the refresher read a prefix of the help text and reported a
  documented flag as `UNKNOWN_FLAG`. The verifier now writes a sibling temp file and `mv`s it
  over the entry, the same shape the disk-hygiene interpreter cache uses, so a reader sees the
  previous whole text or the new one. Cost: one `mv` spawn per cold or expired key, at most once
  per key per 24 h, on the cold path the README already prices; the warm path is unchanged.

## [0.33.0]

### Added

- **block-hook-bypass:** the plugin data directory (`<config dir>/plugins/data`, the config dir being `CLAUDE_CONFIG_DIR` or `~/.claude`) is a second shipped scratch-root default beside the host temp trees. A plugin persisting its report there via a shell redirect was blocked as a Write|Edit bypass, yet the Write|Edit content gates decline every file outside the project root, so the redirect bypassed nothing. Gated on `CLAUDE_PROJECT_DIR` naming a project root that does not contain the directory (a `~`-rooted project keeps the block), and confirmed through symlink resolution of the target, the directory, and the project root, so a project root symlinked into the directory keeps the block too; the configured `block_hook_bypass_scratch_roots` list still adds to it.

## [0.32.23]

### Added

- **`hooks/coverage.json` declares what the guards block, so an audit reads it
  instead of a guard's source.** The `claude-config` plugin's `audit` skill
  demotes a missing baseline deny pattern to `info` when a live `PreToolUse`
  hook already blocks that command family, and until now it had to read the
  guard by hand to learn which families and patterns that covers. The manifest
  states it: one entry per guard with the event and matcher it runs on, the
  baseline families and the exact permission patterns it blocks by default,
  and the levers that narrow or switch it off, so the audit can cite the
  manifest and name the residual. The first entry is `block-dangerous-git`
  covering `destructive-bash-deny` (the eight `git push --force` / `-f`,
  `git reset --hard`, and `git clean -f` / `-fd` patterns) with
  `block_dangerous_git_enabled` and `block_dangerous_git_allow` as its levers.
  `secret-pattern-detection` is not listed: it runs on `Write|Edit`, so it
  does not cover the `Read`-pattern `sensitive-file-deny` family. Nothing
  covers `ask-rules`. The file is data, never executed, and adds no per-call
  latency: no `hooks.json` row changes. `coverage-manifest.test.sh` pins it to
  the guards it describes: every hook path exists and is registered, every
  event is one `hooks.json` declares, every family and pattern is one the
  baseline lists, and every lever is a documented option.

## [0.32.22]

### Changed

- Hook prompt text: drop the past-run arithmetic and model-tier pins from the workflow-resilience advisory and replace the hallucination framing in cli-flag-verify with the detect-then-judge framing its sibling hooks use (prompt-audit follow-up F2)

## [0.32.21]

### Fixed

- **A hook payload cut short in transit no longer blocks the tool call.** On a
  starved Windows host `block-hook-bypass` denied a plain read-only command
  with `BLOCKED: hook stdin is not valid JSON.` The harness pipe had delivered
  part of the payload and then reported end-of-file, and `hook::buffer_stdin`
  folded that truncated buffer into the same rc 2 as text that was never JSON.
  The verdict at end-of-file is now split on what arrived: jq's own parse
  diagnostic tells a document that ended before it closed ("Unfinished ... at
  EOF") from text that fails on a token, and only the latter stays rc 2. A
  well-formed prefix the pipe CLOSED on is a new rc 3: a transport fault the
  agent cannot stage that says nothing about the command, so no guard denies
  on it. `run-guards.sh` takes it once as a loud allow (`systemMessage` plus
  stderr, exit 0, no guard runs); `block-hook-bypass` run alone adds
  `additionalContext` and a `skipped` telemetry envelope with `data.reason`
  `stdin-cut-short`. A pipe that stays OPEN and goes quiet past the idle bound
  on the same prefix is a stall, and a stall stays rc 2 with the unchanged
  timed-out line, because a stall is reachable from the agent's side and the
  dispatcher's rc 3 exit precedes every guard. The successful stdin path still
  probes with a direct `printf | jq` (no stderr-capturing subshell); the
  diagnostic jq runs only after that probe has failed and after the stall and
  whitespace arms have returned. `hook::stdin_cut_short_notice` carries the
  notice. The stdin posture comments in the sibling guards, the README, and
  the `stdin_read_timeout` option text say the same.

## [0.32.20]

### Changed

- **`block-dangerous-git` no longer forks for work that had no process in
  it.** On every Bash and PowerShell call the guard created three processes
  of its own and executed none, so the PATH-shim census read it as free. One
  of the three was this file's: an eager
  `SUBJECT=$(hook::extract_bash_subject ...)` at file scope, feeding a
  telemetry envelope that is off by default and that the verdict never reads.
  It is now derived inside `emit_tel`, behind the start-stamp and sink gates.
  Off the common path, three more sites paid a fork for a string: the
  hash-width probe `$(git ... rev-parse --show-object-format 2>&1)` cost two
  creations for one exec, because bash execs a substitution's body in the
  substitution's own subshell only when that body carries no redirection of
  its own, and the `2>&1` has to stay inside (git's stderr is the diagnostic
  the block message quotes), so the body is now `exec git ...` and the
  subshell becomes git; a `!` alias reparse spent one `$(printf '%q')` per
  trailing argument, now `printf -v`; and its `$(effective_dir ...)` around a
  builtins-only function is now `effective_dir_to`, a nameref assignment.
  Verdicts are unchanged: 190 paired runs against `origin/main` (87 Bash and
  8 PowerShell commands, standalone and dispatched, three repository shapes,
  every force-push, lease, reset, clean, checkout, restore and switch form the
  guard matches plus their near-miss safe spellings, `!` and inline aliases,
  `bash -c` wrappers, and commands carrying a CR, BOM, zero-width space or
  U+2028) agree on exit code and stderr, with one input those runs did not
  cover: on a `PATH` carrying no `git`, the diagnostic the block message
  quotes now reads `exec: git: not found` where it read
  `git: command not found`. The status is still 127, the same `*` branch
  runs, and the push is still blocked; the wording of that quoted error is
  the only thing that changes.   The 479-case contract suite passes. The two
  creations that used to remain on the common path,
  `$(hook::buffer_stdin)` and the shared parser's `< <(printf ...)`, both
  belong to `lib/hook-utils.sh` and already landed (#3740, #3838), so the
  guard's own share on a benign Bash call is now zero processes. The
  PowerShell lane's remaining creations live in `lib/powershell/ps-command.sh`.
  Kernel census with `strace -f -e trace=clone,clone3,fork,vfork,execve`,
  guard share = dispatched count minus a no-op guard dispatched the same way,
  this repository as cwd, `HOOK_TELEMETRY_SINK` unset: benign
  `git status --short` and blocked `git push --force origin main` creations
  **3 -> 0**, execve **0 -> 0**; lease with a full-width object id
  **5 -> 1**, execve **1 -> 1**; `!` alias with three trailing arguments
  **8 -> 0**, execve **0 -> 0**. The unchanged execve column is the
  evidence this is latency, not removed work. The contract suite now pins
  each of these by the same instrument and skips visibly where strace is
  absent.

## [0.32.19]

### Changed

- **`hooks/block-convention-violation.sh` hoists three `2>/dev/null` redirects
  off the command substitutions they sat inside.** GNU Bash execs the body of a
  command substitution in the substitution's own subshell, instead of forking a
  second time, only when that body carries no redirection of its own (Command
  Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). So `v=$(cmd 2>/dev/null)`
  costs two process creations to run one program where
  `{ v=$(cmd); } 2>/dev/null` costs one, and on the Windows Git Bash hosts this
  marketplace targets a fork is a full process creation. The three sites are the
  convention resolver fork, the `rev-parse --absolute-git-dir` sequencer probe,
  and the `config --get alias.<sub>` probe that runs for every non-builtin git
  subcommand, which is the one of the three on the per-tool-call path. Counted
  from the kernel with `strace -f -e trace=clone,clone3,fork,vfork,execve`
  (a PATH shim cannot see a fork that never execs, and `bash -x` prints one line
  either way), process creations per invocation: cold-cache stdin-form commit
  **34 → 31**, warm-cache commit **19 → 18**, non-builtin git subcommand
  **14 → 13**, `echo hello` and `git status --short` unchanged at 11. `execve`
  is unchanged at every one of those, which is the evidence this drops latency
  rather than work. Verdicts are unchanged: each redirect now sits on a group
  holding exactly one command, so the group's status is still that command's and
  nothing extra is silenced. The contract test gains a per-site kernel-trace
  budget assertion that fails when a redirect moves back inside its
  substitution.

## [0.32.18]

### Changed

- **`block-hook-bypass` no longer forks for work that had no process in it.**
  On a benign Bash call the guard created seven processes and executed none,
  so every exec census (the PATH-shim spawn census, `run-guards.test.sh`'s
  dirname/sed pin, an xtrace command count) read it as free. Six were the
  guard's own: an eager `SUBJECT=$(hook::extract_bash_subject ...)` at file
  scope, feeding a telemetry envelope that is off by default; a
  `$(strip_literals ...)` around a builtin-only function; and four
  `done < <(printf ...)` line loops (the literal strip and the three
  per-segment scans). The seventh is `$(hook::buffer_stdin)`. After: the
  subject is derived inside `emit_tel`, behind the start-stamp and sink gates;
  the strip assigns through a nameref (`strip_literals_to`); and one fork-free
  splitter (`split_lines_to`, a sentinel-prefixed IFS split under `set -f`, so
  blank lines and runs of newlines arrive exactly as `read` delivered them)
  feeds the strip and fills `NORMALIZED_SEGMENTS` once, as an array the three
  scans iterate. `return` and `continue 2` inside those loops reach the same
  scopes as before, since neither loop shape ran its body in a subshell.
  Verdicts are unchanged: 244 paired runs against `origin/main` (61 commands,
  Bash and PowerShell payloads, standalone and dispatched, plus 70 KiB
  single-line and 3000-line commands) agree on exit code and first stderr
  line, and the 611-case contract suite passes. The seventh creation,
  `$(hook::buffer_stdin)`, is gone too: #3838 landed the fork-free
  `hook::buffer_stdin_to` in `lib/hook-utils.sh` and this guard now calls it,
  so the guard's own share on a benign Bash call is zero processes.
  Kernel census with `strace -f -e trace=clone,clone3,fork,vfork,execve` on
  the dispatched path (`run-guards.sh block-hook-bypass.sh`, this repository
  as cwd, `HOOK_TELEMETRY_SINK` unset), guard share = count minus a no-op
  guard dispatched the same way, three identical repeats: benign
  `git status --short` creations **7 -> 0**, execve **0 -> 0**; blocked
  `echo hi > notes.md` creations **10 -> 4**, execve **1 -> 1**. Whole Bash
  dispatcher on the benign payload: creations **36 -> 30**, execve **3 -> 3**
  (bash plus the two primed `jq`). The unchanged execve column is the
  evidence this is latency, not removed work. The contract suite now pins
  the guard's benign share at exactly 0 by the same instrument, and skips
  visibly where strace is absent.

## [0.32.17]

### Changed

- **`block-noncanonical-commit` no longer forks for work that had no process
  in it.** On every Bash and PowerShell call the guard created two processes
  of its own and executed none, so the PATH-shim census read it as free. One
  of the two was this file's: an eager
  `SUBJECT=$(hook::extract_bash_subject ...)` at file scope, feeding a
  telemetry envelope that is off by default and that the verdict never reads.
  It is now derived inside `emit_tel`, behind the start-stamp and sink gates.
  On the blocked multi-line commit path two more forks carried a string out
  of a builtins-only function: `$(effective_dir ...)` (three call sites) and
  `$(explicit_git_dir ...)` are now `effective_dir_to` and
  `explicit_git_dir_to`, nameref assignments. Off the common path, a `!`
  alias reparse spent one `$(printf '%q')` per trailing argument, now
  `printf -v`; and the PowerShell lane spent `$(cd ... && pwd)` on the plugin
  root whenever `CLAUDE_PLUGIN_ROOT` was unset, now the path itself. Verdicts
  are unchanged: 218 paired runs against `origin/main` (96 payloads: 85 Bash,
  9 PowerShell, 2 Write-tool, standalone and dispatched, four
  repository shapes including an in-progress merge, every `-m` spelling the
  guard matches plus exempt, stdin, alias, `bash -c` wrapper, env-prefix,
  quote-split, ANSI-C, CRLF, U+2028, BOM and zero-width forms, 70 KiB and 20
  KiB commands, plus 13 payloads under a `PATH` with no `git`) agree on exit
  code, stdout and stderr, 11 telemetry envelopes captured through a stub sink
  agree on subject and form, and the contract suite passes. With the shared
  parser's `< <(printf ...)` gone from `lib/hook-utils.sh` (0.32.13, #3878),
  a benign Bash call now creates no process at all in this guard, so the "at
  most two spawns" line in #3514 is met on creations (0) and on execve (0);
  the PowerShell lane's remaining creations live in
  `lib/powershell/ps-command.sh`. Kernel census with
  `strace -f -e trace=clone,clone3,fork,vfork,execve`, guard share =
  dispatched count minus a no-op guard dispatched the same way, this
  repository as cwd, `HOOK_TELEMETRY_SINK` unset, against `main` at
  `1b681862` (after #3878): benign `git status --short` and single-line `-m`
  creations **1 -> 0**, execve **0 -> 0**; blocked multi-line `-m` **5 ->
  2**, execve **1 -> 1**; non-builtin subcommand (persisted-alias probe) **6
  -> 4**, execve **2 -> 2**; blocked inline `!` alias **10 -> 6**, execve
  **3 -> 3**; PowerShell `git status` **14 -> 12**, execve **3 -> 3**. The
  same guard measured against the pre-#3878 `main` read one creation higher
  on each side of every row, the parser's. The unchanged execve column
  is the evidence this is latency, not removed work. The contract suite now
  pins the benign share, the blocked-path delta and the alias reparse by the
  same instrument and skips visibly where strace is absent. Not measured on
  a Windows host: the per-spawn price there is the multiplier on these
  counts, and the counts are what moved.

## [0.32.16]

### Fixed

- **A guard that could not run now says so (#3528).** Every hook in the set
  declared `set -uo pipefail` and, with one exception, installed no trap, so a
  hook that died between its first line and its own final `exit` (an unbound
  variable, a helper that no longer existed, a `source hook-utils.sh` that
  failed) ended with whatever status the last command had, usually 1, and
  wrote nothing of its own. Claude Code treats any status other than 0 and 2
  as a non-blocking error: the tool call proceeds, and the transcript records
  "exit 1, stderr: (none)". For a PreToolUse blocking guard that is
  enforcement silently skipped, which is what `claude-ops`' unsurfaced-failure
  detector recorded for `block-windows-drive-tmp` and `cli-flag-verify`.
  New `hooks/abort-boundary.sh` is the shared boundary the report asked for,
  lifted from the handler `block-hook-bypass` already carried (#3130 F5):
  `guard::abort_boundary <name> <event> <open|closed> <chosen-status>...`
  installs an EXIT trap that passes the chosen statuses through untouched and
  turns any other into one stderr line naming the hook and the status plus a
  `systemMessage` / `additionalContext` document, then exits with the declared
  posture. The handler clears its own trap first, uses builtins only, and
  depends on nothing from `hook-utils.sh`, so it still reports the case where
  that library failed to load (each hook's `source hook-utils.sh` now exits 70
  on failure instead of falling through into undefined `hook::` calls).
  Per-hook postures, each written beside its install line: **fail-open** for
  all fourteen registered hooks and the dispatcher. The blocking guards
  (`block-convention-violation`, `block-dangerous-git`,
  `block-exported-msys-pathconv`, `block-hook-bypass`, `block-no-verify`,
  `block-noncanonical-commit`, `block-windows-drive-tmp`,
  `hardcoded-path-check`, `secret-pattern-detection`) choose 0 and 2; the
  advisory hooks (`cli-flag-verify`, `flag-commit-pr-skill-bypass`,
  `skill-reference-verify`, `stale-path-verify`, `workflow-resilience-check`)
  choose 0 only. Fail-open is the status quo enforcement on abort for every
  one of them, so nothing any guard permits or denies changes; the notice is
  the only delta, and flipping a guard to fail-closed is one word on its
  install line. `run-guards.sh` installs the same boundary around its own
  prologue and merge (an abort there skipped every guard of the event), primes
  `.hook_event_name` in its existing jq call so its notice names the event
  (looked up by name among the primed filters, never by position, so a filter
  added ahead of it cannot move the event), and releases the trap before its
  deliberate aggregated exit, so a non-block
  status a guard returns still surfaces as before. `block-hook-bypass`'s
  bespoke handler is replaced by the shared one; its crash test passes
  against it unchanged in expectation. New `hooks/abort-boundary.test.sh`
  reads the registered set from `hooks.json`, forces a `set -u` abort in every
  registered hook on a copy of the plugin and asserts exit 0 plus a notice
  naming the hook, the status, and an event it is registered for; forces the
  abort mid-hook through a failing shared helper on one blocking hook (on a
  payload the shipped guard still denies) and one advisory hook; checks the
  dispatched path keeps a sibling's deny beside an aborting guard and merges
  two notices into one document; checks chosen statuses pass through with no
  output; checks no registered hook or sourced library installs an EXIT trap
  of its own (bash keeps one per shell, so a second would replace the boundary
  and restore the silent abort); and checks the handler ends the process once
  when its own body
  fails. A/B against a pristine `origin/main` export: every guardrails contract
  suite produces the same assertion lines on both trees (the injected-crash
  fixture aside), and the same 71 payloads through the dispatcher and the
  standalone guards agree on exit code, stdout, and stderr. Kernel census
  (`strace -f -e trace=clone,clone3,fork,vfork,execve`) of the whole Bash
  dispatcher on a benign `git status --short`, three repeats each side:
  creations **23 -> 23**, execve **2 -> 2**; the boundary adds no process.
  Wall clock on the Linux CI host moved about 2 to 5 ms at p50 (n=20), which
  is the eight isolation subshells each opening the boundary file and
  returning on its include guard. Not measured on a Windows host.

## [0.32.14]

### Changed

- **PostToolUse verifiers and PreToolUse telemetry drop leftover
  helper-capture forks.** `skill-reference-verify`, `stale-path-verify`,
  and `cli-flag-verify` call `repo_root_to` / `repo_relative_path_to`
  in-process; `hardcoded-path-check` and `secret-pattern-detection` use
  `normalize_path_to` (and `_to` relative-path forms) instead of
  leftover `$(hook::normalize_path)` / `$(hook::repo_relative_path)`
  captures. GNU Bash runs command substitution in a subshell even for builtins
  (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
  non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
  Creation). Kernel census
  `strace -f -e trace=clone,clone3,fork,vfork,execve` on a Write with no
  skill refs: 18→17 clones (execs unchanged). Clean secret-pattern Write:
  10→8 clones (PATH-visible execs unchanged). Isolation `$(source …)`
  forks are unchanged (#3685). Finding text and redaction are unchanged.

## [0.32.13]

### Changed

- **Synced `hooks/hook-utils.sh` drops leftover forks in the command tokenizer
  and path helpers.** `hook::bash_parse_segments` walks `${cmd:i:1}` instead of
  `read -N1` from a process substitution, and `$'…'` bodies decode through
  `ansi_c_decode_to` (`printf -v`) instead of `$(ansi_c_decode)`. `repo_root`
  and `repo_relative_path` gain `_to` forms so a caller does not pay a capture
  subshell around the necessary git process or around builtins-only work.
  GNU Bash runs command substitution in a subshell even for builtins
  (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
  non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
  Creation). Kernel census `strace -f -e trace=clone,clone3,fork,vfork,execve`
  over 5 plain parses plus 5 with a `$'…'` word: 15 clones → 0. Tokenizer
  argv, unresolved-root fallback, and relative-path redaction are unchanged.

## [0.32.12]

### Changed

- **Synced `hooks/hook-utils.sh` drops leftover forks on the stdin and notice
  paths.** `hook::json_escape` no longer pipes through `tr`; `hook::emit_channels`
  writes through `json_escape_to` instead of `$(json_escape)`; the fractional
  `read -t` slice uses a Bash 4+ version check (CHANGES bash-4.0-alpha)
  instead of a TMPDIR probe file; `notice_once`
  reads the marker with `read` and creates or prunes the skip-notice directory
  once per process. GNU Bash runs command substitution in a subshell even for
  builtins (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
  non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
  Creation). Kernel census `strace -f -e trace=clone,clone3,fork,vfork,execve`
  over 20 calls: `json_escape` 60→0 creations (20 `tr` execs→0);
  `emit_channels` 240→0; `resolve_read_slice_to` 20→0; `notice_once` 79→3.
  Per `buffer_stdin_to` fire: 4→3 creations; PATH-visible `jq` execs unchanged.
  Notice JSON, timeout resolution, and skip-notice latching are unchanged.

## [0.32.11]

### Changed

- **The always-on Bash dispatcher spends one `jq` process, not two, and
  captures stdin in-process.** `hook::buffer_stdin_to` writes the payload
  into a caller variable with `printf -v` so `INPUT=$(hook::buffer_stdin)`
  is no longer a command-substitution subshell (GNU Bash forks even when
  the body is only builtins: Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). Passing the dispatcher's
  prime filters fuses the JSON completeness check with field extraction:
  the remaining two PATH-visible execs on a benign `git status --short`
  were `jq -e .` plus `jq_fields`; they are now one `jq`. Isolation
  `$(source …)` forks are unchanged. Spawn census through a stable PATH
  shim (`plugins/performance/scripts/spawn-census.sh`), `HOOK_TELEMETRY_SINK`
  unset, this repository as cwd: `git status --short` **2 → 1** (`2 jq` →
  `1 jq`); `echo hello` **2 → 1**. Guards and formatter hooks that used
  the print form now call `_to` so the capture fork is gone there too.
  `_to` locals (library and the dispatcher's override) use a `__hu_` /
  `__rg_` prefix so a caller dest named `input` or `dest` still receives
  the payload.

## [0.32.10]

### Changed

- **The always-on Bash dispatcher no longer spends git processes on a
  command that cannot be a commit.** Two leftover execs on a benign
  `git status --short`, and one on every command including `echo hello`:
  `block-noncanonical-commit` asked git for `alias.status` (and then
  `alias.status.command`) even though git-config ignores aliases that hide
  current builtins
  (https://git-scm.com/docs/git-config, fetched 2026-09-06: "aliases that
  hide existing Git commands are ignored except for deprecated commands"),
  and `block-convention-violation` ran `git rev-parse --show-toplevel` to
  load a convention pattern before knowing the command was a commit or
  `gh pr create`. After: builtins are not probed (a leftover
  `alias.status = commit` can no longer false-block `git status`), and
  the convention pair loads on first need. Persisted aliases that are
  not builtins (`git ci`, `git qc`) still resolve as before. Deprecated
  builtins stay probed: git.c marks `whatchanged` DEPRECATED, and git
  2.51+ honors `alias.whatchanged = commit` (t/t0014-alias.sh). The skip
  list is names that were already builtins in git 2.25, so later names
  (`bugreport`, `maintenance`, `diagnose`) stay probed on an older git
  that can still alias them. Asking the installed git for its builtin
  list would put a spawn back on every `git status`.
  Spawn census through a stable PATH shim
  (`plugins/performance/scripts/spawn-census.sh`), `HOOK_TELEMETRY_SINK`
  unset, this repository as cwd. Counted PATH-visible execs:
  `git status --short` **5 → 2** (`3 git` + `2 jq` → `2 jq`);
  `echo hello` **3 → 2** (`1 git` + `2 jq` → `2 jq`). Same-session wall
  on this measurable Linux host (spawn floor 0.4 ms, spread 2.26×,
  n=20 after 2 warmup): `git status --short` p50 58 → 42 ms, p95 59 →
  43 ms. The milliseconds are context; the durable figure is the three
  git processes that disappeared. Isolation forks and the two primed
  `jq` parses are unchanged.

## [0.32.9]

### Changed

- **The Bash dispatcher and the always-on git/commit guards parse
  `ps-command.sh` only on a PowerShell payload.** `ps::classify_git_command`
  returns 0 immediately on Bash after setting `PS_SAFE_COMMAND`, so a
  file-scope `source` of that ~41 KB classifier was parse tax with no behavior.
  The dispatcher still accepts `--lib` on the command line (the include guard
  still makes a later `source` a no-op) but defers the parse until `.tool_name`
  is known, and skips it when that name is `Bash`. Each guard that still has to
  run alone sources the classifier inside `if [[ "$TOOL_NAME" == "PowerShell" ]]`,
  the same shape `block-hook-bypass` already used. Isolation subshells do not
  inherit the include guard unless the parent sourced first, so both the
  dispatcher skip and the per-guard lazy source are required; dispatcher-only
  would parse the file once per isolation fork on Bash.
  Spawn census through a stable PATH shim
  (`plugins/performance/scripts/spawn-census.sh`), `HOOK_TELEMETRY_SINK` unset,
  benign `git status --short` payload: counted PATH-visible execs stay at
  **5** (`3 git` + `2 jq`). `bash -x` `source …/ps-command.sh` lines: **5 → 0**.
  Wall clock on this measurable Linux host (spawn floor 0.5 ms, spread 1.78×,
  n=20 after 2 warmup): p50 51.9 → 46.8 ms, p95 53.8 → 48.1 ms. The milliseconds
  are context; the durable figure is the five classifier parses that
  disappeared.   An unprimed payload still loads the library so a PowerShell
  command whose jq cache missed cannot reach a guard with `ps::` unbound.
  `block-noncanonical-commit` compares `-m` values against
  `PS_HERESTRING_PLACEHOLDER` only when the classifier defined it, so a Bash
  single-line `-m` does not abort under `set -u`.
  What each guard checks is unchanged.

## [0.32.8]

### Fixed

- Four in-place corrections inside already-released entries, each replacing a literal
  machine-specific path that the org detector reads as a leaked path. In `[0.12.2]` the sentence
  about the driver's macOS `Shared` exclusion names the directory instead of spelling its full
  path. In `[0.9.8]` the widened-root examples become `<drive>:\Projects\…` and `<drive>:\Dev\…`.
  In `[0.9.7]` the checkout-parent example becomes `<drive>:\repos\…` and the two undetected-path
  examples become `<drive>:\Projects\…` and `<drive>:\Dev\…`. Every entry still claims exactly what
  it claimed, and the drive letter was never the point in any of them.

## [0.32.7]

### Changed

- **Telemetry envelope at contract 1.1: the session id rides on the spine.**
  The synced `hooks/hook-utils.sh` copies the payload's `session_id`,
  `prompt_id`, `tool_use_id` and `agent_id` from the buffered `INPUT` onto
  every envelope a guard emits, including guards run under `run-guards.sh`,
  each only when present as a plain id, so the claude-ops per-session report
  lists the guards with no change to the guards themselves (#3758).
  `schema_version` reads `1.1`; no guard behavior changes.

## [0.32.6]

### Changed

- **The Bash dispatcher and every always-on guard locate `hook-utils.sh`
  with parameter expansion, not `dirname`, and the dispatcher copies its jq
  cache helper without `sed`.** A benign `git status --short` on this host
  spent 7 `dirname` execs (one per enabled Bash guard; the default-off
  `flag-commit-pr-skill-bypass` exits before `source`) plus one `sed` to rename
  `hook::jq_fields`, of 13 counted PATH-shim spawns. After: 0 `dirname`, 0
  `sed`, 5 remaining (`3 git` + `2 jq`, the classification work and the one primed
  payload parse). Spawn census through a stable PATH shim, `HOOK_TELEMETRY_SINK`
  unset, same payload: **13 → 5**. Wall clock on this measurable Linux host
  (spawn floor 0.5–0.7 ms, n=20): p50 70.0 → 60.7 ms, p95 73.5 → 62.1 ms.
  The milliseconds are context; on a host whose spawn floor is tens of
  milliseconds the durable figure is the eight PATH-visible execs that
  disappeared.
  `${BASH_SOURCE[0]%/*}` equals `dirname` for every shape BASH_SOURCE takes; a
  dispatched guard still sees the real `dirname` command, not a dispatcher
  shadow. `run-guards.test.sh` pins both the empty shim log and the source
  shape, plus `./run-guards.sh` and a bare `run-guards.sh` / `block-no-verify.sh`
  so the relative `cd && pwd` arm and the `_HOOK_SELF=.` fallback are not
  comment-only. What each guard checks is unchanged.

## [0.32.5]

### Changed

- **The PostToolUse verifier dispatcher spawns only for a file one of its
  verifiers scans.** The `Write|Edit` row in `hooks.json` now carries one
  handler per extension the three verifiers accept (`.md`, `.sh`, `.bash`,
  `.ps1`, `.psm1`), each with an `if: Edit(*.<ext>)` predicate that Claude Code
  evaluates before spawning. A Write to any other file, which every verifier
  early-exited on after paying the dispatcher's spawn, library load and payload
  parse, now spawns nothing: 86.1 ms (26.9 S) to 0 processes on an in-repo
  `.txt`, the matching `.md` row unchanged at 95.8 ms (N = 15, Linux CI host).
  `run-guards.test.sh` pins the predicate set to the union of the verifiers'
  own `case "$FILE"` gates in both directions. What each verifier checks is
  unchanged. Closes #3751; the same issue's `spelling` and `eol-normalizer`
  rows take no predicate, for reasons recorded in this plugin's README budget
  entry.

## [0.32.4]

### Changed

- setup: the per-guard toggle probe reads each guard's effective value from the configured
  option and the manifest default, and no longer claims that an unset toggle means `true`
- setup: dropped the hardcoded guard count and the install-commit-msg rationale sentence
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.32.3]

### Changed

- **The three PostToolUse verifiers read their kill switch before sourcing the
  library.** `cli-flag-verify`, `skill-reference-verify` and `stale-path-verify`
  read `<name>_enabled` through `hook::check_enabled`, which only exists once
  `hook-utils.sh` is sourced; the predicate is now inlined above the `source`
  line, in the one shape `scripts/check-killswitch-hoist.sh` pins to
  `hook::is_enabled`, and that gate scans PostToolUse rows from this change on.
  The saving is stated honestly: in production these three run sourced under
  `run-guards.sh`, which has already loaded the library for its own use and
  whose include guard makes each verifier's `source` cost about 0.05 ms, so the
  hoist recovers almost nothing on the live path. They are held to the rule
  anyway, because one shape is what keeps the gate mechanical, and each
  verifier is also invoked standalone by its own contract test, where the
  disabled path measures 3.1 ms against the 6.1 to 6.5 ms the un-hoisted shape
  costs (N = 15, Linux CI host). Enabled behavior is unchanged.

## [0.32.2]

### Changed

- **`skill-reference-verify` builds its plugin index in one `jq`, not four
  processes per manifest.** The name-to-directory index read every
  `plugin.json` with two `jq` and two `tr` spawns, and this marketplace carries
  74 manifests: 296 processes for a `.md` write citing any skill. Measured on the
  Linux CI host, the loop alone cost 468.5 ms and the whole hook 642.9 ms
  (334.8 spawn-equivalents, S = 2.52 ms); the same manifests through one
  `jq -r … | @tsv` cost 5.7 ms. A manifest jq cannot parse, and any behind it in
  the batch, fall back to the per-manifest read, so a malformed sibling changes
  nothing for the others (pinned by a case with a `{ not json` manifest). Whole
  hook after, same harness: 63.8 ms (33.8 S), against 47.3 ms for a `.md` that
  cites nothing. The batch carries raw fields on non-whitespace separators, not
  `@tsv`: a nameless manifest keeps its empty field in place (a tab would have
  collapsed it and filed the plugin under its skills path), and a declared path
  arrives byte-identical (no backslash escaping). The suite's spawn-count case
  now asserts one invocation handed every manifest, and five new cases pin
  declared `skills` paths (array, string, an undeclared sibling directory, a
  nameless manifest, a backslash in a path) through the batched read. The
  batch keys its bookkeeping on the plugin directory the hook rebuilds from its
  own plugins root, not on the path jq echoes back: on Windows Git Bash a
  native jq echoes the MSYS-converted argument, which would have marked no
  manifest as read and sent every one through the per-manifest fallback. A
  case simulates that echo and pins one invocation.
- **`cli-flag-verify` answers cache hits in-process and gates on a bin name
  before scanning.** On a warm 24 h cache the verifier's whole job was to read
  one file and match one pattern, and spawning it for that cost a bash
  process, the `#!/usr/bin/env` PATH walk for bash, then `mkdir`, `find` and
  `grep`: 88 failed `execve` per warm run on this host, four of the five `env`
  walks being these spawns, at 119 to 136 ms per run. The hook now indexes the
  fresh cache files with one `find` per run (on the first candidate whose bin
  is installed, so a write citing only absent tools pays nothing) and matches
  the cached `--help` text with `=~`; a miss still goes through the verifier,
  which populates the cache. The cache directory, key, window and match pattern
  are one definition, the new `lib/verification/cli-flag-cache.sh`, sourced by
  the hook and the verifier alike: the first hand-copied pattern had dropped
  the `[` terminator, so `--color[=WHEN]` was known cold and unknown warm, and
  a case now pins that notation on both paths plus the absence of any private
  pattern in either script. After, same probe: 55 to 79 ms warm, 34
  `execve` of which 11 fail (the one `env` walk left is the telemetry sink's).
  Ahead of the scan, content that names
  none of the scanned bins exits before the fragment pipeline: the previous
  `-` gate alone passed every hyphenated paragraph. Cases pin zero verifier
  spawns on a hit with findings identical to the miss run, zero `sed` spawns on
  hyphenated prose, and the `--save-dev` versus `--save-developer` boundary on
  both paths.
- **`lib/verification/verify-cli-flag.sh` spends fewer processes on the cache
  path.** `[[ -d ]]` before `mkdir -p`; the 24 h freshness test compares
  against a reference file touched to that timestamp (`printf '%()T'` from
  `EPOCHSECONDS` plus POSIX `touch -t`, one process in place of `find | grep`,
  with the `find` shape kept for Bash before 5.0); the flag match is `=~` over
  the cached text instead of `printf | grep -E`. Four verifier cases pin the
  exact, longer-prefix, and shorter-prefix outcomes cold and warm.

## [0.32.1]

### Changed

- **Vendored `hook-utils.sh` drops two `buffer_stdin` startup subshells and a
  `tr` exec on every `repo_root`.** Timeout and slice resolution write into
  caller variables (`printf -v`) instead of `$( )` / process substitution.
  GNU Bash forks a subshell for both even when the body is builtins only
  (GNU Bash manual, Command Execution Environment). Measured on this host:
  those two wrappers ran in pids distinct from the hook process; after the
  change they share it. `hook::repo_root` spawned `git` + `tr` (2); it now
  spawns only `git` (1), stripping CR in-shell like `buffer_stdin`.
- **Always-on Bash-guard `emit_tel` no longer runs `jq -n` for
  `{tool,subject,form}`.** `hook::json_str_object_to` builds the same compact
  object `jq -nc --arg …` produced (byte-identical on the suite's escape
  cases). The seven always-on PreToolUse Bash guards
  (`block-no-verify`, `block-dangerous-git`, `block-hook-bypass`,
  `block-noncanonical-commit`, `block-convention-violation`,
  `block-windows-drive-tmp`, `block-exported-msys-pathconv`) take that path.
  When `HOOK_TELEMETRY_SINK` is set this was the largest remaining named
  item in this plugin's hook-budget accounting (~1 jq per guard). The
  unwired default path is unchanged (still zero telemetry spawns).

## [0.32.0]

### Added

- **`secret-pattern-detection` and `hardcoded-path-check` now inspect content written
  through the GitHub MCP write tools.** Both guards matched `Write|Edit|NotebookEdit`
  only, so a session could be cleared by them and still push the same secret to a
  repository through `mcp__github__push_files` or
  `mcp__github__create_or_update_file`, a route with no local file to fix afterwards
  and no `pre-commit` content-invariants layer on it. `push_files` is scanned per
  entry of its `files` array, not just the first.

  `mcp__github__delete_file` is deliberately not covered. Its schema carries `owner`,
  `repo`, `path`, `message` and `branch`, and no content: there is nothing for a
  content guard to scan, and a delete cannot introduce a secret or a hardcoded path.
  Naming it would claim coverage that consists of skipping every call.

  Registered as a NEW `hooks.json` row rather than by widening the
  `Write|Edit|MultiEdit|NotebookEdit` matcher, so the always-on write path pays
  nothing for tools it will never see. Three local-only gates are not applied on the
  new lane: the project-scope guard, the git-working-tree requirement, and `git
  check-ignore`. Each is a statement about a local file and an MCP write has
  none; applying the scope guard in particular would have skipped every MCP write,
  which is a silent hole rather than a scope. The path allowlist is reused unchanged.
  `hardcoded-path-check` still resolves its scan root, which is what catches this
  machine's own checkout path appearing verbatim in pushed content.

### Fixed

- **`run-guards.sh` primes `.tool_input.path`, which a guard asking for it would
  otherwise have paid two `jq` spawns per Write/Edit for.** The dispatcher's cached
  `hook::jq_fields` is all-or-nothing per call: one filter it cannot serve sends the
  whole call to an uncached `jq`. Adding the MCP lane's field to the two content
  guards without adding it here cost 50 ms to 60 ms on every authored write. That was
  measured, then fixed, before it shipped. The primed program is now nine filters instead of
  eight: 51 ms before, 52 ms after, median of three 30-run batches per tree.

### Changed

- **`block-hook-bypass` now ships one scratch root exempt instead of none.** The
  `block_hook_bypass_scratch_roots` option was opt-in and shipped empty, which left a
  write target blocked that no `Write|Edit` gate would ever have processed: the host
  temp trees, which the harness's own per-session scratchpad sits under. The measured
  cost of that emptiness was five blocks in one day across four sessions with zero true
  positives. Per ADR 0003 clause 4 that is a wrong SCOPE rather than a wrong oracle, so
  the oracle is untouched and the scope is narrowed.

  **The memory tier is deliberately not a second default.** `<memory_dir>/` (default
  `.work/`) was exempted here and removed again during review, because the
  "gives up no protection" argument does not carry to it: `hook::read_file_path` has no
  `.work/` decline, so `secret-pattern-detection` scans a `Write` to `.work/notes.md`
  today. Exempting Bash redirects there would have let
  `printf '<secret>' >> .work/notes.md` reach disk unscanned while the identical `Write`
  stayed blocked. That is the same content-guard bypass this release closes for the
  GitHub MCP write tools. `docs/conventions/topic-docs/` states as normative that raw output
  including credentials belongs in the memory tier, which reads as an argument for
  exempting it from secret scanning too; making the two guards symmetric that way is a
  widening of a default-on security guard, and ADR 0003 wants firing evidence before one
  of those moves, so it is filed rather than decided. The consequence is that
  `printf '*' >> .work/.gitignore` still blocks: that is `session-flow`'s own documented
  procedure, so the conflict routes to the skill (use `Write`, which is scanned) rather
  than to this guard.

  Exempting these gives up no protection, which is the only reason a default is
  defensible here. `hook::read_file_path`, the library entry every `Write|Edit` content
  guard reads its file through, already declines a temp-tree file when the project root
  lies outside that tree, so such a target was never reachable by the gates this guard
  exists to protect. The exemption's width is exactly the width of the protection it is
  scoped out of.

  The default is gated on `CLAUDE_PROJECT_DIR` naming a project root **outside** the
  temp tree. With no project root it does not fire (without it `hook::read_file_path`
  falls back to git-working-tree membership, under which a temp file inside a fixture
  checkout IS processed). When the project root is itself temp-rooted, the shape this
  repo's own hook fixtures take via `mktemp -d`, a temp file is project content and the
  default stands down. It is not spelled as a static `plugin.json` default, because it
  has no fixed spelling: the scratchpad path carries a session id. It resolves at run
  time.

  The option's own list is still empty by default and now **adds to** the shipped root
  rather than being the only source of one. The kill switch remains the whole-guard
  lever; the shipped root is not removable through the option.

  **A shipped default confirms through symlink resolution before it grants.** The
  lexical compare alone exempts a redirect on its spelling, so a symlink under an
  exempt root pointing into the repository (`/tmp/to-repo -> <repo>`) let
  `echo <secret> > /tmp/to-repo/tracked.py` through while the identical direct path
  blocked. The configured roots document that as a residual on the ground that "an
  operator naming a root is accepting that root's contents", a ground a shipped
  default does not have. The defaults now resolve the target, or its nearest existing
  ancestor, and re-check containment before exempting. Reported as a P1 by an automated
  reviewer on the pull request and reproduced before the fix was written.

  Cost stays on the grant path: the lexical test runs first, so a command that was
  going to block spends no resolver process. A path with no existing component holds
  no symlink, so it is exempted on its spelling, which is the same answer resolution
  would give. Failing closed there would make the verdict depend on whether a directory
  happens to exist on the host rather than on the command. Residual, recorded rather
  than papered over: the check inherits the axis's case-folding, so on a case-sensitive
  filesystem a symlink whose real spelling carries capitals is not resolved and stays
  exempt; closing it needs the target in its original case, which the folded segment
  scan does not carry.

- **`block-hook-bypass` resolves a relative redirect target against the tool call's own
  `cwd`.** The axis previously refused every relative target outright, on the grounds
  that the directory a redirect resolves against is not knowable from the payload. It is
  knowable in the common case: the payload's `.cwd` is where the tool call runs, and it
  is already in `run-guards.sh`'s `PRIME_FILTERS`, so reading it costs a cache lookup
  rather than a `jq` process. A relative target is still refused when the command carries
  a `cd`/`pushd`/`popd`, which moves that directory and whose target this guard
  deliberately does not evaluate, or when the payload names no absolute cwd. The
  refusal set therefore only shrinks, by targets proven placeable. This is what lets
  `printf '*' >> .work/.gitignore` through while `echo x > src/main.py` and
  `cd /etc && echo x > .work/f` still block.

## [0.31.8]

### Changed

- **Vendored `hook-utils.sh` drops two `buffer_stdin` startup subshells and a
  `tr` exec on every `repo_root`.** Timeout and slice resolution write into
  caller variables (`printf -v`) instead of `$( )` / process substitution.
  GNU Bash forks a subshell for both even when the body is builtins only
  (GNU Bash manual, Command Execution Environment). Measured on this host:
  those two wrappers ran in pids distinct from the hook process; after the
  change they share it. `hook::repo_root` spawned `git` + `tr` (2); it now
  spawns only `git` (1), stripping CR in-shell like `buffer_stdin`.
- **Always-on Bash-guard `emit_tel` no longer runs `jq -n` for
  `{tool,subject,form}`.** `hook::json_str_object_to` builds the same compact
  object `jq -nc --arg …` produced (byte-identical on the suite's escape
  cases). The seven always-on PreToolUse Bash guards
  (`block-no-verify`, `block-dangerous-git`, `block-hook-bypass`,
  `block-noncanonical-commit`, `block-convention-violation`,
  `block-windows-drive-tmp`, `block-exported-msys-pathconv`) take that path.
  When `HOOK_TELEMETRY_SINK` is set this was the largest remaining named
  item in this plugin's hook-budget accounting (~1 jq per guard). The
  unwired default path is unchanged (still zero telemetry spawns).

## [0.31.7]

### Changed

- **Two hook suites route their command-level runners through the payload-level
  helpers already sitting in the same file.** `block-dangerous-git.test.sh`'s
  `run_in` is now a call to `run_split` with the fixture directory passed as both
  the payload cwd and the process cwd, the case `run_split` was written to
  generalize. `block-windows-drive-tmp.test.sh`'s `run_win` and `run_posix_host`
  become one-line calls to `run_win_payload` and `run_posix_host_payload`. The
  bodies they drop were re-spellings of those helpers, down to the two message
  assertions `run_win` made whenever the expected exit was 2.
- **Four dead initializers dropped.** `secret-pattern-detection.sh` set
  `VIOLATIONS=""` and `stale-path-verify.sh` set `ls_tag=""`, and each is assigned
  again before its first read: `VIOLATIONS` from `_secret_out` past the clean-scan
  early exit, `ls_tag` from `git ls-files -v` on the line above the only test of
  it. The `RC=0` in `skill-reference-verify.test.sh` and `stale-path-verify.test.sh`
  sits above reads that each carry their own `RC=$?`.
- **`lib/secret-detection/secret-patterns.sh` stops writing a global no caller can
  observe.** `secrets::scan_text` reset `SECRETS_LABELS` and appended each matched
  label to it, but both callers run the function inside a command substitution, so
  that array died with the subshell; the name is now referenced nowhere in the
  repository. Telemetry never read it anyway: `secret-pattern-detection.sh` parses
  the labels back off the function's stdout lines into its own `LABELS` array, and
  still does. The header comment now says stdout is the only channel rather than
  advertising the array.

  Two hook files and one shared lib are in this diff. What is unchanged is
  behavior: no matcher, allowlist, exit code, decision or message differs.

## [0.31.6]

### Fixed

- **`resolve-convention-pattern.sh --help` dropped its entire exit-status list.**
  `usage()` sliced the header with a hardcoded `sed -n '2,40p'` while the header
  runs to line 43, so the banner ended on the words "Exit status:" and never
  showed `0`, `1` or `2`. The slice now stops at the first non-comment line, so it
  cannot drift as the header grows. A blank-line terminator would not work here,
  which is why this needed a different fix from the sibling scripts corrected
  earlier in the same sweep: this header runs straight into `set -uo pipefail`
  with no blank line between, so terminating on a blank line would leak
  executable lines into the banner.

  Found by a verifier while checking an unrelated group, and fixed on the
  canonical with `scripts/sync-resolve-convention-pattern.sh` propagating it to
  this plugin's copy; the two remain byte-identical. All four covering suites
  pass.

## [0.31.5]

### Fixed

- **`lib/git-hooks/pre-commit-content-invariants.test.sh` carried two real-shape
  secret tokens as contiguous literals.** A GitHub-PAT-shaped token at line 74 and
  an OpenAI-shaped one at line 98 sat in the file's own bytes, so
  `secrets::scan_text` returned rc=1 on the suite that tests the scanner, naming
  both by line. The file's path matches none of `secret_allowlisted`'s eight arms
  (twenty globs) or `path_allowlisted`'s seven (sixteen), so the pre-commit hook
  would refuse a commit staging its own test file, and the `secret-pattern-detection`
  guard blocked Write to it. Scanning every tracked file against all twelve
  patterns in `SECRET_PATTERNS` found these two hits and no others in the
  repository. Both fixtures now assemble at runtime, matching the discipline
  `hooks/secret-pattern-detection.test.sh` documents and uses. The assembled values
  are byte-identical to the former literals (40 and 23 bytes, compared with `cmp`,
  not by eye), so every gate invocation in the suite receives the same staged
  content and the suite's output is byte-identical on both sides.

  On the blast radius, stated precisely: the hook is not installed in this
  checkout (`.git/hooks` holds only samples and `core.hooksPath` is unset), so it
  blocked nothing here. It would have bitten anyone who ran `/guardrails:setup
  apply` and then edited this plugin.

  On why CI never caught it: the `gitleaks` lane does run un-gated on every diff.
  Running it locally with this repo's own `.gitleaks.toml` over the pre-fix bytes
  reports no leaks, while the same config on a high-entropy PAT reports one. The
  scanner works; its default `github-pat` rule carries an entropy floor that
  thirty-six identical characters falls under. This repository's own
  `secrets::scan_text` has no entropy floor, which is why only it fired.

### Added

- **The shared `report` helper now has a self-test,** closing the gap the
  previous release recorded under Known issues. It asserts the printed tally
  beside the exit code, runs each child under a stripped environment, and carries
  its own failure counter with an explicit exit rather than reporting through the
  function under test. Seven independent mutants of the helper are killed here
  and none was caught before: returning zero, an inverted comparison, a correct
  status with a zeroed tally, printing nothing, always returning one, counters
  that stop incrementing, and a tally with the two counts swapped.

  Each part of that shape was measured rather than assumed. Under a helper forced
  to return zero only two of the three assertions go red, because the
  zero-failures direction legitimately still passes, so a one-directional test
  would have been decorative. The independent counter is what makes the rest
  work: a version reporting through the ordinary assertion helper prints failure
  lines and still exits zero under exactly the sabotage it exists to catch.
  Stripping the counters from the child environment is not required today,
  but without it, running the suite with those names already set turns all three
  assertions into false reds pointing at a healthy helper.

### Removed

- **A local equality-assertion shadow** whose comment claimed the shared helper
  had no equality primitive. It has had one since the release that stopped a UNC
  path reaching telemetry, and eight sibling suites already call it, so the
  comment would have invited a ninth copy. All twelve migrated assertions were
  mutation-killed individually; every failing path is byte-identical, and the
  only difference is the passing line now carrying the measured value.

## [0.31.3]

### Changed

- **`block-noncanonical-commit.test.sh` calls the shared `report` helper** in
  place of a three-line inline copy. It was the only one of the plugin's 17 hook
  suites not using the helper it already sources. The terminal check changes
  form, so the two spellings were compared by execution across 14 inputs
  including unset, empty, non-numeric, leading-zero and both integer extremes:
  identical exit codes in every case. The suite's ability to fail was proven
  under two mutation classes, one injecting a failing assertion and one
  weakening the gate itself; both turn it red.
- **`require-jq-notice-isolation.test.sh` drops a dead pre-initialization** that
  a `grep -c` capture unconditionally overwrites eleven lines later, with no
  read in between and no path on which the capture is skipped.

  No gate script was modified. All 52 tracked files in the plugin were hashed
  against the previous release: exactly the two suites above differ. A 48-case
  accept-and-refuse corpus across three hook lanes diffs to zero between the two
  revisions, and two deliberate gate weakenings confirm that corpus
  discriminates rather than passing vacuously.

### Known issues

- **Nothing self-tests the shared `report` helper.** With the inline copy gone,
  a broken helper combined with a weakened gate would leave none of the 17
  suites red, where one previously stayed red on its own terminal check. That
  protection was incidental rather than designed and was already absent for the
  other 16 suites; single-fault regressions are still caught. A self-test of the
  helper is the mitigation, mirroring the one the repo-wide harness already has.

## [0.31.2]

### Changed

- **Vendored `hook-utils.sh` builds the telemetry envelope and reads `file_path`
  with shell builtins.** `hook::emit_telemetry` no longer spawns two jq
  processes, a mktemp and an rm per run: the envelope is assembled in the shell
  as one compact line (the same document jq produced, now `jq -c` shaped), with
  jq kept only as the fallback for a data object the builtin compactor cannot
  prove. `hook::read_file_path` takes `.tool_input.file_path` without jq on the
  well-formed payload shape and resolves the file, project root and temp roots
  with one batched `realpath` instead of one process each. Same verdicts, same
  emitted path, same sink record; phase 4b of the hook-performance program
  (#3623). The copy is bumped because `scripts/sync-hook-utils.sh` keeps every
  carrying plugin byte-identical.

## [0.31.1]

### Changed

- **Guards stop spending processes on work their own inputs rule out.** Four
  always-on guards did expensive setup before checking whether the payload could
  ever produce a finding. `skill-reference-verify` built a plugin name-to-directory
  index from every plugin manifest (two `jq` processes each, 74 manifests in this
  marketplace) before looking at whether the written content cites a skill at all;
  the index is now built once, only when the reference scan has produced a
  candidate. `stale-path-verify` listed the whole git index on every write; it now
  does so only when the content carries an inline-code token to adjudicate.
  `cli-flag-verify` ran its fragment pipeline on content that cannot contain a flag;
  a `-` is now required before any of it runs. Four guards resolved the repo root
  through a `$(dirname …)` subshell, which is a fork per call on Windows Git Bash,
  and now use parameter expansion. Every decision is unchanged: the guards' contract
  tests hold, and the exit code and JSON output are byte-identical on benign and
  must-fire payloads alike. Measured on Windows Git Bash against the same tree in a
  paired run, PostToolUse of a short in-repo markdown file fell from 368.4 to 79.3
  spawn-equivalents.
- **The convention patterns are resolved once per convention change, not once per
  command.** `block-convention-violation` forked the convention resolver twice on
  every Bash and PowerShell tool call, because the resolver answers one key per
  call. That cost 12.8 spawn-equivalents on every command the agent ran, to
  re-derive an answer that changes only when the convention files change, and the
  cached form measures 3.0 in the same paired run. The pair is
  now cached per repo root under the plugin data directory and invalidated by mtime
  against the team markdown, the well-known neutral YAML, and an explicit
  `convention_source` target when one is declared. The resolver itself is untouched
  and remains the only authority for what a pattern is. With no plugin data
  directory the gate does not cache and behaves exactly as before.
- **The convention cache also notices a convention file that disappears or
  appears.** An mtime comparison against a file that no longer exists reads as
  fresh, so a cache warmed while the team markdown, the well-known YAML, or an
  explicit `convention_source` target existed would have kept enforcing a policy
  the team had since deleted, where the resolver answers no enforcement. The cache
  entry now records each dependency with its existence at warm time, and a
  recorded-as-present file that is now missing, or a recorded-as-absent file that
  now exists (even with an older mtime, as a restore from an archive produces),
  re-resolves. The warm path still forks the resolver zero times.
- **The four guards that anchor the repo root on the written file's directory
  answer as `dirname` did for a root-level path.** The parameter expansion that
  replaced the `dirname` fork produced an empty string for `/file.md`, which the
  root helper read as the process working directory. It now yields `/`, so the
  anchor for every path shape is the one the fork gave.
- **`cli-flag-verify`'s flag-shape pre-gate is covered by its contract test.**
  Content with no `-` character is proven to spawn no scan process, and content
  carrying a `--flag` is proven to report the identical finding it reported before
  the gate existed.

## [0.31.0]

### Changed

- **One hook process per event instead of one per guard.** The always-on guards are
  now registered through `hooks/run-guards.sh`, a dispatcher that reads stdin once,
  extracts the payload fields with one `jq` process, and sources each guard in turn
  inside that one bash process. Per Bash/PowerShell call this is one hook process
  where there were eight; per Write/Edit it is one where there were three on
  PreToolUse and one where there were three on PostToolUse. Every guard still ships as
  its own script with its own contract test, kill switch, and telemetry envelope, and
  decides exactly as before; the dispatcher owns only the spawn shape, the exit-code
  aggregation (2 wins, every guard still runs), and the merge of several guards'
  `additionalContext` into the one JSON document a hook process may emit. Measured on
  the reference Windows host with a benign `git status` payload the per-Bash-call set
  fell from about 2,450 ms of summed hook time across eight processes to about
  1,220 ms in one; that is still above the hook-budget convention's 1 s typical
  ceiling, and the README's "Hook budget accounting" section carries the per-guard
  figures and the remaining remediation.
- **The dispatcher no longer shadows `dirname`.** Its spawn-saving `dirname` shell
  function was inherited by every guard it sourced, and diverged from GNU `dirname`
  for `/foo` (empty, not `/`) and `/a/b//` (`/a/b`, not `/a`). The helper is now
  `run_guards::script_dir`, used only to locate the dispatcher's own directory, so a
  dispatched guard's `dirname` is the real command again. Each guard's opening
  `dirname` exec therefore returns (about 80 ms each on the reference Windows host);
  the README's accounting was measured with the shadow in place and has not been
  re-measured.
- **Several guard documents without `jq` are never concatenated.** A hook process may
  emit exactly one JSON document, so when two or more guards emit and `jq` is absent
  (or the merge fails) the dispatcher emits the document carrying a blocking decision
  (`"decision":"block"`, `"permissionDecision":"deny"`, then `"ask"`), else the first,
  and prints each dropped document to stderr with a `run-guards: dropped without jq:`
  prefix so the drop stays visible.

## [0.30.5]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.30.4]

### Changed

- setup's install-commit-msg flow carries a rationale line: hook provisioning, not retirement detection of a repo artifact (customization-consistency Phase 2c)

## [0.30.3]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.30.2]

### Fixed

- **`block-windows-drive-tmp` treats a single-quoted path-qualified writer as a
  command.** `"/usr/bin/mkdir"` was recognized; `'/usr/bin/mkdir' -p /tmp/x`
  still missed because the quote class was `"` only. Both quote styles are
  accepted at command position, matching `segment_destination_operand`. Quoted
  and unquoted command-position patterns are separate (bash ERE has no
  backrefs), so `echo 'run mkdir' /tmp/x` is not treated as a writer. The
  patterns are plain string assignments, not `cat` heredocs, so the hot
  path does not fork.

## [0.30.1]

### Fixed

- **`block-windows-drive-tmp` matches a write utility invoked by absolute path.** The
  command-lane verb anchor was `(^|[[:space:]])`, so `/usr/bin/mkdir -p /tmp/x` (and the
  same spelling of `touch`, `tee`, `cp`) slipped through. An optional `[^[:space:]]*/`
  prefix is accepted only in command position (start of the segment, or after
  `sudo`), including a quoted executable (`"/usr/bin/mkdir" -p /tmp/x`). A
  mention such as `echo /usr/bin/mkdir /tmp/x` or `cat /some/path/mkdir /tmp/x`
  stays allowed. A verb-shaped substring such as `./bin/mkdirs` still is not.

## [0.30.0]

### Fixed

- **`block-windows-drive-tmp` now sees a `Write`, not only a command.** The guard
  exists to stop a Windows drive-root temp write (#2594), and it missed one: on
  2026-08-30 an empty `C:\tmp\tmp.rSFIkHm5DO` was created and nothing fired. The
  hook read `.tool_input.command`; a `Write` payload carries `file_path` instead,
  so `hook::jq_fields` produced an empty `COMMAND` and the `[[ -n "$COMMAND" ]]`
  early exit returned before any matcher ran. The guard covered command-shaped
  writes and not tool-shaped ones. It now also reads `.tool_input.file_path` and
  `.tool_input.notebook_path`, and the early exit tests both doors. Verified
  repro-first: the four seeded spellings (`C:\tmp\…`, `/tmp/…`, `/c/tmp/…`,
  `C:/tmp/…`) exit 0 against the unmodified hook and 2 against this one.
- **A jq-less Linux or macOS host can edit files again.** Widening the matcher
  to `Write`/`Edit`/`MultiEdit`/`NotebookEdit` had a consequence the widening
  itself did not carry: the non-Windows host gate sat BELOW `hook::buffer_stdin`
  and `hook::require_jq_blocking`, so on a host without `jq` on `PATH` every
  file edit took the fail-closed `exit 2`, on a platform where `/tmp` is the
  real POSIX temp and this guard can never find a violation. The host gate now
  runs first, immediately after `hook::check_enabled` (which already exits
  without draining stdin, so the shape is not new). Reading `OSTYPE` needs
  nothing from the payload. **The Windows path is unchanged**: the case falls
  through and `buffer_stdin` rc 2, jq absence, an unparsable payload, NUL
  bytes and `MAX_COMMAND_LEN` all still fail closed in the same order.
  Confirmed on a real jq-less `PATH`: the previous commit exits 2 on a Linux
  `Write` and this one exits 0. That simulation is host-dependent (it needs
  `jq` in a directory that does not also host `bash` and coreutils), which is
  the portability constraint `require-jq-notice-isolation.test.sh` records, so
  the committed regression test does not rely on it and asserts the ordering
  from an xtrace instead: neither `buffer_stdin` nor `require_jq_blocking` is
  reached. Both appear before the fix and neither after it.
- **Deliberate posture change, stated rather than silent:** on a NON-Windows
  host this guard no longer fails closed on `jq`'s absence, for the Bash lane
  either. That #2146 posture is kept in full on Windows. It is dropped only
  where the guard has no opinion at all. `/tmp` is the real POSIX temp there,
  so every exit 2 it produced was a false positive by construction.
- **A `tmp` directory under a single-letter parent no longer blocks.**
  `D:\a\tmp\x` matched: after slash-normalization the drive colon satisfied the
  left boundary of the MSYS `/<drive>/tmp` alternative, so `d:` + `/a/tmp` read
  as a drive root. The identical MSYS spelling `/d/a/tmp/x` was allowed the
  whole time, so one sink decided two ways. The defect predates the file-path
  lane, and the command lane blocked `mkdir -p D:\a\tmp\x` too, but the lane made
  it reachable from every write, so it is fixed here rather than inherited.
  The MSYS alternative is now two arms, because a `:` on the left is ambiguous
  and the two readings decide oppositely. A DRIVE SPEC, exactly one
  alphanumeric at a word boundary, no longer satisfies the boundary; every
  other colon still does, including a PowerShell PARAMETER colon, so
  `Set-Content -Path:/c/tmp/x` keeps blocking exactly as its space-bound twin
  does. Excluding `:` outright, which a first attempt did, would have dropped
  that whole class. The narrowing was then swept exhaustively against the
  shipped matcher: every ASCII printable as the immediate left neighbor,
  every two-character context ending in a colon, nine drive letters in eight
  surrounding contexts, and the colon-bearing shapes a sweep alone does not
  reach, 1,702 probes. **All 266 changed verdicts are the drive-spec
  reading**: 192 `<non-alnum><alnum>:` contexts, 72 explicit `X:\a\tmp` probes,
  the leading bare `:`, and `D:\a\tmp` itself. Every real drive-root spelling
  still matches. Two accepted residuals, both unchanged from the shipped guard
  rather than introduced: a PATH-style list (`PATH=/usr/bin:/c/tmp cmd`)
  presents the multi-character token shape and still matches, and a remote spec
  with a single-letter host (`ssh u@h:/c/tmp/x`) now reads as a drive spec and
  does not. It names a path on another machine, which this guard never
  governed. Pinned repro-first on both lanes.

### Added

- **A `Write | Edit | MultiEdit | NotebookEdit` matcher registration for the same
  guard.** The script change alone would have been inert: without the second
  `hooks.json` registration the hook never receives those payloads. It is a
  SEPARATE PreToolUse group, not a widening of the existing `Write|Edit|
  NotebookEdit` matcher string, so `secret-pattern-detection` and
  `hardcoded-path-check` do not silently acquire `MultiEdit`, and not a widening
  of `Bash|PowerShell`, which would have attached seven command-lane guards to
  every file write. Claude Code fires every group whose matcher matches, so a
  `Write` now matches two guardrails groups, but this hook appears in exactly
  one of them, so it still fires once per tool call.
- **A `file-path` telemetry form**, alongside `redirect` / `write-utility` /
  `too-long`. The privacy floor is unchanged: `subject` is the bare tool name on
  this lane (`Write`), and the target path never reaches the envelope.

### Changed

- **Both doors feed one matcher.** The file-path lane calls the shipped
  `has_drive_root_tmp()`, and there is no second matcher, so every spelling the
  command lane blocks and every one it permits (`%TEMP%` expansions, `/var/tmp`,
  `./tmp`, `foo/tmp`, `/tmpdir`, `C:/tmp2`, UNC `\\server\tmp`) decides
  identically on a `Write`. The lane needs none of the command lane's inference:
  on `Write`/`Edit` the path IS the write target, so there is no redirect to
  parse, no producer-utility whitelist, and no segment splitting.
- **Case folding is pure shell.** `printf | tr` was a fork AND an exec (~280 ms
  together on Windows Git Bash) to fold one character class; `${var,,}` does the
  same work in-process. That removes two spawns from the existing per-Bash-call
  cost as well, and keeps the new per-Write lane from adding them.
- **The command lane is skipped outright on a file-path payload.**
  `has_redirect_to_drive_root_tmp` runs `mask_quoted_redirect_ops` in a command
  substitution, and forking to scan an empty string would be per-Write budget
  spent to reach a foregone answer.
- **The telemetry subject resolves inside `emit_tel`.** `hook::extract_bash_subject`
  runs in a command substitution, and that fork was paid on every tool call even
  with no telemetry sink wired, which is the default, and would now be paid on every
  `Write` to obtain a constant, since the helper returns the bare tool name for
  any tool but Bash. Same shape as the plugin's other lazily-resolved telemetry
  fields.

### Notes

- **Fail-closed posture is unchanged and now covers the new field.** NUL-byte
  handling, `hook::buffer_stdin` rc 2, jq absence and `MAX_COMMAND_LEN` all
  behave exactly as before; a NUL in `file_path` fails closed by the same
  already-shipped check, because only PATH fields were added to the
  `hook::jq_fields` call. Content fields (`content` / `new_string` /
  `new_source`) are deliberately NOT requested: `HOOK_JQ_FIELDS_NUL` is computed
  across every requested field, so reading them would make this guard block on a
  NUL anywhere in a file body, which is hardcoded-path-check's concern, not this
  one's.
- **No length ceiling on the file-path lane, by decision.** `MAX_COMMAND_LEN`
  exists because the command lane walks its string character by character twice
  before matching; the path lane runs three EREs with no tokenization, detection
  does not degrade with length, and a blocking ceiling would only add a
  false-positive class. The payload stays bounded by `hook::buffer_stdin`.
- **Measured budget share** for the widened surface is recorded in the README's
  hook-budget accounting, alongside the ADR 0003 sweep for the new lane.
- **Two test-fidelity gaps closed alongside the lane.** The `hooks.json`
  registration is the half of this change without which the script edit is inert,
  and it is now asserted, by splitting the matcher on `|` and comparing the exact
  alternative set rather than substring-searching it (a containment test for
  `Edit` can never fail while `MultiEdit` passes, and a matcher with the pipes
  removed routes nothing while satisfying every containment check). And the MSYS
  `/<drive>/tmp` cases build their payloads through local builders that set
  `MSYS_NO_PATHCONV` explicitly. MSYS argv rewriting converts an argument only
  when the argument is *entirely* a POSIX-absolute path, so `/c/tmp/x` becomes
  `C:/tmp/x` while `mkdir -p /c/tmp/x` passes through untouched. Every command
  fixture here is multi-token and was therefore already safe through the shared
  `command_json`; setting it explicitly keeps a future lone-path fixture from
  silently becoming a drive-letter payload. The shared helper's path-payload
  builders (`write_json` and siblings) already set it, and the helper is
  duplicated per plugin **by convention**, per
  `docs/conventions/shell-test-helpers/README.md`. It is explicitly outside
  `check-cross-plugin-source-drift.sh`'s scope (the copies live at different
  paths per plugin and are not byte-identical, so `discover` never flags them
  as a cluster) and has no entry in `scripts/cross-plugin-source-registry.txt`.
  Nothing gates the duplication, so it is not edited from here as a matter of
  convention rather than tooling.
- **The `file-path` telemetry form is now executed, not just documented.** The
  existing telemetry case pipes a Bash payload; a file-path case asserts the
  `Write` / `Write` / `file-path` envelope and that the target path never
  reaches it.

## [0.29.24]

### Fixed

- **`verify-cli-flag.sh` streams help output to grep instead of staging it through a here-string.**
  A here-string makes bash write the whole document before the reader ever runs: strace shows the
  forked child create the pipe, write the entire payload, then exec grep, so large `--help` output
  rode on bash's pipe-capacity probe and a TMPDIR temp-file fallback. Both sites now use
  `printf '%s\n' ... | grep`, where writer and reader run concurrently under kernel flow control
  with no temp file. A ten-case differential harness (including a 157KB synthetic help text)
  proved stdout, stderr, and exit codes byte-identical to the old code; the 52-check suite passes.
- **`require-jq-notice-isolation.test.sh` no longer produces a two-line count on its zero-match
  path.** `grep -c ... || echo 0` appends a second 0 after grep's own 0 when nothing matches,
  which then broke the arithmetic comparison that consumed the value. The fallback is now
  `|| true`, the repo's standard idiom for keeping grep -c's own count.

## [0.29.23]

### Changed

- **Dropped a dead `lc` local from `ps::write_bypass` in
  `lib/powershell/ps-command.sh`.** The variable was declared and never read or
  written in that function, and every reachable callee that uses `lc` declares
  its own local, so removal changes nothing observable. Verified by a
  call-graph audit over all 19 reachable `ps::` helpers and the
  block-hook-bypass / block-dangerous-git / block-no-verify suites
  (576 + 479 + 238 assertions).

## [0.29.22]

### Fixed

- **A UNC file path no longer reaches telemetry whole.** `secret-pattern-detection.sh`
  kept its own copy of the repo-relative computation, and that copy's redaction
  tested only two of the three absolute spellings: POSIX-absolute and
  drive-lettered, never UNC. This guard deliberately scans on when no project
  dir is set, and on that path the copy did no separator folding either, so a
  `file_path` of the `\\server\share\file` shape matched neither redaction arm
  and the whole share path, server name included, landed in the envelope's
  `data.file`. It now calls `hook::repo_relative_path`, which carries the UNC
  arm, and pairs it with `hook::repo_root` so a file with no project dir is
  still reported relative to its own checkout instead of collapsing to a bare
  basename.
- **A trailing slash on the project dir no longer collapses every path.** The
  helper strips `"$root/"`, so a root already ending in a separator forms the
  prefix `/repo//` and matches nothing, degrading every in-project file to its
  basename. The hand-rolled copies trimmed the separator first and the move to
  the helper dropped that trim; both call sites now trim it back. A trailing
  slash is a supported spelling of `CLAUDE_PROJECT_DIR`, which this plugin's
  own scope tests already exercise. `hook::repo_root` never returns one, so the
  other call sites of the helper were never exposed.

### Changed

- **The last two hand-rolled path redactions collapse into the shared helper.**
  `hardcoded-path-check.sh` carried the same duplicated block. Its scope guard
  exits before the computation whenever the project dir is unset, so the leaking
  shape was never reachable there and its emitted `data.file` is unchanged; the
  copy is removed so a third divergent one cannot reappear. In both hooks
  `file_rel` reaches only the telemetry payload, never a tool argument, and both
  now resolve it inside `emit_tel`, so a run with no telemetry sink wired does
  not pay for it at all.

## [0.29.21]

### Changed

- **Three independently written path redactions collapse into one helper.**
  `cli-flag-verify.sh`, `skill-reference-verify.sh`, and `stale-path-verify.sh`
  each carried their own copy of the cygpath normalization plus a
  hand-written basename redaction; all three now call
  `hook::repo_relative_path` in the shared `hooks/hook-utils.sh`, which owns
  both. These three were among the four copies of the block that already
  redacted, so their emitted `data.file` values are unchanged, and the helper
  additionally redacts a UNC path, which the local copies did not match.
  `file_rel` reaches only the telemetry payload in all three, never a tool
  argument. Copies stay byte-identical via `scripts/sync-hook-utils.sh`.

## [0.29.20]

### Changed

- **Authoring-doctrine pass over `README.md`.** Fixed sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.29.19]

### Changed

- **Shared `hook-utils.sh` comment cleanup.** Comment-only sync from `lib/hook-utils.sh`: history-narration comments rewritten as present-tense rules; no behavior change.

## [0.29.18]

### Changed

- **`lib/powershell/ps-command.sh` whitespace and comment cleanup.** No code change: the generated
  PowerShell pretty-prints identically before and after. Code-tidying sweep, behavior-preserving.

## [0.29.17]

### Fixed

- **`block-hook-bypass` and `flag-commit-pr-skill-bypass` no longer emit an assignment VALUE as the
  telemetry subject.** Both carried a local, pre-hardening copy of the subject reducer that stripped
  `sudo` / `NAME=*` prefixes naively, so `TOKEN="a b" curl …` emitted `Bash:b"` and a bare
  `TOKEN=ghp_…` emitted the whole assignment, a possible credential, into the envelope. Both now
  call the shared hardened `hook::extract_bash_subject`, which aborts to the bare `Bash` subject when
  a prefix token carries a quote, when the resolved token carries a quote, or when the resolved token
  is still shaped like a bare or trailing assignment. **Telemetry subject output changes** for those
  command shapes, and for a whitespace-only command (`Bash:` becomes `Bash`); every other shape,
  including the `sudo`-prefixed basename strip, is byte-identical. No copy of the reducer remains in
  either hook. (#3372)
- **The verify-hook suites' exit-code assertions are no longer vacuous.** `skill-reference-verify`
  and `stale-path-verify` called their `run` / `run_edit` helpers as `OUT=$(run …)`, which runs the
  helper in a command-substitution subshell, so the `RC=$?` assigned inside never reached the parent
  and each following `assert_exit` compared a stale outer `0`. Both helpers now put the hook's output
  in a global `OUT` and RETURN its exit code, and every call site is `run …` followed by
  `assert_exit … "$?"`, the shape `source-control`'s `worktree-claim.test.sh` already uses. Each
  suite gained a case that points the helpers at a stub hook exiting 3 and asserts the 3 arrives, so
  the propagation itself is guarded. (#3373)

## [0.29.16]

### Changed

- **`setup`'s two opt-in install procedures are on-demand spokes.** `apply install-commit-msg` and
  `apply install-pre-commit-content` moved verbatim to `context/install-commit-msg.md` and
  `context/install-pre-commit-content.md`; the hub keeps each procedure's summary, its
  never-from-bare-`apply` guard, and a conditioned pointer. The 451-line plugin README gained a
  `## Contents` index. Behavior unchanged. Progressive-disclosure audit, mixed-concerns and
  missing-toc treatments.

## [0.29.15]

### Changed

- **The kill-switch paragraph is one grammatical unit again.** Its parenthetical carried a
  description and then an instruction, with a sentence break inside the parentheses; the instruction
  is now its own sentence. Docs-hygiene sweep, L8-write-for-humans.
- **The generated options block sits under `## Configuration`.** It was under `## Install`, which
  handed a reader two commands and then a 21-row option table. The generated table itself is
  unchanged; a `## Configuration` heading was added above it. Docs-hygiene sweep,
  L8-write-for-humans.

## [0.29.14]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.29.13]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** Hooks: removed an
  always-true `commit||push` wrapper inside `block-no-verify.sh`'s flag scan (the identical
  early gate already returns for other subcommands) and the provably-constant `saw_commit`
  local in `block-noncanonical-commit.sh`; `stale-path-verify.sh`'s emit_tel accumulator
  loop now uses the sibling hooks' `printf | jq -Rn '[inputs]'` idiom (guarded empty case
  unchanged); a stale looks-like-help comment in `lib/verification/verify-cli-flag.sh`
  corrected to the code's non-empty-and-not-timeout rule. Tests: notice-isolation suite
  uses the shared `report` trailer; dead `skip_case` helper and a no-op `mkdir` removed.
  Verified by independent refutation passes: 119 adversarial differential envelopes across
  the two blocking hooks with zero verdict or output divergence, plus byte-identical
  telemetry envelopes; suites green (238/213/99/109/52/40/2). No detection pattern,
  BLOCKED message, or fail-closed default touched.

## [0.29.12]

### Changed

- **Instruction-surface de-slop (#2891, guardrails cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.29.11]

### Fixed

- **Vendored `hook-utils.sh` skip latch (#3128).** The shared notice latch now
  keys on session and agent (a subagent gets its own first notice), stores a
  skip count in the marker (independent of `HOOK_TELEMETRY_SINK`), and emits a
  one-line re-notice every 8 skips instead of going silent after the first.
  The first `PATH probed:` dump omits other plugins' bin dirs. Copies stay
  byte-identical via `scripts/sync-hook-utils.sh`.

## [0.29.10]

### Changed

- **block-hook-bypass: isolated-session remedy, crash fail-open, strict option
  parse (#3130).** The block message no longer dead-ends when Write/Edit is
  refused in an isolated session. It names `block_hook_bypass_scratch_roots`
  and session-scoped `--settings` ahead of the user-global switch. The
  operator-only sentence is on stderr (exit 2 discards `systemMessage`) and
  is also emitted on `systemMessage` for hosts that parse it. An internal crash
  still fails open (availability on the session's hottest path) but now emits a
  dual-channel "guard did not run" notice. `block_hook_bypass_enabled` accepts
  only exact `true`/`false` (unset → true); any other value keeps the guard on
  and says so. README records the 60s `hooks.json` timeout fail-open and
  MCP-provided write tools as known residuals.

## [0.29.9]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).
- **README:** deduplicated the hand-written option-scoping preamble against the
  generated options block, which already states both facts (#2698).

## [0.29.8]

### Fixed

- **`setup` skill:** the headless reconfiguration route no longer prescribes `claude plugin
  uninstall` + reinstall. That instruction rested on an unversioned claim that `claude plugin
  install --config` is ignored once a plugin is installed, and following it dropped the plugin's
  whole stored `pluginConfigs` entry, resetting every declared option to its manifest default.
  On Claude Code 2.1.240 a plain `claude plugin install … --config` against an already-installed
  plugin prints `already installed` and still writes the value, so that is now the documented
  route, stamped with the CLI version it was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). `apply` also
  now separates the write from its effect: the stored value changes immediately, but the running
  session's hooks keep the `CLAUDE_PLUGIN_OPTION_*` they were handed at session start, so
  verification means rerunning `check` in a FRESH session. A same-session rerun reports the old
  value, which is not a failed write. It never asserts an unobserved change.
- **Docs:** the generated options block's headless route no longer implies `--config` applies
  only at install time, and now carries the CLI version its claim was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). The block also
  now separates the write from its effect: the value is stored immediately, but hooks are handed
  their `CLAUDE_PLUGIN_OPTION_*` at session start, so a check run in the same session still
  reports the old value and that is not a failed write. Two upstream links that pointed at empty
  backward-compatibility anchors on the settings page were repointed at the headings that hold
  the content.

## [0.29.7]

### Fixed

- **PowerShell write guard: quoting an operand no longer evades the computed-call
  positional write signal
  ([#2906](https://github.com/melodic-software/claude-code-plugins/issues/2906)).**
  `& $w 'f.txt' 'x'` and `& $w 'f.txt' x` exited 0 from `block-hook-bypass`
  while the identical unquoted `& $w f.txt x` exited 2, a working
  `Set-Content <path> <value>` through a computed target, waved through
  because the operands were quoted. `& $w (Join-Path $d f.txt) 'x'` did the
  same. Pre-existing, not a 0.28.x/0.29.x regression: every shape measured 0
  on the pre-0.28.33 base as well. Official quoting rules
  ([about_Quoting_Rules](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_quoting_rules)):
  a quoted argument is still an argument.

  `ps::blank_quoted_spans` DELETES quoted spans so a quoted `>` or `-value` in
  message text stays inert for the redirect and `-va*` probes. The
  two-positional arm of `ps::computed_call_has_positional_write_signal` then
  saw those operands as absent, not present-but-opaque, and quoting became a
  general evasion of the `#2722` Path+Value signal. A global placeholder was
  measured and rejected: it fail-opened producer-redirect rows. The contained
  fix derives a sibling string (`ps::opaque_quoted_spans`) inside
  `ps::write_bypass` and hands it to the positional probe alone. Pairing is
  the same left-to-right walk `#2965` landed, where the first opener owns its
  span, so `Write-Host "it's fine"; & $w 'f.txt' 'x'` is visible as a call.

  Classification, interpolating-dash first: only a double-quoted token that
  both starts with `-` and interpolates is a flag (`"-Path$x"` stops the
  scan, matching unquoted `-Path$x`). A merely dash-prefixed quoted literal
  (`'-file.txt'`) is still an argument, since quoted strings are never
  parameters (about_Parsing), and stays an opaque literal, or a hyphen on the path
  would reopen this evasion. A double-quoted span that contains `$` is
  computed, not a visible literal (about_Quoting_Rules expandable strings);
  everything else is an opaque literal. An empty span (`""`, `''`) is still deleted, so
  `& $py $script ""` stays allowed. `#2965` pairing pins and `#2984`
  assignment-arm pins are unchanged. The six `#2848` must-allow cases stay
  at 0 on all three blocking hooks, including
  `& $py $script (Join-Path $dir "$id.jsonl")`. Deliberately ACCEPTED:
  `& $py "script.py" "arg"` now blocks, consistent with the already-blocked
  unquoted `& $py script.py arg`.

## [0.29.6]

### Changed

- **Fixture-building tests clear inherited git environment (#2872).** Suites
  that build a git fixture now unset `GIT_DIR`, `GIT_WORK_TREE`, and
  `GIT_CONFIG` so an inherited environment cannot write the fixture identity
  into the caller's repository. Test-only; no plugin behavior change.

## [0.29.5]

### Fixed

- **PowerShell guards: an unspaced assignment no longer hides a dynamic
  invocation or a launcher from the fail-closed sink
  ([#2984](https://github.com/melodic-software/claude-code-plugins/issues/2984)).**
  `$a=& "$tool" commit --no-verify` exited 0 from `block-dangerous-git` and
  `block-no-verify` while the identical spaced `$a = & "$tool" commit
  --no-verify` exited 2. Same for `$out=pwsh $script` against `$out = pwsh
  $script`. The only difference in each pair is whitespace around `=`.

  `#2966` added `=` to the CALL-TARGET separator classes. The SINK-TRIGGER
  classes one layer up, `ps::has_dynamic_invocation` and `ps::has_launcher`,
  still lacked it, so the two lanes disagreed about what a token boundary is.
  This is the MIRROR IMAGE of `#2922`/`#2924`: there the gate ENTRY predicate was
  BROADER than every measuring predicate, so the gate was entered and no arm
  fired; here entry was NARROWER than measurement, so the sink was never entered
  and the measuring predicates, which would have recognized the call target
  fine, never ran at all. Both directions fail OPEN.

  The unspaced assignment is matched as a PowerShell assignment operator
  (`about_Assignment_Operators`: `$name=` / `$scope:name=`), not by putting `=`
  in the same separator class as `;` `|` `&`. A generic `=` also matches data
  inside quotes (`about_Quoting_Rules`) and git(1) `-c <name>=<value>` config
  overrides (`git -c section.key=cmd`), neither of which is an assignment. The
  assignment arm is spelled out literally in each predicate and scanned
  quote-blanked.

  Widening a sink trigger is the OVER-BLOCK direction, so the allow side is what
  was measured. It is NARROW, not a blanket hit on assignment idiom:
  `$a=Get-Content f.txt`, `$env:PATH=$env:PATH`, `git -c core.pager=cmd log`,
  `git -c section.key=cmd log`, `Write-Host "shell=pwsh $script"`,
  `$x=.5` and the six `#2848` computed-writer acceptance cases all stay allowed.
  Two rows `#2966` pinned as allowed, `$out=pwsh $script` and
  `$p=Start-Process $app`, now block. That rc=0 was structural rather than a
  decision: on the pre-fix base every SIBLING SPELLING of the identical class
  already blocked (`pwsh $script`, `cmd $t`, `Start-Process $app`,
  `$a=1;pwsh $script`, `$a|pwsh $script`, and the spaced `$out = pwsh $script`),
  and only the unspaced `=` did not. The rows now pin the same rc as their six
  siblings.

## [0.29.4]

### Fixed

- **PowerShell guards: an apostrophe inside a double-quoted string no longer
  deletes the command between two such strings
  ([#2965](https://github.com/melodic-software/claude-code-plugins/issues/2965)).**
  `Write-Host "a'b"; & ('g'+'it') push --force; Write-Host "c'd"` exited 0 from
  `block-dangerous-git` and `block-no-verify`, while the bare
  `& ('g'+'it') push --force` exited 2. The natural-prose spelling
  `Write-Host "Kyle's build"; & ($tool) push --force; Write-Host "that's all"`
  did the same, and `& ('set-'+'content') f.txt x` flanked the same way exited 0
  from `block-hook-bypass`. Long-standing shipped behavior, not a 0.28.x/0.29.x
  regression.

  `ps::blank_quoted_spans` paired quote characters with two independent `sed`
  expressions, neither aware of which quote style opened first. An apostrophe
  inside a double-quoted string is a literal character to PowerShell, but the
  single-quote expression treated it as a delimiter and matched from the
  apostrophe in one string to the apostrophe in the next, deleting everything
  between them. The whole command above reduced to the single token
  `Write-Host`. This is an ENTRY-side failure, not a measurement error: with the
  `(` deleted, `ps::has_special_constructs` saw no construct,
  `ps::has_dynamic_invocation` saw no call and `ps::has_launcher` saw no
  launcher, so `ps::classify_git_command` never entered the fail-closed sink and
  none of the downstream probes ran at all.

  The two expressions are replaced by one LEFT-TO-RIGHT walk in which whichever
  quote character opens first owns everything up to its own next occurrence, so
  an apostrophe inside a double-quoted span is ordinary text and a quote
  character inside a single-quoted span is ordinary text. The reversed spelling
  (`'a"b'; & ('g'+'it') push --force; 'c"d'`) closes by the same walk.

  Ambiguity resolves toward NOT deleting, because this is an entry scan where
  leaving text in view can only over-block while deleting it is the fail-open
  above. An unterminated opener emits the rest of its line verbatim; a span never
  crosses a newline; and smart quotes are not treated as delimiters.

  Two escape spellings make pairing itself ambiguous, so the walk refuses the
  question and emits the rest of the line verbatim rather than picking a closer.
  PowerShell's doubled-quote escape (`'it''s'`, `"say ""hi"""`) is one: a doubled
  candidate closer is treated as ambiguous, not naively paired. A backtick inside
  a would-be double-quoted span is the other, and it has two failure modes.
  Honoring the escape (`ps::_skip_double_quote`) extends a span past `` "a`" ``
  to the next real quote and reopens this same bypass. Refusing it ends the span
  at the backticked quote and leaves the string's real closer as a stray opener
  that re-pairs far to the right. Review measured
  ``"a`""; & ('g'+'it') push --force; 'b"c'`` at 0 on all three hooks before the
  walk started deleting nothing once a backtick is seen. A lone empty string
  (`""`, `''`) is not doubled and still blanks normally.

  No behavior change to the [#2848](https://github.com/melodic-software/claude-code-plugins/issues/2848)
  must-allow shapes: all six stay 0 on all three blocking hooks, including when
  contaminated with apostrophes (`& $py $script (Join-Path $dir "that's.jsonl")`).
  Prose that merely mentions a write or a git command stays inert.

## [0.29.3]

### Fixed

- **PowerShell guards: an fd-dup merge no longer hides a computed writer call's
  operands ([#2927](https://github.com/melodic-software/claude-code-plugins/issues/2927)).**
  `& $w 2>&1 f.txt x` exited 0 from `block-hook-bypass` while the identical
  `& $w f.txt x` exited 2. That is a working `Set-Content <path> <value>`,
  verified as a real write under `pwsh`, waved through. `& $w 2>&1 @p`, `& $env:w 2>&1 f.txt x`,
  `'x' | & $w 2>&1 f.txt`, and the same shape on a non-leftmost call site were all
  allowed too. Pre-existing rather than a 0.28.x regression: every shape measured
  0 on the pre-0.28.33 base as well.

  `ps::call_site_operand_region` ends a call's operand region at a statement or
  pipeline separator (`;` `|` `&`) at bracket depth ZERO, and the `&` inside
  `2>&1` sits at depth zero. So the region of `& $w 2>&1 f.txt x` was truncated to
  `" 2>"`, both measuring probes went silent, and the command fell through
  ALLOWED. `ps::write_bypass` already knew fd-dup merges are plumbing rather than
  writes and stripped them, but only into a separate `gate` variable that fed the
  `>` redirect probe alone, while the measuring probes were handed the unstripped
  text. That divergence between what the gate stripped and what the probes
  measured WAS the defect; the strip now runs once, before every probe in the
  branch, so the remaining `&` characters really are separators.

  Deliberately ACCEPTED behavior change: with the merge stripped,
  `& $py a.py 2>&1 b.txt` reads as two positionals with a visible literal and
  moves from 0 to 2. The class is narrow, needing a positional on BOTH sides of
  the merge, and it is consistent with `& $py script.py arg`, which already
  blocked. `& $tool 2>&1` (plumbing, no operands after the merge) and
  `git status 2>&1 > out.txt` (a tool producer) both stay allowed, which is what
  the strip existed to protect.

- **PowerShell guards: call-site boundaries now follow PowerShell's tokenizer,
  not bash's character classes
  ([#2928](https://github.com/melodic-software/claude-code-plugins/issues/2928)).**
  Two spellings PowerShell separates and bash does not made a whole call site
  invisible to every measuring probe, each proven as a real write under `pwsh`:
  `$a=& $w f.txt x` (assignment with no space before the call operator) and
  `& $w<U+00A0>f.txt x` (a no-break space between the target and its operands).
  Both exited 0 while their ordinary-whitespace twins exited 2. Pre-existing, not
  a 0.28.x regression.

  `=` is now in the separator class of every call-target predicate: gate entry
  (`ps::call_target_is_bare_computed`), the subexpression and interpolating-string
  halves, the `re_var` of both measuring probes, and the quoted-writer regex in
  `ps::write_bypass`. Entry and measurement had to move together: widening entry
  alone is precisely the "gate admits, probes cannot see" mechanism behind
  [#2922](https://github.com/melodic-software/claude-code-plugins/issues/2922) and
  [#2924](https://github.com/melodic-software/claude-code-plugins/issues/2924), so
  widening one without the others would have manufactured a third instance.
  `ps::might_invoke_git`'s launcher class gained `=` for the same reason
  (`$p=Start-Process ('g'+'it') reset` was evading the fail-closed sink that the
  spaced form already reached).

  The Unicode gap is closed by NORMALIZING at intake rather than by widening the
  character classes. Under a single-byte locale a multi-byte sequence inside a
  bracket expression decomposes into independent byte members, and `\xa0` is the
  second byte of `à`, so a class-widening fix would have split ordinary accented
  paths into extra operands, an over-block of exactly the class
  [#2848](https://github.com/melodic-software/claude-code-plugins/issues/2848)
  exists to keep closed. `ps::blank_herestrings` now maps every code point
  PowerShell's tokenizer treats as token-separating whitespace to an ASCII space,
  spelled as raw UTF-8 byte sequences so the substitution is identical under the C
  and UTF-8 locales. The set was derived by parsing each candidate with
  `[System.Management.Automation.Language.Parser]::ParseInput` and keeping only
  those that genuinely split a call into three command elements; U+200B and
  U+FEFF are excluded because they measured as zero-width and never separate.
  `,& $w f.txt x`, raised as a possible third member, was ruled out the same way.
  It does not parse.

  Because the normalization sits at intake, it also closes the same evasion on the
  git lanes: `git commit --no-verify<U+00A0>-m x` and
  `git<U+00A0>commit --no-verify -m x` now exit 2 from `block-no-verify`, and
  `git push --force<U+00A0>origin main` and `git<U+00A0>reset --hard` exit 2 from
  `block-dangerous-git`. All four exited 0 before.

  The six `#2848` must-allow cases stay at 0 on all three blocking hooks, and
  `& $py café.py`, `& $py -m café`, and `& $w café.txt` are pinned at 0 as the
  guard against the Latin-1-supplement over-block.

## [0.29.2]

### Fixed

- **PowerShell guards: a `$( … )` call target is refused like its `( … )` twin
  ([#2924](https://github.com/melodic-software/claude-code-plugins/issues/2924)).**
  `& $($w) f.txt x` and `& $($w) @p` exited 0 from `block-hook-bypass` while the
  identical `& ($w) f.txt x` exited 2, a working `Set-Content <path> <value>`
  through a computed call target, waved through. The git lane carried the same
  hole: `& $($g) reset --hard` exited 0 from `block-dangerous-git` while
  `& ($g) reset --hard` exited 2. Both were introduced by 0.28.33.

  `$( … )` and `( … )` are the same construct, each evaluating an expression
  into the command name, but only the paren spelling was recognized. So `& $(`
  ENTERED the computed-target gate (`ps::call_target_is_bare_computed` matches
  `[.&][[:space:]]*[$(]`, and the `$` admits it) and then matched no call site
  in any measuring probe: `ps::call_target_is_bare_subexpression` wanted `(`
  immediately after the operator, and both
  `ps::computed_call_has_positional_write_signal` and
  `ps::computed_call_has_splat_operand` want a `$name` or `${name}` target.
  Gate entered, zero arms fired, command allowed. Before 0.28.33 the blanket
  `ps::has_special_constructs` arm covered the shape incidentally, via the
  parentheses inside `$(`.

  `ps::call_target_is_bare_subexpression` now accepts an OPTIONAL `$` before the
  opening paren, so both spellings reach one verdict on both lanes. Unlike the
  braced-name fix in 0.29.1 there is nothing to consume upstream. `$(` survives
  backtick deletion, quote blanking, and lowercasing intact, so the evidence is
  still present where the predicate runs and the fix belongs there.

  A subexpression target is refused BY SHAPE, regardless of its operands, so
  `& $($py) script.py` now blocks exactly as `& ($py) script.py` always has.
  That is not the grouping-as-write-signal over-block removed in 0.28.33: that
  change dropped grouping ANYWHERE ELSE in the command as a signal and
  deliberately kept the target-is-subexpression arm. Pinned by twenty tests
  across the two lanes, each `$( … )` row paired with its `( … )` twin so the
  two spellings cannot drift apart again, and
  `& ('Set-'+'Content') f.txt x` kept as the tripwire for the escaped `\$` in
  the widened pattern.

  Not covered, unchanged, and pre-existing rather than introduced by 0.28.33
  (all exit 0 on the pre-0.28.33 base as well): interpolating quoted targets
  (`& "$env:writer" f.txt x`), index and member targets (`& $tools[0] …`,
  `& $tools.writer …`), and quoted operands erasing the positional write signal
  ([#2906](https://github.com/melodic-software/claude-code-plugins/issues/2906)).

## [0.29.1]

### Fixed

- **PowerShell write guard: a BRACED call target is measured like its bare twin
  ([#2848](https://github.com/melodic-software/claude-code-plugins/issues/2848)).**
  `& ${env:writer} f.txt x` and `& ${env:writer} @p` exited 0 from
  `block-hook-bypass` while the identical `& $env:writer …` exited 2, a
  fail-open on a working file write, introduced by 0.28.33. `${env:w}` and
  `$env:w` are the same reference (`about_Variables`; `${env:t} -eq $env:t` is
  True), and `ps::call_target_is_bare_computed` admits both because it only
  looks for the `$`. But the two probes that MEASURE a call site keyed on the
  bare spelling alone, so a braced target entered the computed-target gate and
  then matched no call site at all: every arm stayed silent and the command fell
  through allowed. Before 0.28.33 the blanket `ps::has_special_constructs` arm
  had been covering the shape incidentally, via the braces themselves.

  Both probes now accept `${…}` alongside the bare form. The gate ENTRY
  predicate is deliberately left as it is. Teaching the measuring probes closes
  the hole, whereas narrowing entry to match would open a second one. Pinned by
  seven tests, each braced row paired with its bare twin so the two spellings
  cannot drift apart again, plus `& ${env:py} script.py` holding the allowed
  side so a braced target does not itself become a write signal.

  A braced name may also carry a backtick-ESCAPED closing brace, where ``${my`}w}``
  names the variable ``my}w``, and the library deletes backticks to recover a
  cmdlet name obfuscated with PowerShell's escape character. Deleting first
  rendered that text `${my}w}`, which is indistinguishable from a `${my}`
  reference followed by a literal `w}`: no rule applied afterwards can tell them
  apart, so the call site disappeared entirely and the command fell through
  allowed for the same reason. The escape is now consumed while it still exists,
  by `ps::fold_escaped_brace_closers`, before any caller deletes backticks; an
  escaped backtick is consumed as a unit so it cannot lend its second backtick to
  a following brace, leaving the obfuscation recovery untouched. The target token
  may additionally carry non-space text glued after its closing brace
  (`& ${env:w}riter f.txt x`), which PowerShell concatenates and which previously
  made the whole call site unmatchable. Operands are still measured exactly as
  before once the site is found, so widening the target token decides only where
  measuring starts, never the verdict. Eight further tests pin the escaped-closer
  and glued-target shapes, including two escaped closers in one name and the
  allowed one-positional twin.

## [0.29.0]

### Added

- **`block-exported-msys-pathconv`: block an EXPORTED MSYS path-conversion
  suppressor on Windows
  ([#2870](https://github.com/melodic-software/claude-code-plugins/issues/2870)).**
  New `PreToolUse` guard on `Bash|PowerShell`, default on, kill switch
  `block_exported_msys_pathconv_enabled`. Blocks `export MSYS_NO_PATHCONV` /
  `export MSYS2_ARG_CONV_EXCL` (including `export --`, and the `declare` /
  `typeset` spellings with the export flag in any cluster: `-x`, `-rx`,
  `-gx`, `-x -g`), which switch off MSYS argv rewriting for *every later
  command in the same command string*. A later path argument then reaches a Windows-native program
  unconverted, and git resolves the leading `/` against the current drive:
  `git worktree add /d/worktrees/x` becomes `<current-drive>:\d\worktrees\x`.
  That is how `D:\d` was recreated a third time, by a lane that exported the
  variable seven segments earlier to work around an unrelated problem (MSYS
  mangling a `<rev>:<path>` argument).

  A second leaking form is matched too: a prefix whose command word is a
  **shell** (`MSYS_NO_PATHCONV=1 bash -c '…'`, `env MSYS_NO_PATHCONV=1 sh -c
  '…'`). The prefix scopes to one *process*, and when that process is an
  interpreter, one process is every command in the script. That was verified
  behaviorally, where the same prefix on `git` directly leaves only the first
  argument unconverted. An adversarial review found this as an undeclared false
  negative; closing it cost **zero** additional false positives on the same
  14,234-command corpus (its single match was already blocked by the export
  rule). A prefix on a non-shell command word, the safe idiom with 193 corpus
  uses, stays allowed.

  The guard deliberately does **not** match a path shape. The incident command's
  path argument was textually identical to one the same lane had already run
  successfully, so a `/[a-z]/` matcher has a false negative on the real defect,
  and measured a 45.7% firing rate across 14,234 real Bash commands (81% on
  `git worktree add` alone), because in an ordinary shell MSYS converts those
  correctly. The export form fires on **0.32%** of the same corpus (46 commands,
  spanning four lanes and two repositories) and leaves the safe per-command
  prefix idiom (193 uses) and bare assignments untouched. The distinction is
  mechanical rather than heuristic: `bash -c 'export MSYS_NO_PATHCONV=1; git
  rev-parse --sq-quote /d/probe'` yields `'/d/probe'` while the bare-assignment
  and per-command-prefix forms both yield `'D:/probe'` for the following command.

  Review rounds refined the matcher in both directions. Without a shell word
  in the command string, the export keyword must sit at command position, so
  commit messages, `echo` arguments, and grep patterns that merely quote the
  forbidden spelling stay allowed; with a shell word present, quoted text can
  execute and any occurrence still blocks. Launchers and shells are judged by
  quote-stripped basename, so `/usr/bin/env bash -c`, `command bash -c`, a
  quoted `'bash'`, and a quoted `"C:\...\bash.exe"` behind PowerShell's call
  operator all block, as does a suppressor prefix opening a quoted child
  command string.

  Declared coverage gaps: a suppressor exported by a script the command invokes,
  `set -a` plus a bare assignment, an expansion-built value, an export guarded
  by a keyword rather than a separator (`if ...; then export ...`), and any
  spawner outside the two tool surfaces (CI runners, `subprocess`). Declared
  residual false positives, accepted fail-closed: an export spelling inside a
  heredoc body, and prose quoting a forbidden spelling alongside a shell word
  in the same command string.

### Changed

- **`block-windows-drive-tmp`: reciprocal sibling cross-reference.** Its header
  now records why the new guard is a separate hook rather than an extension of
  this one: disjoint scopes (path-shape/write-target vs environment variable),
  neither firing on the other's cases.

## [0.28.33]

### Fixed

- **PowerShell guards: a grouping construct plus a bare-computed call target is
  no longer treated as a git signal or a write signal
  ([#2848](https://github.com/melodic-software/claude-code-plugins/issues/2848)).**
  `$py = "..."; if (-not (Test-Path $py)) { $py = (Get-Command python).Source };
  & $py run.py --flag` exited 2 from all three blocking hooks. Either factor
  alone was already allowed, grouping by the #2592 command-position fix and a bare
  `& $tool` call target by the variable-command-word residual, so only their
  conjunction blocked, and each hook reported a different explanation of a shape
  that is not dangerous. Two independent paths produced it, both closed:
  `ps::might_invoke_git` now matches only the SUBEXPRESSION half of a computed
  call target (`& ('g'+'it') …`), which assembles a name no literal probe can
  see, and not the bare-variable half; `ps::write_bypass`'s computed-target
  branch no longer gates on a blanket `ps::has_special_constructs` but on the
  three shapes that gate actually carried: a subexpression call target, `--%`
  stop-parsing, and a SPLAT (`& $w @p`).

  Still blocked, pinned by new tests on all three hooks: a subexpression call or
  dot-source target with the same grouping present; a literal `git` command word
  inside the grouping; a computed launcher; an interpolating-string target; and
  all four #2722 write signals (`-Value`, `>`, positional Path+Value, pipeline
  into a path) re-run inside a `foreach`. `GROUPING_ONLY` (grouping with a
  literal call target) gains the pin it never had.

  Two shapes the blanket grouping test had been carrying by accident are now
  carried on purpose, so the branch does not lose reach. Splatting into a
  computed writer (`& $w @p`) is caught even when the hashtable was built in an
  earlier command. Previously only the same-command `$p = @{…}; & $w @p` form
  tripped, and only via its braces. And
  `ps::computed_call_has_positional_write_signal` now measures EVERY `& $var`
  call site rather than the leftmost, so a nested write
  (`& $ic -ScriptBlock { & $w f.txt $x }`, whose outer target's first token is a
  flag and therefore contributes no positionals) still fails closed. Both are
  pinned.

  The positional signal now CLASSIFIES operands rather than merely counting
  them: a parenthesized subexpression is one operand however many words it
  spans, and the two-positional arm fires only when at least one operand is a
  visible literal. `& $py $script (Join-Path $dir "$id.jsonl")`, where every
  operand is computed, exits 0 from `block-hook-bypass` too, with or without the
  enclosing `foreach`, while `& $py $script out.jsonl` still blocks: a visible
  literal beside another positional is exactly the Path+Value shape
  (`& $w f.txt x`) the #2722 signal exists for. The concession this line makes
  is pinned as deliberate: a writer name, path, AND value all staged into
  variables inside one command string (`& $w $path $value`) is a deliberately
  evasive shape of the same class as the `node -e` writes the hook's scope note
  already excludes, and a pipeline into the call keeps failing closed on ANY
  operand, computed or not, because the content demonstrably arrives via `|`.

  The SPLAT arm is scoped to its own call's operands rather than matched
  anywhere in the command. A whole-command `@name` scan made an unrelated splat
  the write signal for a call it has nothing to do with:
  `Write-Output @args; & $py script.py` exited 2 while the identical command
  without `@args` was allowed, and neither statement writes a file. That is this
  issue's own signal-detected-anywhere over-block, one shape narrower. Every
  `& $var` / `. $var` site is walked and truncated at a statement separator or
  closing brace, so a later statement's splat stays out of an earlier call's
  operands. Unlike the positional probe it does not stop at the first
  dash-flag, because a splat supplies parameters wherever it sits, so
  `& $w -Encoding utf8 @p` still blocks, as do `& $w @p` with the hashtable
  built earlier and a splat on a nested call inside a script block. The `>`
  redirect and `-va*` probes keep their whole-command scope: pre-existing
  precedent, not a shape this issue reopened.

  Both call-site probes now derive a call's operands from a shared
  bracket-depth-aware scan (`ps::call_site_operand_region`) rather than
  truncating at the first `}`. A first-`}` truncation assumed no `}` can occur
  inside the call's own operands before a token of interest, which is false for
  `${scope:name}`, a `{…}` script block, and a `@{…}` hashtable literal, so a
  real write whose splat or Path+Value pair sat after such an operand
  (`& $w ${script:Path} @Body`, `& $w ${script:Path} f.txt x`) had everything
  from the `}` onward dropped before either probe ran, and was allowed. The
  region now ends only at a separator at depth zero or at the closer of an
  ENCLOSING construct, and a splat inside a script-block operand is left to the
  nested call site that owns it. Only `()` and `{}` drive that depth: ending the
  region early is the fail-OPEN direction, so `[]` is carried as ordinary text
  rather than risking an unmatched `]` cutting a scan short. All four decoy
  shapes are pinned.

## [0.28.32]

### Changed

- Sync `hook-utils.sh` from `lib/`: two header-echo comments removed in
  `hook::emit_telemetry` (comment-only; no behavior change).

## [0.28.31]

### Fixed

- **Test harness no longer lets a fixture's git identity land in the caller's
  repository ([#2840](https://github.com/melodic-software/claude-code-plugins/issues/2840)).**
  `guardrails-test-helpers.sh` now clears `GIT_DIR`, `GIT_WORK_TREE`,
  `GIT_INDEX_FILE`, `GIT_COMMON_DIR`, `GIT_PREFIX`, `GIT_OBJECT_DIRECTORY` and
  `GIT_CONFIG` at source time. `git -C <fixture>` is a readability guard, not an isolation
  guarantee: an exported **absolute** `GIT_DIR` overrides repository discovery,
  so `git config`'s default `--local` scope resolves to the caller's gitdir and
  the fixture identity is written there instead, leaving the fixture with no
  `.git` and silently re-authoring the caller's next commit. `GIT_CONFIG` is
  cleared as a **second** leak path rather than another spelling of the first:
  it replaces the file the `git config` subcommand reads and writes, so an
  identity write follows it past `-C`, past a cleared `GIT_DIR`, and past the
  working directory. Test-only change; no shipped hook behavior is affected.

## [0.28.30]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.28.29]

### Added

- **`block-hook-bypass`: narrow same-command staged-write `mv`/`cp` detector
  ([#2731](https://github.com/melodic-software/claude-code-plugins/issues/2731)).**
  Blocks a command whose *effective* stdout redirect target (existing
  `set_last_stdout_target` machinery) is later reused in the same command string
  as the SOURCE operand of `mv`/`cp` with a destination outside configured
  scratch roots. Path-identity keeps ordinary renames and data-pipeline moves
  unblocked; a dest under `block_hook_bypass_scratch_roots` stays staging.
  Closes the session-record reachability shape
  `jq . f > /tmp/x && mv /tmp/x <repo-file>` that #2695 named as a residual.
  Documented residuals this lane still cannot see: cross-tool-call staging,
  variable-carried paths, quoted/opaque move sources, and other movers
  (`install`, `rsync`, `dd`). A broad any-redirect-into-repo lane stays
  rejected (never-hard-block tier).

- **Write-path-independent content invariants: opt-in git `pre-commit` hook
  ([#2731](https://github.com/melodic-software/claude-code-plugins/issues/2731)).**
  New `/guardrails:setup apply install-pre-commit-content` installs
  `lib/git-hooks/pre-commit-content-invariants.sh` plus a
  `guardrails-content-lib/` copy of `lib/secret-detection/` and
  `lib/path-detection/` into the operator's personal `.git/hooks/`. Scans every
  staged blob for the same high-confidence secret patterns and hardcoded
  machine-path patterns the Write|Edit-matched guards enforce, closing the
  damage class those guards silently leave to write-path choice (audit F2).
  Same personal-lane trust-surface contract as `install-commit-msg`
  (chain-or-refuse, managed-repo refuse, sentinel-marked, never suggests
  `--no-verify`). Secret patterns extracted to
  `lib/secret-detection/secret-patterns.sh` so PreToolUse and pre-commit cannot
  drift. 8-case contract suite
  (`lib/git-hooks/pre-commit-content-invariants.test.sh`).

## [0.28.28]

### Fixed

- **`ps::write_bypass` no longer treats a bare computed call/dot-source as a file
  write ([#2722](https://github.com/melodic-software/claude-code-plugins/issues/2722)).**
  The fail-closed branch for `& $tool …` / `. $PROFILE` / `& ('Set-'+'Content') …`
  previously fired on the invocation *shape* alone, with no write indicator
  required, so commands that author no content were blocked with a message
  naming file-write cmdlets and redirection. The computed-target probe now
  requires a write signal first: a special construct (`()`/`{}`/backtick/`--%`),
  a producer redirect (`>` after fd-dup merges are stripped), a `-Value` /
  `-va*` parameter, or a positional write shape (two leading non-flag tokens
  after the target for Path+Value, or one leading positional when the call is
  pipeline-fed). Redirect and `-va*` probes run on quote-blanked text so a
  quoted `>` or `-value` substring in message text is not a signal. That mirrors
  the git lane, where `ps::might_invoke_git`'s computed-target test only runs
  after a sink trigger has already routed the command, and keeps the same
  residual `has_dynamic_invocation` documents for a construct-free `& $tool …`.
  Genuine cases still block: literal writers, `& 'Set-Content'`,
  `& ('Set-'+'Content') …`, `& $w -Value …`, `& $w f.txt x`, `$data | & $w out.txt`,
  `& $w > f`, redirects, `iex`, and .NET writes.

## [0.28.27]

### Changed

- **`block-hook-bypass`: the staged-write shape is now a named residual.** A plugin-quality audit
  (#2695 session) produced session-record reachability evidence, the same standard that reopened
  #2217, for `<producer> > <tmp> && mv <tmp> <dest>` with an unmodeled producer: it reached repo
  manifests and the intermediate tool (`jq`) silently un-escaped `\u` sequences, caught only by
  manual diff review. `_BYPASS_SCOPE_NOTE_BASH` and the README residual list now name the shape,
  and the README states the consequence: Bash-side writes these residuals allow also skip the
  `Write|Edit`-matched content guards (secret patterns, hardcoded paths), so content invariants
  need a write-path-independent layer (git hooks / CI). A narrow same-command detector lane
  (effective redirect target reused as `mv`/`cp` source) and that repo-layer content check are the
  recorded follow-ups, deliberately not rushed into this release.
- **`block-noncanonical-commit`: the harness-timeout fail-open edge is documented at the alias
  budget.** `HOOK_ALIAS_WORK_MAX` bounds analysis count, not wall clock; the hooks reference says a
  timed-out hook fails open, so the 60s harness ceiling can invert the guard's fail-closed posture
  on a pathologically slow filesystem. Named as an accepted residual with its revisit trigger.

## [0.28.26]

### Fixed

- **SECURITY: `ps::git_command_is_readonly` classified destructive git commands as
  read-only.** The subcommand blocklist that decides whether a PowerShell command may
  skip the fail-closed sink under the `readonly-ok` scope omitted `clean` and `restore`,
  so `git clean -fdx` and `git restore .`, both of which destroy uncommitted work
  irrecoverably, classified as READ-ONLY, violating the library's own
  "OVER-BLOCK, NEVER UNDER-BLOCK" invariant. It also omitted `pull`, `add`, `apply`,
  `branch`, `config`, `mv`, `rm`, `switch`, `submodule`, `sparse-checkout`, `reflog`,
  `gc`, `prune`, `repack`, `update-ref`, `update-index`, `read-tree`, `checkout-index`,
  `symbolic-ref`, `filter-branch`, `bisect`, `remote`, `replace`, `rerere`, `subtree`,
  `maintenance`, `merge-file`, `merge-index`, `merge-one-file`, `mergetool`,
  `fast-import`, `commit-graph`, `multi-pack-index`, `update-server-info`,
  `quiltimport`, `prune-packed`, `credential`, `interpret-trailers`, the
  foreign-SCM bridges `svn`/`p4`/`cvsexportcommit`, and the third-party
  `filter-repo`/`lfs`/`annex`. It further omitted two spellings of mutations it
  already listed under another name: `stage` (git's own documented synonym for
  `add`) and the `push` plumbing `send-pack`/`http-push`, with `send-pack` the
  sharpest case for this guard, since it publishes WITHOUT running the pre-push
  hook that `push` runs. The set is now derived from a stated predicate:
  a subcommand is not read-only when it can create, modify, delete or overwrite
  working-tree or index content, create/delete/move/rewrite local refs or history,
  alter the stash, configuration or repository administrative state, or publish to a
  remote. The interrogators, artifact producers, create-only plumbing, and
  repo-creating forms are deliberately omitted and justified in the function's own comment.
  The `-`-excluding token boundary is documented as what keeps `--prune`,
  `ls-remote`, `merge-base`, `--no-merges` and `--tags` classifying read-only, the
  `fetch` allowance from #1415 is preserved and its own residual recorded, and the
  negative-shape-match residual (a sink-routing construct can still hide a subcommand,
  e.g. `git ('cle'+'an')`) is documented as deferred to an allowlist inversion, alongside
  the two further families a spelling blocklist can never close: a runtime `.gitconfig`
  alias, where the mutating subcommand is not in the text at all (`git co`, `git ci`), and
  `-c core.pager=`/`-c alias.z=!`/`--exec-path=`, where the subcommand is irrelevant. The
  scan is whole-command rather than argv-aware, so a listed word now also matches outside
  the git call (PowerShell's `switch` keyword), inside it as a pathspec or ref
  (`git log -- config/`, `git show HEAD:docs/notes/a.md`), or as a flag value
  (`git log --grep clean`), all fail-SAFE, costing friction rather than safety. The
  comment also now records that `archive -o`/`diff --output=` can truncate an
  operator-named file yet stay read-only BY DESIGN, since this predicate governs
  repository state rather than the filesystem. No live exposure: `block-no-verify` is the
  only caller passing `readonly-ok` today, so the change lands ahead of any widening of
  that scope.

## [0.28.25]

### Fixed

- **PowerShell fail-closed block messages no longer assert a git command is present
  ([#2662](https://github.com/melodic-software/claude-code-plugins/issues/2662)).**
  The sink is gated by `ps::might_invoke_git` (possibly-git), so `iex` /
  computed-call / computed-launcher paths can block with no git token. Headlines
  now say the command cannot be parsed with confidence (and, for
  `block-dangerous-git`, that it could reach git) without claiming git was found.

- **`block-hook-bypass` sources the PowerShell classifier only on PowerShell tool
  calls ([#2663](https://github.com/melodic-software/claude-code-plugins/issues/2663)).**
  `ps-command.sh` (~41 KB) is no longer parsed on every Bash PreToolUse; the
  Bash lane still sources only `hook-utils.sh` at file scope.

- **`block-dangerous-git` honors sink-shape allow-list tokens on the PowerShell
  fail-closed branch
  ([#2664](https://github.com/melodic-software/claude-code-plugins/issues/2664)).**
  Operators can narrow that sink with `ps-unparsable-dynamic-invocation`,
  `ps-unparsable-launcher`, `ps-unparsable-special-construct`, or
  `ps-unparsable-herestring-unbalanced` without the global kill switch.
  Destructive-form tokens (`reset-hard`, …) still do not open the sink.
  Allowing a sink shape blanks that opaque region and keeps checking any
  remaining visible commands. A compound like
  `Invoke-Expression '…'; git reset --hard` still requires `reset-hard`
  (Codex review on #2667).

## [0.28.24]

### Added

- **`block-windows-drive-tmp`** ([#2594](https://github.com/melodic-software/claude-code-plugins/issues/2594)):
  PreToolUse Bash|PowerShell guard that fails closed on Windows when a write target is a
  drive-root temp path: POSIX `/tmp`, MSYS `/c/tmp`, `C:\tmp`, or drive-root `\tmp`,
  all of which resolve to `<drive>:\tmp` instead of `%TEMP%` and accumulate at the
  volume root.
  Redirects and write utilities are blocked with an actionable redirect-to-`%TEMP%` /
  `$TEMP` / `$env:TEMP` message. Non-Windows hosts are untouched; `%TEMP%` / `$TEMP` /
  `$TMP` / `$TMPDIR` / `$env:TEMP` / `/var/tmp` usage is allowed. Kill switch:
  `block_windows_drive_tmp_enabled` (default on).

## [0.28.23]

### Fixed

- **Assignment without spaces (`$x=git …`) still counts as git (Claude review on #2592).** The command-position predecessor class now includes `=` so `$x=git reset --hard` (including inside `{}`/`()`) remains blocked, and the Bash hand-off strips a PowerShell `$var=` / `$var+=` prefix so the RHS command word is visible to the tokenizer.

- **Drive-relative `C:git.exe` still counts as git (Codex review on #2592).** The command-position predecessor class now includes `:` so `& 'C:git.exe' --% reset --hard` remains blocked.

- **PowerShell git probe matches `git` in command position only (#2592).**
  `ps::might_invoke_git` (and the twin probe in `ps::git_command_is_readonly`) no
  longer treats any `git` substring as an invocation. Hyphenated identifiers
  (`block-dangerous-git`, `NO-GIT`), `.git` directory names, and an intermediate
  path directory named `Git` no longer engage the fail-closed sink when paired
  with ordinary `{}`/`()` PowerShell grouping. Real `git` / `git.exe` command
  words, including path-qualified and quoted forms, still do.

## [0.28.22]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.28.21]

### Fixed

- **`block-noncanonical-commit` binds repo-context through one `repo_git_probe` chokepoint
  ([#1500](https://github.com/melodic-software/claude-code-plugins/issues/1500),
  [#1553](https://github.com/melodic-software/claude-code-plugins/issues/1553)).**
  Every git subprocess question now runs as `git -C <dir> <locating globals…> <args…>`,
  cached under `%q`-encoded keys so argv boundaries cannot collide.
  `HOOK_EFFECTIVE_LOCATING` propagates `--git-dir` / `--work-tree` / `--namespace`
  across `!` hops (cleared on pure-discovery outer hops and when an inner frame carries
  `-C`); path composition via `alias_launch_dir` / `HOOK_EFFECTIVE_BASE` stays separate
  from alias lookup. No outer fail-closed when git cannot resolve a work tree: the walk
  continues with the literal composed directory. Acceptance rows added for the #1553
  reproducer, R8-2, R8-3, and F3.

## [0.28.20]

### Fixed

- **hook-utils:** distinguish unresolved `physical_path`/`repo_root` answers and honor unquoted `#` in `bash_parse_segments` (#1487).

## [0.28.19]

### Fixed

- **`stale-path-verify` admits deleted root-level paths when the basename is
  referentially unambiguous (#1446).** Root-level inline-code tokens no longer
  require a `/` before provenance is consulted. The discriminator is explicit:
  enumerated semantically-generic root filenames (`README.md`, `package.json`,
  …) and any basename carried by more than one tracked file are still rejected;
  unambiguous names such as `CONTRIBUTING.md` or `old-config.json` now reach the
  deleted-path oracle. Widens candidate extraction only on that narrow class; a
  full-corpus re-measure against the 0.20%/50% baseline from #1432 is still
  warranted before treating the envelope as unchanged.

## [0.28.18]

### Fixed

- **hook-utils:** scope `read_file_path` to git worktrees when project dir unset (#1091).

## [0.28.16]

### Changed

- **Block-noncanonical-commit tests isolate from enclosing repo state (#2455).** Fixture
  aliases use embedded newlines so assertions exercise real block paths; hang-guard
  fallbacks skip follow-up exit checks when `timeout` reports 124.

## [0.28.15]

### Fixed

- **PowerShell fail-closed sink no longer blocks read-only git with `{}`/`()` grouping
  on commit/push guards (#1415).** `block-no-verify` passes commands like
  `git fetch | ForEach-Object { … }` when no mutating git subcommand is visible;
  obfuscated commit/push shapes still fail closed.

## [0.28.14]

### Fixed

- **`stale-path-verify` history walk uses `core.quotePath=false` and `-m` (#1452).**
  Non-ASCII deleted paths match citations literally, and deletions made while
  resolving a merge enter the deleted-path set.

## [0.28.13]

### Changed

- **Synced `hook-utils.sh`:** write `emit_telemetry`'s `data` payload to a temp file instead of passing it via `--argjson`, so payloads above the Windows command-line cap are not dropped (#1595).

## [0.28.12]

### Fixed

- **`hook::git_resolve_index` sudo cluster peel (#1811).** Peel documented valueless sudo
  short options off clustered tokens so `sudo -bD <dir> git …` records the chdir; widen the
  peel set to cover all documented valueless shorts while keeping `-h` value-taking.

## [0.28.11]

### Fixed

- **`stale-path-verify` partial-Edit reconstruction (#1455).** Lowered the token floor to two
  characters so minimal extension swaps (`md`, `js`) are not skipped, and single-word anchors now
  use word-boundary matching so a bare fragment like `docs` cannot over-recover an untouched
  citation on another line.

## [0.28.10]

### Fixed

- **`block-noncanonical-commit` replays locating globals on persisted-alias lookup (#1501).**
  `git config --get alias.<name>` now receives the invocation's `--git-dir` /
  `--work-tree` / `--namespace` sequence, matching the identity probe. A
  multi-line `-m` reached via an alias chain from outside the work tree is
  blocked instead of allowed.

## [0.28.9]

### Fixed

- **`block-noncanonical-commit`:** resolve persisted `alias.<sub>.command` subkeys, not only
  `alias.<sub>` (#1022).

## [0.28.8]

### Changed

- **Synced `hook-utils.sh`:** refuse sub-minimum `stdin_read_timeout` values (#1883).

## [0.28.7]

### Fixed

- **`strip_literals` marked non-empty dropped quote spans inside a command word as OPAQUE so
  splicing cannot manufacture a false `echo` producer (#2385).** A dropped span whose content was
  non-empty (`ec"xy"ho`) was joined without a mark, reconstructing `echo` while bash runs `ecxyho`.
  Empty dropped spans (`ec""ho`, `ec"<newline>"ho`) still splice correctly and keep blocking.
  Argument-position spans (`echo "a" x > f`) are unchanged.

## [0.28.6]

### Fixed

- **`block-dangerous-git` treats `main` and `refs/heads/main` as one ref when the command
  qualified the long form (#1418).** A dead second lease entry for an equivalent spelling no
  longer blocks a safe push whose first entry is pinned to a full object id.

## [0.28.5]

### Fixed

- **Five verdict-owning hooks now consult `HOOK_JQ_FIELDS_NUL` and refuse on a NUL byte** (#2136):
  `block-convention-violation`, `block-hook-bypass`, `block-noncanonical-commit`,
  `secret-pattern-detection`, and `hardcoded-path-check`. `block-dangerous-git` and
  `block-no-verify` already did.

## [0.28.4]

### Fixed

- **block-dangerous-git and block-no-verify fail closed on unparsable payload** (#2157).

### Changed

- **Synced `hook-utils.sh`:** `hook::jq_fields` and `hook::buffer_stdin` return 2 when jq is present but cannot parse the payload (#2157).

## [0.28.3]

### Fixed

- **`block-dangerous-git` cleared a lease when a `!` alias inherited `--git-dir` / `--work-tree`
  (#2151).** git exports those globals into a shell-alias body's environment without relocating
  its directory the way `-C` does, so the reparse's width probe ran against the payload cwd while
  the push executed in the inherited repository. Inherited locating spellings are now replayed into
  `!` reparses via `HOOK_GIT_INHERITED_LOCATING_OPTS`.

## [0.28.2]

### Fixed

- **`block-convention-violation` dropped git's own globals on a plain-alias recursion hop (#2166).**
  The alias argv rebuild sliced through `gi` instead of `sub_idx`, so a wrapper's words survived
  but git's own `-C` / locating globals between `git` and the subcommand did not. A mid-merge
  `git -C inner qc -F -` was content-gated in the wrong repository while a direct
  `git -C inner commit -F -` was correctly exempt. The rebuild now matches
  `block-dangerous-git`'s splice (`0..sub_idx`).

## [0.28.1]

### Fixed

- **`block-hook-bypass`'s own scope message told the operator it covers `inline python3 -c only`,
  which 0.28.0 had just made false (#2217).** Both emitted notes, Bash and PowerShell, are the
  guard's contract with whoever it just blocked, so understating the enforced surface is not a
  cosmetic slip: it is the same false-account defect in the opposite direction, and it invites the
  contortion the note's own preamble warns about (an agent routing to a form it is told the guard
  cannot see). 0.28.0 widened the python lane from the literal `python3 -c` to the interpreter family
  plus a `python3 - <<PY` stdin heredoc and left both notes unchanged. Emitted now, verified by
  invoking the hook:

  ```text
  Scope: only this command string is inspected — known shell file-write forms plus inline python
  code (python/python3/py/pypy with -c, or a program read from stdin as python3 - <<PY) only. POSIX
  tee pipe writes, other inline-interpreter writes (e.g. node -e, sed -i), a stdin heredoc with no -
  argument (python3 <<PY), writes inside an invoked script file or a program's own opaque code, and
  redirects produced by another program, are not seen.
  ```

  The contract test is the part that should have caught this and did not: its assertion pinned the
  literal string `inline python3 -c only`, so it kept passing while the claim went stale. It now
  pins the family, the stdin form **and** the no-dash residual, so the note cannot drift from the
  detector without a failure. Found by the automated reviewer on the 0.28.0 PR, after that PR had
  already merged. No detector behavior changes: 0 granted → refused, 0 refused → granted.

## [0.28.0]

### Fixed

- **`block-hook-bypass` missed three inline-write forms that reach a real file, one of them a
  residual the file itself recorded as accepted (#2217).** Measured against `4c90b454` (0.27.2),
  hook invoked as a decision function on a `PreToolUse` Bash payload, with `rc=2` blocked and
  `rc=0` allowed:

  ```text
  rc=0 :: python -c "open('f','w').write('x')"
  rc=0 :: py -c "open('f','w').write('x')"
  rc=0 :: python3.11 -c "open('f','w').write('x')"
  rc=0 :: printf 'a<newline>b<newline>' > notes.md
  rc=0 :: python3 - <<'PY' … open('f','w').write('x') … PY
  rc=2 :: python3 -c "open('f','w').write('x')"   # the one spelling that matched
  rc=2 :: printf "a\nb\n" > notes.md              # the same write, escaped newline
  ```

  Three separate causes, all in the direction of letting a write through:

  1. **The interpreter detector was a spelling floor, not a rule.** Both lanes required the literal
     `python3`, the Bash lane's `EXEC_LC` scan and the PowerShell lane's
     `ps::might_write_via_python3` token test, so `python -c`, `py -c`, `py3 -c`, `python2 -c` and
     `python3.11 -c` ran the identical inline write unseen. The guard's own scope message advertised
     `python -c` as its example, naming the one spelling the regex did not match. The command word is
     now the python family (`py`/`python`/`pypy` plus an optional version suffix and `.exe`), still
     separator-anchored, so `notpython3`, `mypython3`, `mypy`, `spy`, `happy` and `pytest` stay
     inert. `py -3 -c` is admitted because a `-<digits>` token cannot be a script path; no other gap
     between interpreter and flag is, so `python3 build.py` and `python3 -m tool …` are still not
     blocked.

  2. **A physical newline inside a quoted span split a producer from its own redirect.** A newline
     reached with a quote still OPEN is not a separator, because bash is inside a quoted word, so
     the text either side of the span is ONE word. But `strip_literals` re-emitted it, `normalize_segments`
     split there, and `producer_redirect_bypass` requires producer and redirect in one segment. The
     join is now empty rather than a newline. **Empty, not a space:** `ec"<newline>"ho x > f` is
     `echo x > f` to bash, and a space join leaves `ec ho`, which `_producer_head` does not match,
     so the fix ships with that case as an assertion. Joining empty cannot manufacture a token bash does
     not also form, because an open quote is what makes the two sides one word. The kept-operand and
     backslash-newline joins are unchanged; the multi-line `--body`/`-m` prose floor is unchanged
     because a dropped span's content is dropped either way.

  3. **REOPENED ACCEPTED RESIDUAL:** a stdin heredoc (`python3 - <<PY … PY`, no `-c`) was recorded
     as uncovered and accepted in the PowerShell lane's comment. It is reopened here on new
     reachability evidence rather than treated as an oversight: this repo's own session record shows
     an agent reaching for exactly that form to patch a file
     (`.work/handoffs/20260809T082720Z-handoff-post-2008-followups.md:211`, `python - <<'PY'`), and
     widening the `-c` arm raises the pressure toward it, since a refused `python -c` write reroutes
     most naturally to the heredoc. The `-` is what makes it inline: the code sits in the command
     string the hook reads, not in an opaque script file. The acceptance comment is updated in both
     `block-hook-bypass.sh` and `lib/powershell/ps-command.sh` rather than contradicted.

  **Direction of every change: 23 granted → refused, 1 refused → granted.** Measured, not asserted:
  the new assertions were run against the PRE-change hook and the failures enumerated
  (`PASS=377 FAIL=15`, every one `expected 2, got 0`), then adversarial probes written afterwards
  specifically to hunt the other direction turned up eight more rows, now assertions as well.

  The **one** in the other direction is `foo "a<newline>" echo x > f`, and it is a false positive
  being removed rather than a new exemption. Fusing the two sides of a span back into one segment
  also puts whatever preceded the span at the segment start: there bash's command word is `foo` and
  `echo` is one of its *arguments*, so the redirect's producer is another program and this guard is
  producer-scoped by design. The newline previously split it into a bogus `echo x > f` segment. The
  single-line spelling `foo "a" echo x > f` was already allowed, so this makes the multi-line form
  agree with shipped behavior; both are asserted, as is the mirror case (`echo "a<newline>" x > f`,
  where the command word really is the producer) which moves the other way.

  It is one row and not a class, verified rather than reasoned: every command PREFIX the file already
  models was probed in front of a multi-line span against both hooks: env assignments, `env`,
  `if…then`, `!`, `exec -a NAME`, and a leading redirect. All still block, because `_cmd_prefix` /
  `_modifier_opt_arg` / `_leading_redir` peel on the fused segment. Each is pinned with its
  single-line control. Every remaining floor keeps its `rc=0`: the name anchor, the `#1601`/`#2148`
  over-block repros re-run for each new spelling, the multi-line prose/`--body` floor, the
  `/dev/null` discard floor, and the stdin floor.

  **Accepted residual, restated at its narrowed width:** `python3 <<PY … PY`, stdin with **no** `-`
  argument, stays uncovered. Matching a bare trailing interpreter token would flip
  `echo "pathlib" | python3` and `cat script.py | python3` to blocked, so that exemption costs this
  one spelling; both floors are asserted. Same discipline as the `-c` arm: no gap is allowed between
  the interpreter and its flag beyond a `-<digits>` version selector, so `python3 -O - <<PY` is
  uncovered too. Admitting an arbitrary option-shaped token is what would let a *script path*
  through as one. Inline writes via other interpreters (`node -e`, `perl -e`, `ruby -e`, `sed -i`)
  remain out of scope, unchanged.

## [0.27.2]

### Fixed

- **`skill-reference-verify` and `stale-path-verify` treated a malformed `replace_all`
  extraction like a legitimate `false` (#2126).** Both hooks now accept only the
  stringified `"true"` / `"false"` values the jq filter produces; any other shape skips
  verification rather than proceeding on the permissive branch.

### Changed

- **Eight prose references still named 0.26.0 as the release that made `block-hook-bypass`'s
  exemptions operand-keyed. It is 0.27.0.** No behavior changes, no assertions moved. The #2226 work
  was written against 0.26.0 and renumbered when `main` took that version for the
  `block-dangerous-git` / `block-no-verify` `jq` fail-closed change (#2146) while the branch was
  open. The renumber reached the CHANGELOG heading, the manifest version and the entry's own
  comparison table; it did not reach the narrative around them, so the README caveat paragraph (2),
  the note above `scratch_target_exempt` (1), three comments in the contract test, and the erratum
  inside the 0.25.1 entry (2) each pointed a reader at a release that documents something else
  entirely. 0.26.0's own heading and entry are untouched. That is the one 0.26.0 reference in this
  plugin that is correct.

## [0.27.1]

### Fixed

- **`stale-path-verify.test.sh` comment now matches the shipped `[Ss]` exemption.** The
  assume-unchanged case comment claimed only uppercase `S` was exempt; the hook and the test
  nine lines below both treat lowercase `s` as skip-worktree too. (#1555)

## [0.27.0]

### Fixed

- **`block-hook-bypass` exempted a quoted redirect target on its first word, so a write whose real
  destination was somewhere else entirely was waved through as a `/dev/null` discard (#2226).**
  A quoted redirect operand is ONE pathname to bash. This guard decided its target-based exemptions
  on the operand's first whitespace- or separator-delimited fragment, because the machinery either
  side of that decision disagreed about what a kept operand is: `strip_literals` **keeps** a quoted
  write target as literal content, dropping the quotes so a quoted target still reads as a write,
  while `normalize_segments` then read a `;`, `|`, `&`, `(`, `)` or newline *inside* it as a segment
  boundary and `_redir_scan`'s target class ended at whitespace.

  Measured at `56f5cd21` (0.25.3), hook invoked as a decision function on a `PreToolUse` Bash
  payload, with `rc=2` blocked and `rc=0` allowed:

  ```text
  rc=0 :: echo x > "/dev/null ../../etc/pw"        # exempted on the word /dev/null
  rc=0 :: echo x > "/dev/null;/../../etc/passwd"
  rc=0 :: echo x > '/dev/null ../../etc/pw'
  rc=0 :: echo x > /dev/"null ../../etc/pw"
  rc=0 :: echo x > /dev/null\;/../../etc/passwd    # the unquoted escaped spelling
  rc=0 :: cat > "/dev/null ../../etc/pw"           # and the cat lane
  ```

  Nothing named `/dev/null` is the destination in any of them. Reaching a *chosen* file this way
  needs a directory whose name ends in the whitespace-bearing fragment to already exist, so this is
  correctness and defense-in-depth rather than a demonstrated escape. But it is the exact assumption
  every target-based exemption rests on, and this guard now has two.

  `strip_literals` marks a kept operand's literal content with two sentinels. `\x03` **OPAQUE**
  stands in for one character whose literal value would read as syntax downstream, or for a backslash
  escape this strip cannot reproduce faithfully (inside double quotes bash *retains* the backslash
  unless it escapes `$`, `` ` ``, `"`, `\` or a newline). It is inert to every scan, so the operand
  survives as one token, and its presence means the pathname is not recoverable here, so no exemption
  of any kind may be granted. `\x04` **QUOTED** is emitted where a kept span opens; the discard
  compare strips it, so `> "/dev/null"` is still a discard, while the scratch-root axis keeps its
  shipped floor of never exempting a quoted operand. A raw `\x01`-`\x04` byte arriving in the command
  text is mapped to OPAQUE, so a forged sentinel can only ever *cost* an exemption.

  Every mark is gated on "this word began right after a `>`", the same test the quoted-operand keep
  already used, now factored out and applied to the unquoted backslash branch too. **That gating is
  what contains the change, not tidiness:** `normalize_segments`, `_producer_head`, `_cat_redir` and every
  whitespace trim in the file are byte-for-byte as shipped, so an escaped separator *between*
  commands (`echo x \; > f`) still travels the unchanged `\x02`-to-space path, and a backslash in a
  command word (`/c/Python313/python3.exe -c`) is untouched. #1680 and #1667 read this same
  normalization; their shapes (`echo x >&2`, `printf … >&2`, `echo x &>file`, `1>&2`, `2>&1`,
  `>&2>file`, `cat 1>&2`, `cat 1>&-`) carry no quotes and no backslashes, emit no mark, and were
  measured before and after with **no delta**. Neither issue moves.

### Changed

- **The scratch-root exemption's fail-close is keyed on the redirect operand instead of the whole
  raw command, retiring both blunt edges 0.25.1 documented (#2236).** With the operand/quote
  association restored above, `scratch_target_exempt` no longer has to infer it from
  `${COMMAND#*>}`. It reads the operand's own marks, so the two frictions 0.25.1 recorded as
  unfixable-without-#2226 are gone:

  | command, root `/tmp/scratch` | 0.25.3 | 0.27.0 |
  | --- | --- | --- |
  | `echo x > /tmp/scratch/f && grep foo "notes.txt"` | blocked | **allowed** |
  | `echo x > /tmp/scratch/f; cat "notes.txt"` | blocked | **allowed** |
  | `echo "a > b" > /tmp/scratch/f` | blocked | **allowed** |
  | `echo 'x > y' > /tmp/scratch/f` | blocked | **allowed** |
  | `echo x > "/tmp/scratch/f"`, a merely quoted operand | blocked | blocked |
  | `echo x > "/tmp/scratch/a;/../../etc/passwd"` | blocked | blocked |

  **Grade every verdict this release moves on the direction that matters:** refusing an exemption is
  friction, granting one is a bypass. Counted from the new suite run against 0.25.3's hook, which
  reports 19 failures split 15/4 by direction:

  - **15 move from GRANTED to REFUSED.** The `/dev/null` family above in its quoted, single-quoted,
    partially-quoted, escaped, fd-numbered (`1>`), `cat`-lane and real-file-then-operand spellings,
    plus a multi-line quoted operand, an operand continued by a backslash-newline, and an empty
    quoted target (`> ""`).
  - **4 move from REFUSED to GRANTED:** the first four rows of the table above. That is the entire
    grant surface of this release, and each one lands on a target the marks *prove* was bare: no
    quote mark, no opaque mark, no backslash.

  A forged sentinel byte and an escaped-space operand are **not** in either set: both already blocked
  at 0.25.3 and are pinned here as regression guards, not flips. The scratch axis's own floor is
  deliberately *not* widened even though the operand is now known precisely: a quoted operand stays
  non-exempt, and 0.25.0's assertion saying so is untouched.

  0.25.1's entry below says the breadth "stays" and that narrowing it needs #2226. Both were true
  when written; #2226 is now fixed and this entry is that entry's erratum. Per Keep a Changelog the
  0.25.x entries are left as they shipped.

  One assertion 0.25.0 shipped is **retired** rather than kept: `control: /dev/null still shows the
  inherited truncation (#2226, allowed)`, which 0.25.0's own PR wrote so that it "flips visibly when
  this issue is fixed". It is replaced by six `/dev/null` assertions covering the whole family, not
  just its `;` spelling. Every other 0.25.0 and 0.25.1 assertion still passes unmodified except the
  four graded above.

## [0.26.1]

### Fixed

- **`block-dangerous-git` `repo_oid_width` no longer caches a width-0 failure or misdiagnoses it as a movable lease (#2227).** When `git rev-parse --show-object-format` fails, the guard now surfaces the git error, refuses to cache the failure for the rest of the invocation, and blocks with a distinct message from the abbreviation/wrong-width case, so a literal full-width SHA is not blamed on the operator when the repository's hash format could not be read.
- **`--no-force-with-lease` now clears unknown-width lease state.** A trailing negation that cancels every preceding `--force-with-lease` also resets `lease_width_unknown` and `_lease_oid_width_unknown`, so a pinned lease whose width probe failed is not incorrectly blocked after the negation.

## [0.26.0]

### Changed

- **`block-dangerous-git` and `block-no-verify` now FAIL CLOSED when `jq` is missing (#2146).**
  `hook::require_jq` skipped the whole hook and exited 0 after one notice per session, so on a
  machine without `jq` the guard was off: measured, `git push --force origin main` was **allowed**.
  The same two scripts already fail *closed* on the other input they cannot parse, where a command
  above `MAX_COMMAND_LEN` is treated as obfuscation and blocked, so one script held two opposite postures
  toward "I cannot read this input", and an author who could not fit a dangerous command under
  16384 characters could simply be somewhere without `jq`. These two now deny instead, naming `jq`
  as the missing prerequisite and pointing at the same install route the skip notice used.
- **BREAKING for a `jq`-less machine, and stated plainly:** these guards run on every Bash and
  PowerShell tool call, and without `jq` they cannot read the command at all, so they cannot tell a
  dangerous one from a safe one and deny **both**. Every matched tool call is blocked until `jq` is
  installed or the guard's own `block_dangerous_git_enabled` / `block_no_verify_enabled` option is
  set to false. That is the hard dependency the fail-closed decision accepted; a `jq`-free substring
  pre-check was considered and rejected for manufacturing a false sense of coverage. The kill switch
  still bypasses the guard on a `jq`-less machine, since `hook::check_enabled` runs before the gate.
- **Every other guardrails hook is unchanged and still fails OPEN.** Membership in the fail-closed
  class is mechanical, not a taste judgment about severity: a hook qualifies iff it *already* fails
  closed on another unparsable-input condition (today, a `MAX_COMMAND_LEN` ceiling). Exactly two do.
  `block-hook-bypass` and `block-noncanonical-commit` were considered and deliberately left
  fail-open. They guard a reversible file write or a message shape, and neither holds the internal
  contradiction. New `require-jq-posture.test.sh` pins the membership so the class cannot drift, and
  measures the four-cell ALLOW/DENY grid with `jq` genuinely unreachable (hidden by overriding the
  *lookup*, never by touching `PATH`, which would also remove `git` and produce the same answer for
  an unrelated reason), with the `jq`-present column as the discrimination control and an advisory
  hook as the posture control.

## [0.25.3]

### Fixed

- **`skill-reference-verify` reported an untouched, pre-existing reference when an Edit carried
  `replace_all: true`.** Partial-edit reconstruction separates an occurrence the call wrote from a
  coincidental one by requiring the anchor to occur exactly once, and `replace_all` is precisely
  where that rule is suspended, because there every occurrence is supposed to be the edit's own
  footprint. It is not: after `ghost` replaces `setup` everywhere, the `ghost` inside a pre-existing
  `ghost-old` matches the anchor too, and the guard named a reference the call never touched.

  The issue this closes proposed it might be unfixable, on the ground that nothing in the payload
  separates the two. That holds for `tool_input` and fails for `tool_response`, which carries the
  Edit tool's structured output: `structuredPatch` marks the lines the call actually wrote with a
  leading `+`. Under `replace_all` only, an occurrence is now kept just when its physical line is
  one the patch reports as written. The suspended uniqueness rule gets an external witness instead
  of nothing.

  Both halves of that were confirmed against pages fetched 2026-08-10 rather than recall:
  `PostToolUse` input carries `tool_response`, "the result it returned", and that field is "the
  tool's structured `Output` object" ([Hooks reference](https://code.claude.com/docs/en/hooks));
  `Output` for Edit is `FileEditOutput`, whose `structuredPatch` is `Array<{oldStart, oldLines,
  newStart, newLines, lines: string[]}>` ([Agent SDK TypeScript
  reference](https://code.claude.com/docs/en/agent-sdk/typescript), "Edit").

  Matched by line TEXT, not line number, for two reasons: numbers are wrong the moment another
  PostToolUse hook reformats the file between the write and this read, which is the case the
  reconstruction fallback already exists for, and mapping a character offset back to a line number costs a
  whole-prefix scan per occurrence, reintroducing the quadratic term 0.21.0 removed. The residual
  imprecision runs in the safe direction: an untouched line whose text duplicates an edited one is
  kept, and two references sharing one physical line stand or fall together.

  Gate 3 may only ever REMOVE an occurrence when it can positively identify at least one the call
  wrote. Found in review: comparing the on-disk line to the patch's line verbatim undid the
  reformatting tolerance the per-line fallback exists to provide. An earlier-ordered PostToolUse hook
  that reflows whitespace leaves the anchor locatable, since a literal substring search does not care
  what surrounds it, while changing the physical line, so a genuinely written reference was silently
  dropped. Two corrections: comparison is whitespace-normalized, covering the reflow formatters
  actually perform; and if the witness recognizes no occurrence at all it **abstains**, leaving the
  unfiltered set, because a witness matching nothing is stale rather than discriminating. Without the
  abstain, a formatter that rewrote more than spacing turned this gate from a filter into a silent
  mute. Both residuals now run in the same direction: over-reporting, never under-reporting.

  Deliberately inert outside its one case. A multi-line `new_string` is not filtered: its anchor
  extent spans several lines, matches no single patch line, and filtering would erase every finding
  rather than narrow them. A payload with no `tool_response`, and every non-`replace_all` Edit,
  behaves exactly as before. Field supply is **observed, not merely documented**: an independent
  reviewer captured a live PostToolUse payload on `claude 2.1.225`, in which `tool_response` arrives
  as an object carrying `structuredPatch` (complete, not truncated, at 42 replacement sites in a
  300-line file). The read is shape-tolerant regardless: a non-object `tool_response` yields an
  empty witness and leaves the filter inert, rather than erroring the payload parse and silencing the
  whole guard.

  Scope worth stating plainly, since it is broader than "fixes one false positive": under
  `replace_all`, a genuine reference sitting on a line the patch reports as CONTEXT is no longer
  reported. That is the gate working as designed, since a context line is one the call did not write,
  but it does narrow what this guard says about a `replace_all` edit.

## [0.25.2]

### Fixed

- **`block-convention-violation` read the wrong repository's git config, so a commit whose
  subject violates the team convention passed unblocked.** Its `effective_dir` scanned EVERY word of
  the command for `-C`, with no `[git, subcommand)` slice and no wrapper replay, the shape the shared
  parser from #1785 replaced, and that #2100 removed from `block-dangerous-git`. It failed
  in the opposite direction from that sibling: not blind to a chdir, but inventing chdirs that were
  never there. In `env -u -C git <alias> …`, GNU env's `-u NAME` consumes `-C` as the variable to
  unset, so git never moves, yet the every-word scan composed `<cwd>/git` and looked for the alias
  there. The consumer that matters is the gitconfig alias lookup, which has neither a stdin-form
  gate nor an exemption gate and fails OPEN: reading the wrong repository's config silently misses
  the expansion, the guard never learns the real subcommand is `commit`, and the convention goes
  unenforced. `effective_dir` now takes git's own globals only, the slice from the resolved git
  token to the subcommand, preceded by any genuine wrapper chdir replayed from
  `HOOK_GIT_RESOLVED_WRAPPER_DIRS`, which is the one parser that can tell a real `env -C <dir>`
  from the `-C` in `env -u -C git`. The sequencer probe at the same call site is corrected with it.

  A post-subcommand `-C` is `--reuse-message`, not a directory, and the distinction is purely
  positional. Note that `git commit -C HEAD` cannot itself demonstrate this: `-C` sets the
  reuse-message exemption and the hook returns before `effective_dir` is ever called, so that
  invocation answered "allowed" both before and after and would read as already fixed. The
  positional case is covered through the alias lookup instead, where no exemption applies.

  **Acceptance behavior changes** (hence a minor bump): a wrapped alias invocation whose expansion
  is `commit` is now content-gated where it was waved through, and one whose alias exists only in
  an unrelated directory the scan used to compose is no longer blocked on an expansion git would
  never perform.

- **A `!` shell alias lost the directory its invocation resolved to, so a prepared merge commit was
  blocked instead of exempted.** Found in review of the above. A `!` alias body re-parses as a NEW
  top-level command, and that fresh argv carries neither the wrapper that moved git nor git's own
  globals, so `env -C <dir> git <alias>` resolved the alias in `<dir>` and then evaluated the alias
  body's sequencer probe against the payload cwd. With a merge in progress in `<dir>`, the commit
  git was about to make carries a prepared message and the guard documents an exemption for exactly
  that; it was gated instead. `effective_dir` now falls back to `HOOK_EFFECTIVE_BASE`, which the
  caller sets to the resolved directory around each `!` reparse and restores after, the mechanism
  `block-noncanonical-commit.sh` already uses. Pre-existing, not introduced by the scoping fix above;
  the fix simply made the path reachable enough to demonstrate.

  What this composes is the caller's directory, where the sibling asks git for the alias's real
  launch directory (git starts a `!` body at the work tree's top level). For this guard's two
  consumers the two agree: `config --get` and `rev-parse --absolute-git-dir` answer identically from
  anywhere inside one repository. They diverge only when a separate repository is nested below the
  composed path, which is deliberately not modeled here.

## [0.25.1]

### Changed

> **Erratum:** the second bullet below states that the fail-close's breadth stays, because narrowing
> it needs #2226. #2226 is fixed in 0.26.0 and the breadth is gone. The check is keyed on the
> redirect operand now. The mechanism this entry corrects for 0.25.0 was accurate for 0.25.x; see
> 0.26.0 above for what replaced it. Everything else in this entry is unchanged.

- **`block-hook-bypass`'s scope note now names `tee` and other inline-interpreter
  write families it does not model (#2218).** No behavior changes: lane-specific
  `_BYPASS_SCOPE_NOTE_BASH` / `_BYPASS_SCOPE_NOTE_PWSH`, two `SCOPE (documented
  residual)` blocks, the README residuals section, and five accepted-floor tests
  now move together so a reader does not credit the guard with POSIX `tee` or
  general interpreter coverage from the old "recognized inline interpreter code"
  wording, and a PowerShell block no longer claims `tee` is unseen when Tee-Object
  and its alias are modeled.

- **0.25.0 described the scratch-root exemption's fail-close inaccurately on every surface, twice
  over. Corrected, and pinned (#2236; root cause #2226).** No behavior changes: four documents
  become accurate and four regression tests now pin the boundaries they describe.

  0.25.0 said the exemption fails closed on "a quoted or escaped **operand**", "after the first
  redirect **operator**". Both halves are wrong in the same direction, implying precision the
  check does not have:

  1. **It is not operand-scoped.** It reads the whole raw command tail, not the segment being
     evaluated and not the target word, so a quote in an unrelated *later* segment cancels the
     exemption for an earlier, unambiguous write.
  2. **It is not keyed on the redirect operator.** `${COMMAND#*>}` splits at the first literal `>`
     **character**, without deciding whether that `>` is an operator at all. A `>` inside quoted
     *content* therefore starts the scanned tail early, and the closing quote of that same content
     lands inside it.

  Consequence of (2), and the case 0.25.0's own text got backwards: it claimed quotes *before* the
  redirect are the ordinary case and keep the exemption. That holds only while the quoted content
  contains no `>`.

  | command, root `/tmp/scratch` | verdict |
  | --- | --- |
  | `echo x > /tmp/scratch/f` | allowed |
  | `echo "hello world" > /tmp/scratch/f` | allowed |
  | `echo x > /tmp/scratch/f && grep foo "notes.txt"`, quote in a later segment | **blocked** |
  | `echo x > /tmp/scratch/f && grep foo notes.txt` | allowed |
  | `echo "a > b" > /tmp/scratch/f`, a `>` inside quoted content | **blocked** |
  | `echo 'x > y' > /tmp/scratch/f` | **blocked** |

  The breadth stays. It is one-directional, since the check can only ever *refuse* an exemption,
  never grant one, so the failure mode is lost convenience, never a bypass. Keying it on the real redirect
  operator, or narrowing it to the operand, both need the same thing: knowing which `>` and which
  quotes are syntax rather than content. That is exactly the association `strip_literals` destroys
  before this code runs, which is **#2226**, not a separate fix, and it is deliberately not attempted
  here. Recorded on #2226 as further evidence.

  The hook comment, the README, the manifest's option description and this entry now state the
  mechanism as it is: **any quote or backslash after the first `>` character, operator or not,
  anywhere in the command.**

  0.25.0's entry below is left as it shipped, per Keep a Changelog; this entry is its erratum.

## [0.25.0]

### Added

> **Erratum:** the fail-close scope described in this entry is inaccurate in two ways. See 0.25.1
> above for the corrected mechanism. The behavior described elsewhere in this entry is unchanged.

- **`block-hook-bypass` gains an opt-in scratch-root exemption, and with it its first
  target-scoped axis (#2210).** A read-only investigation that writes a throwaway probe file
  under a session or job temp root was blocked exactly like a repo-file write, reproduced twice,
  once against the reporting session and once against the validation pass that confirmed it, which
  was blocked by the installed guard while building a telemetry-sink probe under `/tmp`. None of the
  Write/Edit hooks this guard exists to protect (the nine formatters, secret-pattern detection,
  hardcoded-path checking, the three verifiers) would ever process such a file.

  **State the design change plainly, because it is one.** This guard is PRODUCER-scoped: it fires on
  `echo`/`printf`/`cat`/`python3 -c` as the command whose stdout reaches a file, wherever that file
  lives. The originating report framed a carve-out as a *tightening of the existing producer
  scoping*; it is not, and shipping that rationale would have been wrong. A carve-out by target path
  adds a new axis to the guard's design. The producer axis is untouched: an inline `python3 -c`
  write into an exempt root still blocks, and a test pins that.

  The new `block_hook_bypass_scratch_roots` option takes a comma-separated list of absolute
  directories and **defaults to empty, so no shipped behavior changes**. Two tests assert exactly
  that: a temp write still blocks with the option unset, and again with it set empty. The reported
  friction therefore persists until an operator names their own roots. That is deliberate, because the
  last target-based exemption of this shape (`/dev/null`) shipped a one-token bypass of the whole
  guard (write the discard first, the real file second), and the default trust surface stays
  byte-for-byte what it was.

  The match is made against a lexically normalized path, never a substring or a bare prefix compare.
  Windows separators and drive letters fold to the Git Bash spelling, so a root configured as
  `D:\jobtmp\scratch` covers a target written `/d/jobtmp/scratch/f`. `.` and `..` resolve by
  component, and containment requires the target to continue with `/` past the root's last
  component. (A backslash-spelled *target* is a separate matter and is never exempt: in bash a
  backslash is an escape, so it is not the path it looks like. See the fail-close below.) The
  adversarial floor is the point of the test block, not the happy path:

  | shape | verdict |
  | --- | --- |
  | `echo x > /tmp/scratch/f`, root `/tmp/scratch` | allowed |
  | `echo x > /tmp/scratchevil/f`, same root (a string prefix would exempt it) | **blocked** |
  | `echo x > /tmp/scratch`, the root itself; containment is strict | **blocked** |
  | `echo x > /tmp/scratch/../../etc/passwd` | **blocked** |
  | `echo x > /tmp/scratch/f > real.txt`, the effective-target rule the `/dev/null` exemption already survived | **blocked** |
  | `echo a > /tmp/scratch/f && echo b > real.txt`, an exemption cannot leak across segments | **blocked** |
  | a relative, `$VAR`, `~` or glob target | **blocked** |
  | `python3 -c "open('/tmp/scratch/x','w').write('a')"`, producer axis unchanged | **blocked** |

  **A quoted or escaped redirect operand is never exempt.** This was caught in review and is the
  sharpest edge on the whole axis. `strip_literals` keeps a quoted write target but **drops its
  quotes**, and `normalize_segments` then resolves a `;`, `|`, `&`, newline or space *inside that
  operand* as syntax, so `echo x > "/tmp/scratch/a;/../../etc/passwd"`, which bash treats as one
  pathname, reaches the containment check as the safe-looking prefix `/tmp/scratch/a`. Exempting
  that prefix would be precisely the one-token bypass the `/dev/null` precedent warns about. The
  only surviving evidence of the truncation is the raw command, so the exemption **fails closed on
  any quote or backslash after the first redirect operator**. Deliberately conservative: even a
  benign `> "/tmp/scratch/f"` loses the exemption, and an operator who wants it writes the target
  unquoted. Quotes *before* the operator (`echo "hello world" > /tmp/scratch/f`) are the ordinary
  case and keep it. Six tests pin the closed shapes.

  The same truncation reaches the **`/dev/null`** exemption and **predates this change**. Measured
  at `685dd381`, `echo x > "/dev/null;/../../etc/passwd"` is already allowed there. Fixing that half
  means teaching `strip_literals` to mark a kept operand's internal separators, shared machinery
  #1680 and #1667 also concern and wider than this row, so it is filed as **#2226** and pinned here
  by a control test that flips visibly when it is fixed.

  Two further residuals, both deliberate, both stated in the file and the README, both pinned.
  Normalization is lexical, not filesystem resolution: symlinks are not followed, because resolving
  them needs a subprocess per segment on a path this file deliberately keeps fork-free, and the
  target frequently does not exist yet. Naming a root is accepting that root's contents. And the
  compare is case-insensitive, because the segment scan runs over the lowercased command; on a
  case-sensitive filesystem a sibling differing from a root only in case is also exempt.

  Bash lane only. The PowerShell lane classifies on cmdlet/redirect co-occurrence and never resolves
  a single effective target, so there is no well-defined target to exempt there; its `$null` discard
  is unchanged.

## [0.24.3]

### Changed

- **Carries the shared hook library's new `hook::is_enabled` predicate.** `hook::check_enabled`
  exits the process when a plugin is gated off, which is correct for a hook but wrong for a
  caller that must keep running afterward. The resolution is now also available as a predicate
  that returns instead of exiting. No behavior of this plugin changes; the version moves so
  consumers receive the updated library.

## [0.24.2]

### Changed

- **Upstream doc stamps re-verified against the live pages (2026-08-10).** Each dated claim below was re-checked against the complete raw markdown source of the page it cites (`https://code.claude.com/docs/en/<page>.md`), not a summarized fetch, and each was confirmed by a verbatim quote before its stamp was refreshed. No claim changed; only the verification dates moved.

  - `hooks/skill-reference-verify.sh`: the manifest `skills` key adding to rather than replacing
    the default `skills/` scan, the marketplace-root exception the hook deliberately does not
    model, `.`/`./` both denoting the plugin root, and the root-`SKILL.md` single-skill
    auto-load condition (plugins reference, "Path behavior rules").

## [0.24.1]

### Fixed

- **`block-no-verify` and `block-dangerous-git` still allowed a NUL-bearing command after
  0.23.1 (#2122).** 0.23.1 stopped the helper's cardinality failure by stripping every NUL out of
  each value, which closed the fail-open for the content guards. It did not close the command
  guards: stripping SPLICES the bytes on either side of the NUL into one token the payload never
  carried contiguously, and the guards then match against that token. Measured at the hook boundary
  on the shipped hooks, `origin/main` at `fd075c27` versus this change, identical fixtures whose NUL
  is a real byte decoded from a JSON `\u0000` escape:

  | payload | main | this change |
  | --- | --- | --- |
  | `git commit --no-verify<NUL>x` | **0 allowed** | **2 blocked** |
  | `git push --force<NUL>x` | **0 allowed** | **2 blocked** |
  | a lone NUL, and a trailing NUL | **0 allowed** | **2 blocked** |
  | `git commit --no-veri<NUL>fy` | 2 blocked | 2 blocked |
  | clean `--no-verify` / clean `--force` / harmless | 2 / 2 / 0 | 2 / 2 / 0 |

  The last two rows are stated rather than counted: the splice happens to reassemble a real
  `--no-verify` in the fourth row, so `main` already blocks it and it evidences nothing, and no
  clean command changed verdict in either direction.

- **Both guards now fail CLOSED on a NUL byte in any field they read.** The new
  `HOOK_JQ_FIELDS_NUL` global reports the byte, and both guards block on it, ahead of their
  empty-command skip, so a command consisting only of NUL bytes, which strips to nothing, cannot
  pass as "no command". They refuse rather than match because the text a guard can read is not
  dependably the text that would run: bash **discards** a NUL while parsing a command it reads,
  Node's `child_process` **refuses** a NUL-bearing string outright, and which of them (if either) a
  hook payload reaches has not been traced. Refusing is correct under all of them and needs no such
  trace. Synced from `lib/hook-utils.sh`.

- **A non-zero return from `hook::jq_fields` still means the guards allow, and that is unchanged.**
  jq being absent, a malformed payload, a wrongly typed field, two concatenated JSON documents, or
  an empty buffer all still reach it, and every caller spells it `|| exit 0`. That path is out of
  scope here and is documented rather than claimed away.

## [0.24.0]

### Fixed

- **`block-dangerous-git` no longer clears an unsafe `--force-with-lease` by measuring the wrong
  repository (#2124).** The lease check accepts a `=<refname>:<expect>` whose `<expect>` is a
  full-width object id, because git cannot resolve one to something newer at push time. The width
  is the local repository's, and the guard probed the HOOK PROCESS's directory to learn it. Claude
  Code launches hooks from the session root and runs the Bash tool wherever the session stands, so
  the two differ routinely, and a payload `cwd` in a SHA-256 repository with the hook process in a
  SHA-1 one read a 40-hex lease as an immutable object id while git resolves it as a movable REF
  NAME where the push actually runs. That is precisely the hole `--force-with-lease` exists to
  close, and it needed no wrapper and no `cd`: a plain `git push` was enough. The payload's `.cwd`
  is now read and replayed as a LEADING `-C` ahead of any wrapper chdir, so it composes under git's
  own rules exactly as the wrapper replay already did. The base-resolution chain is
  `HOOK_EFFECTIVE_BASE` → `HOOK_CWD` → `CLAUDE_PROJECT_DIR` → `.`, adopted verbatim from
  `block-noncanonical-commit` rather than invented a second time; a `!` shell alias relocates the
  base for its reparse and it is save/restored around each one, since git launches that body in the
  relocated repository.
- **The alias re-expansion memo keys on the effective base, so a cached verdict cannot be reused
  across repositories (#2124).** Caught in review of this change, and a defect this change itself
  introduced: making the lease verdict a function of the base means the base has to be part of any
  key that memoizes that verdict, and `HOOK_ALIAS_MEMO` keyed only on kind, seen-set and command
  text. One Bash command invoking the SAME `!` alias text twice, first under a SHA-1 `git -C`,
  where a 40-hex expectation is a real object id and is correctly allowed, then under a SHA-256
  `git -C`, where the identical word is a movable ref name, had its second analysis skipped as
  already seen, and the guard exited 0. Verified against this branch's own pre-fix head rather than
  `origin/main`, which has no base-dependent verdict to cache wrongly: the buggy tree runs the width
  probe ONCE (`40`) and allows; the fixed tree runs it twice (`40`, then `64`) and blocks. The
  other cache, `repo_oid_width`, was checked for the same class and is already base-keyed, since its
  key is the replayed option list, which now leads with the base. That was confirmed empirically, not
  by inspection. `block-noncanonical-commit` keys its memo on the base for exactly this reason.

  The collision was unconditional rather than occasional: the `!` branch empties `HOOK_ALIAS_SEEN`
  *before* the key is built, so the old key reduced to kind + a constant + the reparse text, and two
  reparses of identical alias text collided at any depth, through `;` and `&&` alike. It could only
  ever be a bypass, never a false block: a memo hit skips analysis, skipping can only turn DENY
  into ALLOW, and the guard exits at the first blocking segment so nothing follows a DENY.

  **Cost, measured.** Keying on the base means the memo dedups less, so analyses now scale with the
  number of DISTINCT bases in one command instead of collapsing to one. Counted from the `bash -x`
  trace, distinct bases → analyses (width probes): old 1→1 (2), 4→1 (2), 16→1 (2), 32→1 (2); new
  1→1 (2), 4→4 (8), 16→16 (32), 32→32 (64). Linear, and that collapse to 1 was the defect, not an
  optimization worth keeping. `HOOK_ALIAS_WORK_MAX` (128) still bounds it and exhausting it fails
  CLOSED, so the weakened dedup costs work, never safety. A fixture pins 16 distinct bases as
  allowed-and-bounded, and the same walk with a SHA-256 base appended as still blocked.

  Two things the reviewer flagged as reasoned-not-run are now run. The memo does not survive a hook
  invocation: it is a shell variable in a process that exits, and the sha1-then-sha256 pair split
  across two separate invocations gives 0 then 2. The git-alias branch shares the memo under a
  different tag and is covered by construction, since the base is keyed inside
  `alias_reexpand_admit` rather than at the call sites; no live case is constructible there, because
  a git alias splices words into the same argv and cannot relocate the base.
- **`env -S` / `--split-string` no longer hides a whole command from the git guards (#2124).** `-S`
  exists so a shebang line can pass OPTIONS to env (`#!/usr/bin/env -S -i prog`), so the words it
  splits out are env's own arguments. `hook::git_resolve_index` spliced them back into the scan but
  resumed at the COMMAND dispatcher, which read a leading option in the split string as the command
  NAME and gave up. `env -S '-C <sha256-repo> git push --force-with-lease=main:<40-hex>'` and even
  a bare `env -S '-v git push --force'` resolved to no git at all, so the guard never examined
  them. Parsing now resumes inside env's own option loop, which also keeps env's single chdir slot
  last-wins across the splice (`env -C a -S '-C b git …'` reports `b`, as GNU env behaves). This is
  the LARGER of the two holes and it was not lease-specific: an independent adversary confirmed
  `block-no-verify` allowed `git commit --no-verify` and `block-dangerous-git` allowed
  `git reset --hard` behind the same `env -S` form. `hook::git_resolve_index` is the shared resolver,
  so the hole was shared: `hook-utils.sh` lives in 17 places (`lib/` plus 16 plugin copies) and
  every one of them was stale. Synced from `lib/hook-utils.sh`, so all 17 carry the fix.

### Changed

- **A RELATIVE `--git-dir` / `--work-tree` / `--namespace` / `-C` in a guarded command now resolves
  against the directory the TOOL CALL runs in, not the hook process's.** This falls out of the
  leading-`-C` base above and is the correct origin, since a relative path written in a tool call
  means relative to where that call runs, but it is a behavior change and is called out here so it is
  not read as a regression. An ABSOLUTE one is unaffected.
- `repo_oid_width`'s known-gap docblock is restated at its real width. It described the residual as
  needing "a SHA-256 repository, a lease pinned to a full-width hex word that is also a ref name
  there, and a compound `cd` into it", three conjuncts, when at the time the payload cwd was not
  read at all and neither the wrapper nor the `cd` was required. Reading `.cwd` closes that route;
  what remains is any SHELL relocation the static parser does not evaluate (`cd … && git push`, a
  subshell, `pushd`), and the comment now says so plainly. A documented gap that reads narrower
  than it is, is how this one survived review.
- The known-gap docblock also now records that the gap's PRIMARY symptom is a false BLOCK, not a
  bypass: with a shell `cd` the probe measures a base that is often not a repository, answers width
  0, and fails closed, so `cd <repo> && git push --force-with-lease=main:<literal full-width sha>
  origin main`, the exact form the block message prescribes, is denied from a non-repository session
  root. Fail-closed is right for an unresolvable base; the note exists so the next person to narrow
  the gap treats the false block as the symptom to measure.
- A second residual is now documented rather than left implicit: git EXPORTS an explicit
  `--git-dir` / `--work-tree` into a `!` shell-alias body, so the body inherits a repository the
  composed directory does not name and its lease is judged against the base. Reproduced against
  BOTH `origin/main` and this change. It is pre-existing, of the same family, and closing it means
  replaying inherited globals rather than a directory, which is a larger mechanism than the base
  chain adopted here.

## [0.23.1]

### Fixed

- **A NUL byte in a `Write`/`Edit`/`NotebookEdit` content field no longer disables the content
  guards.** Regression introduced by the `hook::jq_fields` conversion in 0.22.1: the helper
  delimits its batched fields with NUL, and JSON may legitimately encode a NUL inside a string, so
  jq emitted the raw byte, the field count came back wrong, and `secret-pattern-detection`,
  `hardcoded-path-check`, `skill-reference-verify`, `stale-path-verify` and `cli-flag-verify` all
  took their `|| exit 0` skip, so a credential or machine path placed after the NUL passed unblocked.
  Reproduced against `origin/main` (exit 2, blocked) versus 0.22.1 (exit 0, allowed). `hook::jq_fields`
  now strips NUL inside the jq filter, so the delimiter cannot collide with content and everything
  after the NUL is still scanned, matching the pre-conversion command substitution byte for byte.
  Regression cases added to `lib/hook-utils.test.sh`, `secret-pattern-detection.test.sh` and
  `hardcoded-path-check.test.sh`. Synced from `lib/hook-utils.sh`.

### Changed

- `skill-reference-verify` and `stale-path-verify` say plainly that keeping `replace_all`'s
  `// false | tostring` inside the jq filter is for parity with the pre-conversion output, not
  because a branch depends on it: every consumer tests `== "true"`, which `""` and `"false"` fail
  alike. Comment only; behavior unchanged.

- **Every remaining hook now parses its payload in ONE `jq` process (`hook::jq_fields`), not two or
  three.** #2007 introduced the helper and converted `block-dangerous-git` and `block-no-verify`; the
  other ten hooks still ran a separate `printf … | jq … | tr -d '\r'` pipeline per field over the
  same stdin envelope. Converted: `block-noncanonical-commit`, `block-convention-violation` (3 jq
  execs → 1 each), `hardcoded-path-check`, `secret-pattern-detection`, `skill-reference-verify`,
  `stale-path-verify` (3 → 1 each), `block-hook-bypass`, `flag-commit-pr-skill-bypass`,
  `cli-flag-verify`, `workflow-resilience-check` (2 → 1 each). Measured on Windows Git Bash with the
  arms interleaved in one loop and compared as paired deltas. Every sample is recorded in the PR.
  Conservative headline, the least-favorable quartile (p75) of the paired deltas: **-404 ms** per
  invocation for a 3-field hook and **-194 ms** for a 2-field hook, which agrees independently with
  the least-contended floor across 100 iterations (-394 ms / -192 ms). Medians run higher because
  this host was running several agents concurrently (-1033 / -991 ms for 3 fields, -274 ms for
  2 fields; -687 ms end-to-end across a whole `block-noncanonical-commit` invocation). Direction is
  not in doubt: the converted arm was faster in 87-95% of paired iterations. No behavior change:
  every hook's contract suite passes unchanged, the `// "Bash"` tool-name default moves to the
  bash-side expansion (the `block-dangerous-git` pattern), and a jq failure still exits 0 through the
  same empty-field guard it always did.
- `hardcoded-path-check` and `secret-pattern-detection` now serialize the per-tool content field in
  the same call as the tool name, i.e. BEFORE the file-path exclusions and the `git check-ignore`
  skip that used to precede it. Deliberate: the payload is already buffered in memory, so the
  marginal cost on a skipped write is one copy out of jq, traded against one fewer process on every
  path, and process creation, not jq's parse, is what costs on this host.
- `skill-reference-verify` and `stale-path-verify` keep `replace_all`'s `// false | tostring` INSIDE
  the jq filter. `hook::jq_fields` wraps each filter in `// ""`, and jq's `//` treats the boolean
  `false` as empty, so a bare `.tool_input.replace_all` would come back `""` instead of `"false"`.

## [0.23.0]

**Note on the version bump.** MINOR rather than patch, on the same test 0.22.1 applied: does the
change alter what the guard reports on? It does, in one direction. `RECONSTRUCT_MAX_CHARS` is now
read as BYTES rather than characters (see the docblock at `skill-reference-verify.sh`), so a large
multibyte file that previously fit under the character cap can now exceed the byte cap and skip
reconstruction. That is a narrowing a consumer can observe, so it does not belong in a patch
release, even though the locale pin itself is a fix and the rest of the entry is a relabel.

### Fixed

- **`skill-reference-verify`'s partial-edit reconstruction ran in the consumer's ambient locale,
  so its matcher semantics and its cost were whatever the invoking shell happened to be set to.**
  Every search the reconstruction performs is LITERAL, but bash's `%%` pattern strip DECODES
  rather than compares under a multibyte locale, so the same scan is charged roughly 6.5x for a
  decode it never uses. Measured on a lightly-loaded Windows/Git Bash host (bash 5.3, 32 logical
  cores at ~18%), one no-match scan costs 0.054 s at 32 KiB / 0.221 s at 64 KiB / 0.880 s at 128 KiB
  under `LC_ALL=C`, against 0.395 s / 1.447 s / 5.786 s under `en_US.UTF-8`. The function now pins
  `local +x LC_ALL=C` for its own scanning, which makes both its cost and its matcher independent
  of the caller. No wall-clock bound is claimed from those figures. The ratio is the finding.

  The `+x` is what keeps the pin out of the child processes, not an incidental detail. A plain
  `local LC_ALL=C` inherits the export
  attribute whenever the consumer exported `LC_ALL`, which pushes the pin into the `grep`/`sed`
  children; `[[:space:]]` admits some non-ASCII spaces under a UTF-8 locale but never under C, so
  an exported pin silently drops a reference whose argument separator is one of them. That costs
  detection and buys nothing: the entire ~6.5x is bash's own matcher, and `grep -oE` over the same
  64 KiB measured 0.139 s under BOTH locales. Un-exported, the children keep running in the
  caller's locale exactly as before, verified identical on Git Bash (Cygwin 3.6.9, bash 5.3) and
  on Linux (glibc 2.39, bash 5.2), which is what rules out a platform-specific `+x` semantic.

  WHICH non-ASCII spaces qualify is the host C library's table and is not portable: glibc dropped
  U+00A0 and U+202F from `space` in 2.26, while Cygwin/MSYS still classifies them; U+3000 and
  U+2028 are admitted by both. The regression case therefore DISCOVERS a separator the host
  actually classifies differently between the two locales instead of hardcoding one. An earlier
  revision hardcoded U+00A0, which passed on Windows and failed on Linux CI because it asserted a
  libc's classification rather than this hook's behavior. If no candidate discriminates, the case
  reports a loud, reasoned skip naming the platform rather than passing quietly.

### Changed

- **The reconstruction cost curve in `skill-reference-verify` is now labeled with the locale it
  was measured in.** The published figures (0.07 s at 32 KiB … 3.94 s at 256 KiB) match the
  C-locale column, but the hook did not then run in the C locale, so the table described a locale
  the code never used. The pin above makes C the actual locale, so the figures are re-labeled
  rather than re-measured; a re-check on a second host of the same shape read 0.054 s / 0.221 s /
  0.880 s / 3.410 s at 32 / 64 / 128 / 256 KiB.

## [0.22.1]

### Fixed

- **`secret-pattern-detection` and `hardcoded-path-check`, both BLOCKING PreToolUse guards,
  produced NO VERDICT AT ALL for a payload of 65536-65663 bytes.** Not slow: deadlocked. Bash
  delivers a here-string by filling a pipe ITSELF, before the reader is exec'd, and it appends a
  newline, so a payload in that band puts the write 1-128 bytes past the 65536-byte pipe capacity
  and blocks forever (at >=129 bytes over, bash spills to a temp file and it works again, which is
  why 65535 and 65664 always passed and only the band between them hung). Measured on Git Bash
  against the pre-fix hooks: a 65536-byte Write carrying a live-shape AWS access-key id returned
  nothing at a 200-second bound, where the same token in a small payload exits 2 immediately. Both
  hooks are registered at `timeout: 60`, so the harness cancels the guard and the verdict is lost,
  a fail-open reachable by any agent that controls the size of what it writes. Every whole-payload
  `<<<` in the plugin now feeds its reader through process substitution instead: the two pre-filter
  gates in `lib/path-detection/hardcoded-path-patterns.sh`, the fast-reject and per-pattern
  itemization in `secret-pattern-detection.sh`, and the telemetry-label grep in
  `hardcoded-path-check.sh`. The last of those is payload-sized too, because `$VIOLATIONS` embeds
  each MATCHED LINE verbatim and the lib's `head -3` bounds the line count, not the byte count, so
  one 65KB minified line carrying a hardcoded path deadlocked on the blocked path after the stderr
  message but before `exit 2`. Same class as #1587, which fixed `hook-utils.sh`'s JSON path and
  stopped there.

  `printf … | grep -q` is NOT the alternative, and the comment that previously justified the
  here-string was half right about why: `grep -q` exits at the first match and SIGPIPEs `printf`, so
  under the `set -uo pipefail` these hooks run with, the pipeline reports printf's 141, and
  `if ! grep -q …` reads any non-zero status as "no match" and early-returns clean, inverting a
  real detection into a fail-open. Process substitution keeps the writer OUT of the pipeline, so
  `pipefail` can never see its SIGPIPE, while preserving the early exit the gate exists for.
  Verified empirically at every boundary size under `set -o pipefail`, in both the match and
  no-match directions. This also resolves a contradiction inside the plugin: the pattern lib told
  readers to PREFER a here-string over `printf | grep`, while `hook-utils.sh` told them a whole
  payload must never go through `<<<` because it blocks at the pipe capacity. The lib now states the
  same rule as `hook-utils.sh` and cites it: a pipe when the reader drains its input (`jq`), process
  substitution when the reader may exit early (`grep -q`). `hook-utils.sh` itself is left byte-identical
  to `main`: its guidance was already correct, and the sync gate would require a version bump plus a
  changelog entry for all fourteen other plugins that carry the shared lib in exchange for a
  comment-only edit.

- **The same deadlock in six command-scanning guards.** `block-convention-violation`,
  `block-hook-bypass`, `flag-commit-pr-skill-bypass`, and the shared PowerShell command lib fed the
  whole Bash/PowerShell command, or segments derived from it, through `while … done <<<"$cmd"`,
  which deadlocks identically at 65536-65663 bytes. `workflow-resilience-check` did the same with an
  inline Workflow `script:`. All now use `< <(printf '%s\n' …)`, which is byte-identical to the
  here-string it replaces (`<<<` appends a newline unconditionally) and so cannot drop a final line.

### Changed

- Boundary regression cases at 65535 / 65536 / 65600 / 65663 / 65664 bytes in both
  `secret-pattern-detection.test.sh` and `hardcoded-path-check.test.sh`, including payloads where a
  real detectable secret / hardcoded path sits INSIDE the hang window and must still exit 2. Neither
  suite previously had a single payload-size case. Every case is bounded by `timeout` and asserts
  the EXACT expected code, with 124 reported as its own loud failure. A "non-zero means blocked"
  assertion would have accepted the hang and would not have caught this defect. The payload is piped,
  never fed to the hook with `<<<`, which would hang the test itself at exactly these sizes.

- README hook table: the six guards registered under the `Bash|PowerShell` matcher were all listed
  as `PreToolUse · Bash`; no row named PowerShell at all.

### Note on the version bump

Patch, deliberately. Payloads in the 65536-65663 band that previously slipped through on a cancelled
hook are now blocked, but nothing LEGITIMATE becomes refused that these guards did not already intend
to refuse. The fix restores the documented contract rather than widening it. (The 0.21.0 minor was
called out for an *acceptance* change that could refuse previously-allowed legitimate work; this is
not that.)

## [0.22.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.21.0]

### Fixed

- **`block-dangerous-git`'s hash-width probe ignored a wrapper's chdir, so an unsafe
  `--force-with-lease` passed.** A lease expectation is judged against the hash width of the
  repository the push will run in, and the probe replays git's own repository-locating globals to
  find it. It could not replay a WRAPPER's relocation: `collect_git_locating_opts` reads only the
  slice between the git word and the subcommand, as it must, since that walk cannot know which of
  `env`'s or `sudo`'s options take a value, so `env -C <sha256-repo> git push
  --force-with-lease=main:<40-hex>` probed the invoking SHA-1 directory, read the 40-hex expectation
  as an immutable object id, and allowed the push. Where git actually runs, that same word is an
  ordinary movable ref name, which is the exact hole `--force-with-lease` exists to close.
  `hook::git_resolve_index` already records the relocation in `HOOK_GIT_RESOLVED_WRAPPER_DIRS`, and
  it is the only parser that can tell a real `env -C <dir>` from the `-C` in `env -u -C git`, which
  moves nothing. The probe now replays it as leading `-C` words, ahead of git's own, so the two
  compose in execution order under git's rules rather than being modeled. Covered for `env -C`,
  `env --chdir=`, `sudo -D`, the composition with git's own `-C`, and the `env -u -C` non-chdir.
  **Acceptance behavior changes** (hence a minor bump): a wrapped push whose lease is a movable name
  where git runs is refused where it was allowed, and one whose lease is a real object id there is
  allowed where the misplaced probe refused it.

- **`skill-reference-verify` reported references an Edit never touched, missed short substring
  edits, and could spend its whole 30-second timeout on one large Edit.** Partial-Edit
  reconstruction located the hunk by line and then filtered the whole line by word token. All three
  defects were that filter: an untouched broken reference sharing a physical line with the hunk was
  readmitted by any word it happened to share (`legacy` in both the edited prose and
  `` `/alpha:ghost-legacy` ``); an Edit replacing fewer than four lowercase characters produced no
  token at all, so reconstruction gave up and every such edit went uncovered; and locating spent two
  full-file `grep` processes per hunk line, which a thousand-line Edit turned into a timeout, an
  advisory lost entirely, after delaying the tool call to get there. Reconstruction now reads the
  file once and keeps only the inline-code spans whose extent OVERLAPS the located anchor. Overlap
  is exact where the token filter was approximate, and has no minimum length to clear. The
  occurrence-uniqueness gate is unchanged: an anchor that cannot say which occurrence the edit
  landed on is still dropped rather than unioned.

  The timeout half needed both halves of its cost removed. Dropping the subprocesses left the
  per-line RESCAN, which is anchors TIMES file size. Measured on a Windows/Git Bash host, a
  thousand span-free hunk lines still cost 82 s against the 30-second budget. The hunk is written to
  disk contiguously, so it is now located WHOLE: one scan for the entire edit, and the span set is
  the same one the per-line walk produced, since a line anchor's extent is the text the edit wrote
  on that line and the whole hunk's extent is the union of exactly those. The same measurement is
  now 11 s at a thousand lines and 11 s at four thousand, so the hunk-size term is gone. Locating
  whole is also strictly better scoping: a hunk whose every line repeats but whose whole text does
  not used to be dropped as ambiguous line by line, and now resolves to the one place it names. The
  per-line walk survives as a fallback for a hunk that is no longer on disk verbatim. Another
  PostToolUse hook reformatting the file between the write and this read is the realistic cause.

  Measuring the scan itself then contradicted the bound that had been placed on it. One scan is not
  linear in file size, it is QUADRATIC: 0.07 s at 32 KiB, 0.24 s at 64, 1.07 s at 128, 3.94 s at
  256 on the same host, because bash's `%%` pattern strip walks the string rather than indexing it.
  A 4 MiB file, which the previous cap allowed, is ~18 minutes for a SINGLE scan, so the guard's
  worst case had never actually been bounded, only moved. Reconstruction now stops above 128 KiB,
  and the fallback's anchor cap falls along that same curve instead of being a flat count: 58
  anchors at 32 KiB, 14 at 64, 3 at 128. Above the cap the direct hunk scan is unaffected, so a
  complete reference is still reported and only partial-edit recovery stops, which is this guard's
  permitted failure direction. Both numbers are calibrated end to end against the hook rather than
  from the isolated curve, which understates the cost: it times an anchor that matches near the end,
  where one strip walks the file and the second is free, while a no-match strip walks it twice and
  the whole-hunk probe pays a scan before the fallback runs at all. Covered by a case that puts a
  large file and the fallback path TOGETHER, which neither the timing case (whole-hunk fast path)
  nor the correctness cases (three lines) reached. That case asserts what the cap DOES rather than
  how long it takes, with one reference inside the cap still reported and one past it not, because a
  wall-clock bound there measures the host: the same fixture read 21 s loaded and a smaller one 23 s,
  against an isolated scan of ~1 s at that size. A timing assertion that noisy fails on load and
  passes on a regression that happens to run on a quiet box.

- **`skill-reference-verify` reported a valid command as unresolved when its plugin declared custom
  skill paths.** Resolution hard-coded `plugins/<plugin>/skills/`, but a manifest's `skills` key
  holds a path or array of paths that ADD to that directory, and a declared path may point straight
  at a directory holding `SKILL.md` ([Plugins
  reference](https://code.claude.com/docs/en/plugins-reference), "Path behavior rules"). A skill
  loaded from a declared location now resolves, as does the documented single-skill layout (a root
  `SKILL.md` with no `skills/` subdirectory and no `skills` key). That layout is honored under its
  stated conditions only: a root `SKILL.md` beside a populated `skills/` is not loaded by Claude
  Code, so accepting it would suppress the advisory for a command that does not exist.

  The advisory's own text was wrong the same way the resolution had been: it named
  `plugins/<plugin>/skills/` as the place searched, whatever the manifest declared. The message now
  lists the directories the search actually covered, built from the same `skill_roots` the
  resolution used. The advisory ends by telling the reader to confirm against the tree, and pointing
  them at the wrong part of it is the one instruction that cannot survive being wrong. A plugin
  using the conventional layout still reads exactly as before.

## [0.20.0]

### Changed

- **The two behavioral-class advisory injectors now default OFF: `flag-commit-pr-skill-bypass` and
  `workflow-resilience-check`.** Issue #2021's hook-surface classification found these are the
  plugin's only two clean behavioral-class context injectors, fixed prose that consults no external
  ground truth (`flag-commit-pr-skill-bypass` emits a static nudge toward `/pull-request create`;
  `workflow-resilience-check` runs two greps and emits a fixed ~120-word checklist asserting nothing
  the model cannot derive). Per `docs/PLUGIN-PHILOSOPHY.md` "Instruction economy", a hook that
  corrects model behavior is an ablation candidate, and the evidence-gated order is **config-disable
  first where a kill switch exists**, so the scripts and their wiring stay, and a consumer opts back
  in by setting the existing `flag_commit_pr_skill_bypass_enabled` / `workflow_resilience_check_enabled`
  userConfig option to `true`. Deletion, if ever, is a separate change gated on ablation evidence.

  **Mechanism, stated because the shared helper's fallback points the other way:**
  `hook::check_enabled` reads the `CLAUDE_PLUGIN_OPTION_<NAME>_ENABLED` process mirror with an
  UNSET-means-true fallback, which would silently re-enable a default-off hook anywhere the harness
  does not materialize userConfig defaults into the environment. Both hooks therefore switch to an
  explicit opt-in test (`[[ "${VAR:-false}" == "true" ]] || exit 0`, the same shape session-flow's
  default-off `observer-arm` uses), and the `plugin.json` defaults flip to `false` so the
  configuration dialog and `${user_config.*}` agree. Per the current plugins reference
  (<https://code.claude.com/docs/en/plugins-reference>, fetched 2026-08-08), `default` is the
  "Value used when the user provides nothing" and options are "exported to hook processes as
  `CLAUDE_PLUGIN_OPTION_<KEY>`"; the script-side default is what makes the OFF posture hold when
  that export is absent. Each test suite now exports the switch ON for its behavior cases and pins
  the unset-switch no-op as its own case.

- **`block-noncanonical-commit` narrowed to the actual hazard: only a `-m` message that REALLY
  contains a newline blocks.** The guard used to deny every `git commit` that was not the `-F -`
  stdin form, `git commit -m "fix: typo"` included, which #2021 classified hybrid: the multi-line
  `-m` cross-shell mangling is a policy-grade hazard, but the blanket width policed style. Now:

  - a single-line `-m` passes; a `-m`/`--message` value carrying an actual newline blocks, in every
    spelling the argv scan sees: separated (`-m <msg>`), attached (`-m"<msg>"`), `--message=<msg>`,
    every accepted unique abbreviation of `--message` (any prefix from `--m` up to one letter
    short of the full spelling, separated or `=`-attached, since git's parse-options accepts any
    unique long-option prefix and `--message` is git commit's only `m`-initial long option;
    verified on git 2.55), and a short-option cluster ending in `m` (`-am <msg>`);
  - bare `git commit` / `git commit -a` (no message source; the old block) now pass: no `-m`, no
    mangling hazard;
  - repeated single-line `-m` flags pass: git itself joins them as paragraphs, no shell newline is
    involved;
  - the exemptions are unchanged (`--amend`, `-C`/`-c`, `--fixup`/`--squash`, `-F`, in-progress
    sequencer), as are the fail-closed structural refusals (`--config-env` alias shape,
    alias-traversal budget, unparsable PowerShell);
  - on the PowerShell tool a here-string `-m` value still blocks: the classifier blanks the body to
    a placeholder, so its content, multi-line by construction of the form, cannot be inspected,
    and the guard fails closed on it. A single-line literal PowerShell `-m` passes;
  - the `block_noncanonical_commit_allow` token `message-flag` now means "permit `-m` even with a
    newline"; the kill switch is unchanged.

  **Accepted residual, fail-OPEN and documented in the hook header:** a message attached to a
  short-option cluster (`-am"multi<NL>line"`) is not recognized, because which cluster letters take
  values is per-option knowledge the scan does not model, consistent with the guard's friction-not-sandbox
  posture. The test suite is respelled in both directions: every alias/wrapper/traversal fixture
  that asserted a block now carries a real-newline `-m` payload (so it still pins the machinery it
  was written for), and new cases pin the allowed single-line forms.

- **`hooks.json`: the two structurally separate PreToolUse groups carrying the identical
  `Bash|PowerShell` matcher are merged into one six-hook group.** Pure wiring cleanup flagged by
  #2021. Behavior is identical: per the current hooks reference
  (<https://code.claude.com/docs/en/hooks>, fetched 2026-08-08), all matching hooks run in parallel,
  and same-matcher groups are separate entries that each fire independently, so one group of six and
  two groups of four-plus-two schedule the same work.

### Fixed

- **Three stale hook headers said "Triggered on Bash tool calls" while wired `Bash|PowerShell`:**
  `block-hook-bypass.sh`, `block-noncanonical-commit.sh`, and `flag-commit-pr-skill-bypass.sh` now
  say Bash and PowerShell (cosmetic; the wiring itself was already correct).

## [0.19.5]

### Fixed

- **`block-hook-bypass` missed the explicit stdout redirect entirely, so `cat 1>file` and
  `echo x 1>file` were never caught.** `1>file` writes the file exactly as `>file` does, but both
  detection patterns only ever admitted the bare `>`: `_cat_redir` required `cat[[:space:]]*>` and
  `_echo_file_out` excluded any operator preceded by a digit, to keep `2>` out. That
  exclusion took the legitimate fd-1 spelling with it, so a single character defeated both lanes of
  the guard. Verified live against the shipped hook before the fix: `cat 1>real.txt` exited 0 while
  `cat > real.txt` exited 2.

  Both patterns now admit the explicit `1` before the operator. Other fds stay out: `_echo_file_out`
  still rejects a digit-prefixed operator except that `1`, so `2>` and `21>` do not match, and the
  `cat` lane matches neither. The fd-1 discard (`cat 1>/dev/null`) is still a discard, since the
  exemption reads the effective stdout target.

  **Three things a naive `1?>` widening gets wrong, all now pinned by cases.** (1) The fd digit
  needs a COMMAND BOUNDARY: `cat[[:space:]]*1?>` also matches `cat1>file`, an unrelated binary named
  `cat1` with an ordinary redirect, so the two spellings stay separate branches
  (`cat[[:space:]]*>` for the zero-space form, `cat[[:space:]]+1>` for the explicit one), the same
  word-boundary discipline `_producer_head` already applies to echo/printf. (2) An fd DUPLICATION or
  close has no file operand: `cat 1>&2` and `cat 1>&-` are not writes, and the segment is skipped
  when no file target was found. (3) That skip needs the target class to reject BOTH spellings of
  the dup's `&`: the literal one a correct `normalize_segments` restore produces, and the `\x01`
  sentinel that survived when the restore silently failed (see the next entry). Excluding only one
  of the two lets a dup read as a file named `2`, or as one named `\x012`, depending on the bash in
  use. Verified across the full matrix: write forms block, discards and dups and other-fds pass.

  **This was pre-existing, not a 0.19.3 regression.** 0.19.3 widened the same `1?>` spelling on the
  EXEMPTION side (`set_last_stdout_target`, so `cat >/dev/null 1>real.txt` could not sneak a write
  past the discard check) and did not touch detection. The two sides disagreeing is what left the
  hole visible: the exemption understood a spelling the detection never looked for.

- **`echo x >&2` and `printf x >&2` were blocked as file writes on bash 5.2 and newer.** Writing to
  a duplicated fd is not a file write, and both were refused. Reproduced against the shipped hook:
  `echo x >&2` exited 2 on `main`, 0 after the fix, while `echo x >&2 > real.txt` still exits 2,
  since bash applies redirections left to right, so the file is the effective stdout target there.

  **Cause: a substitution replacement that stopped meaning what it said.** `normalize_segments`
  protects a redirect `&` with a `\x01` sentinel so an fd dup is not split as a control operator,
  then restores it with `${normalized//"$soh"/&}`. Since **bash 5.2**, an unquoted `&` in a
  substitution REPLACEMENT expands to the text the pattern just matched, the `sed` rule, so that
  line restored the sentinel to itself. A silent no-op on new bash, still correct on old: the guard
  quietly behaved differently depending on the interpreter running it. The surviving `\x01` then
  matched `_echo_file_out`'s target class, and the producer lane, unlike the `cat` lane, has no
  emptiness skip, so an empty effective target fell through to a block. Restoring with `\&` fixes
  it. Confirmed by dumping the stored segment: `cat 1>&2` normalized to `$'cat 1>\0012'` before,
  `cat 1>&2` after.

  **Two defenses are kept against the same class of regression.** The sentinel exclusions in
  `_redir_scan` stay, so a dup is rejected whichever byte reaches the scan; and
  `producer_redirect_bypass` gained the `cat` lane's emptiness skip, whose absence is what turned an
  empty effective target into a block in the first place. Both are unreachable while the two target
  classes agree, which is precisely the equivalence that failed silently here.

## [0.19.4]

### Fixed

- **`block-dangerous-git`'s movable-lease block no longer prescribes a form it rejects.** The
  message told producers to pin the expectation with
  `--force-with-lease=<refname>:$(git rev-parse <ref>)`, but detection is static over the literal
  command string and never evaluates substitutions, so `$(git rev-parse <ref>)` reached the scan as
  an unresolved name in the `<expect>` slot and was blocked by the very message prescribing it. With
  every stated-expectation spelling rejected, amend-and-force was effectively unavailable without
  widening `block_dangerous_git_allow`; two independent producer lanes hit this and fell back to
  corrective commits.

  The message now prescribes what the hook already accepts, a literal object id of the repository's
  full hash width, resolved by running `git rev-parse` as a **separate** step, and says why a
  substitution cannot stand in for it. The no-expected-value message gained the same clause, so a
  producer bounced there does not walk into the movable block next.

  **Acceptance behavior is unchanged** (hence a patch bump): the literal-SHA form was already
  accepted, and the plain `--force`, bare `--force-with-lease`, refname-only, movable-name, and
  `${VAR}` / `$(…)`-in-`<expect>` forms are all still blocked. New cases assert the message text
  itself, the surface that was wrong.

## [0.19.3]

### Fixed

- **`block-hook-bypass` no longer blocks a READ-ONLY inline `open()`.** The python write-indicator
  set matched a bare `open[[:space:]]*\(`, so `python3 -c "import json; d=json.load(open('x.json'))"`,
  a read, was refused as a Write/Edit bypass. Reproduced verbatim against the shipped hook.

  **Design call (the discrimination boundary, stated because `open(f,'w')` and `open(f)` differ only
  by an argument):** `open(` on its own now says nothing about direction and is no longer an
  indicator. It counts as a write only when a python WRITE-MODE LITERAL also occurs in the same
  command: a quoted token built solely from mode characters, containing at least one of
  `w`/`a`/`x`/`+`, in an argument position (immediately after a comma, or after `mode=`). Read modes
  (`'r'`, `'rb'`, `'rt'`) carry none of those characters and no longer trip it.

  The check is **co-occurrence, not position**, and deliberately so: Bash ERE has no lazy quantifier,
  so a positional `open\([^)]*'w'` stops at the first `)` and would fail OPEN on a genuine
  `open(os.path.join(a,b),'w')`, while a greedy `.*` reaches into unrelated text anyway. This is the
  same mangle-resistant co-occurrence shape the PowerShell lane already uses, and it is checked in
  both directions by new cases.

  **Accepted residual, in the fail-CLOSED direction:** a read-only `open()` in a command that
  separately contains an argument-position `'w'`/`'a'`/`'x'`/`'+'` literal, for example
  `print(open('f').read(), 'a')`, still blocks. The argument-position requirement is what keeps the
  common read shapes clear: a dict subscript (`json.load(open('p'))['a']`) is preceded by `[`, not by
  a comma. **Second accepted residual, unchanged from before:** a bare `pathlib` mention is still an
  indicator on its own, so read-only inline python that merely imports `pathlib` still blocks. That
  indicator carries the `.write_text(` / `.write_bytes(` block today; narrowing it needs an explicit
  write-call set and is a separate change.

  **Test fixtures respelled, not relaxed.** Four PowerShell-lane cases asserted the accepted
  mention-over-block (and the here-string inertness) using a bare `open(` as their stand-in write
  indicator. Since a bare `open(` no longer *is* one, those inputs are respelled to `open(f,'w')` so
  they keep testing the contract they were written for; a new case asserts that the same mention
  carrying only a READ-mode open is now allowed, which is the fix rather than a hole.

- **`block-hook-bypass` no longer blocks `cat > /dev/null`.** A discard is not a file write, so the
  exemption the echo/printf lane already granted now applies to the `cat >` lane too, including the
  quoted spellings (`cat > "/dev/null"`, `cat > /dev/"null"`). The exemption is **segment-scoped**,
  not command-scoped: `cat > /dev/null && cat > real.txt` still blocks on its second segment. The
  `cat` scan and the echo/printf scan now share one segment splitter (`normalize_segments`) instead
  of two, so they cannot drift on escaped separators or on the `2>&1` fd-duplication sentinel.

  **The exemption resolves the segment's EFFECTIVE stdout destination, never the mere presence of a
  `/dev/null` redirect**, and getting that wrong would have been a one-token bypass of this entire
  guard. Bash applies redirections left to right, so `cat > /dev/null > real.txt` writes to
  `real.txt`, as does `cat >/dev/null 1>real.txt`. A presence test would have exempted both: write
  the discard first, the real file second. `set_last_stdout_target` walks the segment's stdout
  redirects and keeps the LAST target; only `/dev/null` there exempts. The inverse order
  (`cat > real.txt > /dev/null`) is a genuine discard and stays allowed.

  This replaces `_echo_devnull`, which was the same order-blind presence test on the echo/printf
  lane. That half was **pre-existing**, not introduced here, and both lanes now share the helper.
  The scan admits the explicit stdout spelling `1>` (`1>file` is stdout exactly as `>file` is) while
  excluding other fds (`2>`, `21>`), the combined form (`&>`), and fd duplications (`>&1`, whose
  target class excludes `&`). It sets a global rather than echoing: it runs per segment on every
  Bash call, and a command substitution would add a fork to each one.

- **`flag-commit-pr-skill-bypass` is registered at `timeout: 60`, not `10` (was the only guardrails
  hook below its siblings).** Measured runtimes of 12–19 s against a 10 s cap meant the hook was
  cancelled on essentially every firing: the commit/PR-skill advisory never ran, while still costing
  its full cap on every Bash/PowerShell call. Per the current hooks reference
  (<https://code.claude.com/docs/en/hooks>, fetched 2026-08-08), `timeout` is *"Seconds before
  canceling. Defaults: 600 for `command`, `http`, and `mcp_tool`; 30 for `prompt`; 60 for `agent`.
  `UserPromptSubmit` lowers the `command`, `http`, and `mcp_tool` default to 30, and `MessageDisplay`
  lowers it to 10."* Nothing in the harness pushes a `PreToolUse` `command` hook toward 10, so the
  value was authored. 60 is this file's established value for the same matcher (the other five
  `Bash|PowerShell` guards all carry it); the documented default is 600. The same page states that
  *"Hook entries merge across settings levels rather than replacing each other: user, project, and
  local settings add their own hooks without removing managed ones"*, so a consumer had no way to
  raise a plugin's timeout locally, which is why this had to be fixed in the plugin.

- **`cli-flag-verify` no longer reports npm's global config flags as hallucinated.**
  `npm ci --prefix ./vendor` was flagged `UNKNOWN_FLAG`. `--prefix` is one of npm's config keys, and
  every config key is simultaneously a command-line flag on every subcommand, and `npm --help` says so
  itself ("Specify configs in the ini-formatted file … or on the command line via:
  `npm <command> --key=value`"). Those keys appear in neither `npm <subcmd> --help` nor `npm --help`,
  and the authoritative list (`npm config ls -l`) prints `prefix = "…"`, not `--prefix`, so a generic
  `--help` flag-list parser cannot consume it. `npm` therefore joins `git` and `npx` as an excluded
  binary in `DEFAULT_BINS`, on the same recorded rationale: a non-exhaustive `--help` produces only
  real-flag false positives. Consumers who want it back can re-add it through the
  `cli_flag_verify_bins` option. **A per-subcommand→top-level `--help` fallback was considered and
  rejected as the fix**: it was measured against this repro and `npm --help` does not list `--prefix`
  either, so it would not have closed the finding.

### Changed

- **`block-dangerous-git` and `block-no-verify` read their payload with `hook::jq_fields`.** Both
  extracted `.tool_input.command` and `.tool_name` with two separate `jq` invocations; they now take
  both from one, using the helper `0.19.2` added to the shared lib. On Windows Git Bash a process
  spawn is `fork()` emulation (~140 ms), and both guards run on every Bash/PowerShell tool call.
  Failure semantics are unchanged: a missing `jq` or an unparsable payload exits 0 exactly as the
  empty-command skip did, after `hook::require_jq` has already surfaced the degraded state once per
  session.

## [0.19.2]

### Changed

- **Shared `hook-utils.sh`: a hook invocation spawns three fewer external processes (#1978).**
  Every hook that buffers its stdin paid an `awk` (one float division, to slice the read timeout), a
  `printf | tr -d '\r'` pipeline (a fork and an exec to delete one byte class from a string bash
  rewrites in place), and a `jq -e .` validity probe over a buffer the read loop had already parsed
  with jq. On Windows Git Bash, where process creation is `fork()` emulation, each spawn costs
  ~140 ms. Behavior is unchanged: the slice keeps the three-decimal form `read -t` is given, the
  buffer is CR-stripped as before, and the completeness verdict is reused only when jq itself
  produced it, so a host without jq still fails open exactly as it did. Also adds
  `hook::jq_fields`, which extracts several fields from one payload in a single jq process for
  hooks that read two or three of them. Synced from `lib/hook-utils.sh`.

## [0.19.1]

### Fixed

- **The PowerShell git sink no longer blocks a call-operator / dot-source of a CONSTANT target
  (#1968).** `ps::might_invoke_git`'s call-target branch matched any quote character after `&` or
  `.`, so `& "C:\tools\publish.ps1"`, the ordinary PowerShell script-invocation idiom, carrying no
  `git` token and a compile-time-constant path, routed to the fail-closed sink and was refused by
  a *git* guard. Both quote styles and the dot-source form were affected, and because the predicate
  is shared, the identical command false-blocked twice: once from `block-dangerous-git` and once
  from `block-no-verify`. The branch now matches only a genuinely computed target: a bare variable
  or subexpression (`& $tool`, `& (…)`), or a double-quoted string that INTERPOLATES
  (`& "$tool"`, `& "C:\tools\$ver\x.exe"`). Per PowerShell
  [`about_Quoting_Rules`](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_quoting_rules),
  a `$`-free double-quoted string and any single-quoted string are compile-time constants, so such
  a target is statically decidable as non-git. No fail-open: the literal-git probe runs
  quote-INTACT, so `& 'git' …`, `& "git" …`, and `& "C:\Git\cmd\git.exe" …` are still caught by
  name; the interpolated forms still block. Regression cases for both directions are checked in on
  both guards' suites.

- **The sink's block message named constructs that were not present, and omitted the one that
  was.** Both unparsable-command messages listed backtick / `--%` / subexpression / script-block /
  here-string regardless of which of the four sink triggers actually fired, so an operator blocked
  by a launcher or a computed call target was told to "remove the unparsable construct" when there
  was none to remove. `ps::classify_git_command` now records the trigger in `PS_SINK_TRIGGER` and
  each message prints a remediation line specific to it.

- **The unbalanced-here-string message names the terminator that matches the opener.** PowerShell
  pairs `@'` with `'@` and `@"` with `"@`
  ([`about_Quoting_Rules`](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_quoting_rules)),
  but the remediation line always said `'@`. An operator whose `@"` body was flagged and who
  followed the advice literally produced a command that was still unbalanced and still blocked.
  `ps::blank_herestrings` now records the hanging opener's quote in `PS_HERESTRING_QUOTE` and the
  line names the matching terminator, falling back to naming both when no opener was recorded.

- **The dynamic-invocation message no longer prescribes the form the operator already used.** It
  told them to "invoke the target by its literal name" and asserted that a constant quoted path is
  not blocked, but the invocation FORM is what routes a command to this branch, so
  `& 'git' reset --hard` names its program literally and is blocked anyway. Following the advice
  changed nothing. The detection is unchanged and correct: `&` plus a quoted string is what the
  guard's Bash tokenizer cannot read, so the command is refused unless it is provably git-free.
  The line now says to drop the `iex` / `&` / `.` and write the program as a plain command word,
  which is actionable for every shape that reaches it.

- **The sink remediation lines are now asserted on their TEXT, not just their exit code.** Both
  message defects above survived because every PowerShell sink case checked only that the command
  was blocked; `block-no-verify.test.sh` now captures stderr and pins the terminator selection and
  the drop-the-operator advice.

- **The fail-closed sink message now names its kill switch.** Unlike the sibling too-long and
  alias-cap fail-closed messages, the unparsable-command messages omitted the
  `block_dangerous_git_enabled` / `block_no_verify_enabled` escape hatch, leaving an over-blocked
  operator with no documented way out.

### Changed

- **Telemetry distinguishes the four sink triggers.** Both guards emitted a single
  `powershell-unparsable` form token for all four shapes that reach the fail-closed sink, which
  hid which one was responsible for a false-positive rate. The token now carries the trigger:
  `powershell-unparsable-herestring-unbalanced`, `-special-construct`, `-dynamic-invocation`,
  `-launcher`.

- **The git and python-write lanes answer "is this call target computed?" with one shared
  predicate.** The two lanes had drifted to different regexes for the same question. The git
  lane's blanket quote match is what produced the false positive above, while the python lane's
  interpolation-only match was already correct. The separator class and operator shape now live in
  one place (`ps::call_target_is_bare_computed`, `ps::call_target_is_interpolating_string`); each
  lane states at its call site which of the two shapes it admits. The python lane's behavior is
  unchanged: it takes the interpolating-string half only, as before. The shared operator prefix is
  spelled out in each predicate rather than concatenated in from a variable: mixing an unquoted
  variable with adjacent literal regex text in a `[[ =~ ]]` pattern is version-sensitive, and a
  predicate that quietly stops matching fails OPEN. The two named functions are the shared
  definition that prevents drift; a string constant would not have added to that.

## [0.19.0]

### Changed

- **`block-noncanonical-commit` now DEFERS a PowerShell command the classifier cannot parse
  instead of blocking it (#1858).** `ps::classify_git_command` rc 2 means "not faithfully
  tokenizable, and something git-shaped is in there", a form this guard never got to read, so its
  block message named a commit shape it never saw while `block-dangerous-git` blocked the same
  input with a message describing what was actually observed. The rc-2 arm now takes the same
  `exit 0` the sibling content gate `block-convention-violation` already takes, collapsing both
  nonzero arms into one deferral. Both arms emit a new telemetry `form` value,
  `powershell-deferred`, so a deferral stays distinguishable from an evaluated allow (rc 1
  previously exited with no telemetry record at all).

  **Residual exposure, stated rather than buried.** The two guards that retain the rc-2 block,
  `block-dangerous-git` and `block-no-verify`, each carry their own kill switch, so a
  configuration setting `block_dangerous_git_enabled` and `block_no_verify_enabled` to false while
  leaving `block_noncanonical_commit_enabled` on no longer blocks a git-shaped unparsable
  PowerShell commit. Under a default install, and under any configuration retaining either
  sibling, coverage is unchanged. The contract test asserts both halves, the deferral here and a
  live block on the same two inputs from each sibling, matched on the block reason, plus the
  residual itself with both kill switches off, so the deferral cannot silently become a hole.

### Fixed

- **Five telemetry schemas no longer claim their guard is Bash-only.**
  `hooks.json` registers `block-noncanonical-commit`, `block-no-verify`, `block-dangerous-git`,
  `block-hook-bypass`, and `flag-commit-pr-skill-bypass` on `Bash|PowerShell`, and each emits the
  payload's real `tool_name`, but every one of their schemas under
  `docs/conventions/hook-telemetry/data/` described `tool` as always `"Bash"` and `subject` as
  always the tokenized `Bash:<first-token>` form. A PowerShell call is not tokenized, and
  `hook::extract_bash_subject` returns the bare tool name, so both claims were wrong for half the
  matcher. Descriptions corrected; no payload change.

## [0.18.5]

### Fixed

- **Shared-heavy content could push hardcoded-path-check past its hook timeout, and a guard killed at
  its timeout fails open.** The macOS block defanged `Shared` tokens inside a per-candidate `while
  read` loop, spawning a `sed` and a `grep` for every candidate line. The loop's only escape was the
  trailing `head -3`, which fires when candidates *survive* the defang, so on a block where every
  candidate is a legitimate `Users/Shared` reference, nothing was ever written, the short-circuit
  never closed the pipe, and the loop ran to completion. The guard was slowest on precisely the
  innocent content the exclusion exists to serve, and fastest on violations.

  The defang now runs once over the whole candidate block. `sed` is line-oriented in this pipeline,
  with no `N`/`H` multiline commands, and `$` anchors per line in both shapes, so hoisting cannot change
  any individual line's result. A `grep -nE` over the defanged block yields the block-relative
  indices of the survivors, and `awk` selects those lines from the **original** block by `NR`, so the
  reported entry still carries the original line number and original un-defanged text. `grep -E`
  remains the sole matcher; `awk` does no regex work, so no second regex dialect enters and the
  shared `HPP_*` bodies stay the single source of truth.

  A block containing no `Shared` token at all skips the pipeline entirely via a bash-builtin
  substring test. The defang is a provable no-op there, so the common case costs nothing.

  The subprocess count is now constant instead of proportional to the candidate count. Measured
  through the hook over the same corpora on one machine, swapping only this library: the
  per-candidate loop spawned 210 `grep`/`sed` processes at 100 Shared-only lines (100 `sed` + 110
  `grep`) and its wall clock grew 13x for a 4x input increase, from 22s at 100 lines to 288s at 400. The
  hoisted form spawns 12 at either size and holds flat at ~10s. The regression case pins that count
  rather than a wall-clock ratio: elapsed time here is dominated by process-spawn latency, and
  repeats of the identical 400-line corpus measured 5.0s and 15.2s, a spread wider than the signal
  a timing ratio would have to resolve.

- **The survivor re-test now strips `grep -n`'s line-number prefix before matching.** The hoisted
  form re-tests the defanged candidates, and those lines still carried the `<n>:` prefix the first
  `grep -n` added, so a violation at **column 0** reached the re-test as `<n>:/Users/…` and could no
  longer satisfy the left boundary's `^` alternative. It matched only because the boundary class also
  accepts `:`, which is there for yaml/docker value position and carries no obligation to this
  pipeline: narrowing that class for its own stated purpose would have silently dropped a violation
  the first pass had already flagged. The strip is one more expression on the `sed` the defang
  already runs, so it costs no extra process, and it keeps both passes matching identical bytes
  rather than coupling the second to an unrelated member of the class. Pinned by a column-0 case.

- **The macOS candidate pipeline could abort a scan under `set -e`.** The candidate block now ends in
  an explicit `|| true`: its trailing `grep -v` exits non-zero whenever nothing survives the Windows
  exclusion, the common clean case, and this library is sourced by commit-time hooks whose shell
  options it does not control. Aborting there would fail open, the same failure mode the hoisting
  addresses.

## [0.18.4]

### Fixed

- **`block-hook-bypass`'s block message now states the scope the guard actually has (#1802).** The
  message said a write was prevented and that Write/Edit is the sanctioned path, with nothing about
  scope, so it read as "shell file writes are blocked". The guard is deliberately producer-scoped
  over a single command string, and the gap runs in both directions: an agent concludes shell file
  writes are unavailable and contorts around a restriction a script file does not have, while a
  human credits the guard with coverage it never claimed, the more expensive error where someone's
  threat model depends on the guard.

  Verified against the hook with fixture input: `printf 'x' > out.log` blocks, while `bash
  execute.sh`, whose script may write freely, is allowed, as reported. Two shapes the report did
  **not** name are allowed too, and they matter for the wording: `bash execute.sh >> run.log` and
  `sort data.txt > out.txt` are *direct redirects in the command string* and are allowed by the
  producer-scoped design, as is `cat a.txt b.txt > c.txt` (only the stdin-consuming `cat > f` form
  is a write workaround). So the report's suggested line, "direct redirects in this command only",
  would have overstated coverage in the other direction. The shipped note says instead that only
  this command string is inspected, known shell file-write forms plus recognized inline
  interpreter code (`python -c` IS scanned, so the blind spot claims only an invoked script file
  or a program's own opaque code), and that a redirect produced by another program is not seen.

  No hook logic changes. The behavior the note describes is now pinned by tests beside the
  message-content assertions, so the two move together.

- **The `README` residuals section names the same scope**, next to the existing quoted-span residual
  for this guard, so the guarantee is stated where consumers read the guard's limits rather than
  only at the moment of a block.

## [0.18.3]

### Fixed

- **Shared `hook-utils.sh`: the OS temp tree is no longer treated as project content (#1769).**
  `hook::read_file_path` scoped a file to the project by prefix-matching `CLAUDE_PROJECT_DIR`, so a
  session whose project directory is the user's home admitted everything under the OS temp root,
  including Claude Code's own per-session scratchpad, which lives there. Hooks that lint, rewrite, or
  autocorrect then ran on throwaway files that are not project content and carry no project config to
  opt out with; the reported case was `spelling` autocorrecting a shell variable in a scratch
  script and silently breaking it. The guard now rejects a file inside the OS temp tree when the
  project root is outside it. The exemption is deliberate and required: when the project root
  itself lives under temp, a `mktemp -d` fixture checkout, which is how this repository's own hook
  suites run, its files are still accepted. Temp roots come from `TMPDIR` / `TMP` / `TEMP` plus the
  POSIX defaults, canonicalized through the same pipeline the membership comparison already uses.
  Synced from `lib/hook-utils.sh`.

## [0.18.2]

### Fixed

- **A wrapper's options were parsed as git's globals, bypassing the commit guard.** The directory and
  locating-global helpers, `effective_dir`, `collect_locating_globals` and `explicit_git_dir`, were
  handed the whole pre-git argv slice, wrapper arguments included, and they cannot know which wrapper
  options take a value. In `env -u -C git …`, GNU env's `-u NAME` consumes `-C` as the variable to
  unset and `git` as the command, so git itself receives no `-C` and never changes directory; the
  0-based slice instead read the bare tokens `-C git` and resolved into `./git`. The guard then
  inspected one repository's aliases while git executed another's, a reported, reproducible bypass
  in which `env -u -C git -c alias.a='!git -C child p' a` returned 0 while real git committed via
  `child`'s `commit --allow-empty -m`.

  Those helpers now receive only the slice from the **resolved git token** to the subcommand. The two
  sites that rebuild the command line still start at index 0, deliberately, because they reconstruct
  the invocation rather than parse git's options.

  The regression cases were verified to **fail against the unfixed hook** and pass against the fix,
  and git's own `-C` is covered alongside them so the narrower slice cannot silently stop honoring a
  relocation git really performs.

- **A wrapper's chdir moved git but no longer moved the guard.** Excluding wrapper argv from
  git-global parsing must not discard a relocation the wrapper genuinely performs. GNU env documents
  `-C, --chdir=DIR` as "change working directory to DIR", so `env -C other git a` runs git in `other`
  and resolves `other`'s alias, while a slice beginning at the git token cannot see that operand at
  all and read the payload cwd's alias instead. `hook::git_resolve_index`, the only parser that can
  tell env's `-C` from `-u`'s operand, now reports the wrapper's chdir in
  `HOOK_GIT_RESOLVED_WRAPPER_DIRS`, and the guard composes it ahead of git's own globals.

  Five spellings are read, `-C DIR`, `-CDIR`, `--chdir DIR`, `--chdir=DIR`, and a clustered
  `-vC DIR`, because one unhandled spelling is the whole bypass again; a repeat within one `env` is
  last-wins against the invoking cwd, as env itself resolves it. `sudo`'s own `-D`/`--chdir` is read
  in its unclustered spellings. A `NAME=value` operand now ends option parsing as env's own grammar
  does, so `env FOO=1 -C dir git …`, which env refuses to run at all, no longer records a chdir
  that never happens.

  A sixth spelling is deliberately NOT covered: a chdir smuggled through `-S`/`--split-string`
  (`env -S '-C dir git …'`). That path already fails open on `main` for any command, because the
  resolver's post-splice restart re-enters outside env's option parsing, a distinct control-flow
  defect in shared code, tracked in #1814 rather than folded into this fix.

  The resolver half of this lands in the shared `lib/hook-utils.sh` and is synced to every carrying
  plugin; guardrails is the only plugin that consumes the new global.

## [0.18.1]

### Fixed

- **Shared `hook-utils.sh`: an in-project file spelled as a Windows 8.3 short name is no longer
  silently skipped (#1636).** `hook::physical_path` canonicalized with GNU realpath, which under
  Git Bash resolves symlinks but leaves 8.3 short names (`KYLESE~1`) unexpanded, so a short-form
  `file_path`, the shape Claude Code's own scratchpad paths take, failed the
  `CLAUDE_PROJECT_DIR` prefix comparison in `hook::read_file_path` and the advisory hooks that
  consume it (`stale-path-verify`, `skill-reference-verify`, `cli-flag-verify`) skipped the file
  silently: no verification, no notice, no telemetry. The lib now expands short names on
  Windows/MSYS hosts (new `hook::expand_8dot3`, via `cygpath -l`) before the comparison, and
  only when the expanded form actually differs. A legitimate long name containing `~` passes
  through untouched, and a genuinely out-of-project file is still skipped: that
  defense-in-depth scoping is deliberate and preserved. 8.3 generation is a per-volume property
  (`fsutil 8dot3name query`), so the defect was live only for checkouts on a volume that
  generates short names, and invisible to contributors whose checkouts sit on one that does
  not. Synced from `lib/hook-utils.sh`.

## [0.18.0]

### Fixed

- **A large but legitimate `Write` is no longer BLOCKED by the stdin read bound (#1563).**
  `hook::buffer_stdin` read the hook payload with `read -d ''`, which consumes a pipe one byte at a
  time (~32 KB/s on Git Bash), so the `stdin_read_timeout` bound was really a **~64 KB throughput
  ceiling** rather than the stall detector it was written to be. Past that ceiling the read returned
  a truncated payload and returned rc 2, and all seven blocking guards here, `hardcoded-path-check`,
  `secret-pattern-detection`, `block-no-verify`, `block-dangerous-git`, `block-hook-bypass`,
  `block-noncanonical-commit` and `block-convention-violation`, mapped that to `exit 2`, blocking a
  write whose content was never even scanned. Observed in the field as a full-file write of an
  844-line document being blocked repeatedly, forcing the author to write it in five chunks;
  reproduced here end-to-end with a benign 100 KB payload.
  The read is now chunked (`read -N`), which bash satisfies with block reads, and the bound became a
  true **idle** bound: `read -t` is a deadline for the whole requested read rather than an inactivity
  timer, so a timed-out read that nevertheless returned bytes is now treated as progress: its
  partial chunk is kept and the read continues. Only the absence of bytes for a whole
  `stdin_read_timeout` is a stall, and that still fails closed with rc 2 exactly as before. The bound
  is read in four slices, because `read -t` reports only that its window expired and never when
  inside it the last byte arrived. Armed as one window, a stall would be declared anywhere between
  one and *two* bounds after the pipe went quiet. Slicing caps that overshoot at a quarter-bound;
  that residual quarter is the limit of the approximation and always errs toward waiting. Slicing
  needs fractional `read -t`, so on a shell without it (Bash 3.2, the macOS system shell) the bound
  is read as one window and the one-to-two-bound overshoot remains, documented as such rather than
  claimed away. Reading on
  stops once the buffer already parses as whole JSON, so the Win32 late-EOF case (payload complete,
  pipe simply never closed) settles at the payload rather than at the bound. Measured: 50 KB drops
  from ~2100 ms to ~20 ms, 200 KB from ~6800 ms to ~85 ms.
  `read -N` is Bash 4.1+, and these hooks support Bash 3.2+ (macOS system bash), so the pre-4.1 path
  falls back to the delimiter read inside the same re-arming loop, the same guard and rationale as
  `context-usage`'s `statusline-tee.sh`.
  **The fail-closed posture is unchanged.** A stalled pipe still yields rc 2 (regression test in
  `lib/hook-utils.test.sh`), a payload containing a violation is still blocked, and a violation
  sitting at the very end of a 200 KB payload is now *caught* rather than swept up in a
  content-blind block. Synced from `lib/hook-utils.sh`.

### Added

- **`stdin_read_timeout` userConfig option.** This plugin's hooks already read
  `CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT` through the shared library but never declared the option,
  so consumers had no supported way to set it, while `actionlint` and `claude-ops` both declare it.
  Declaring it exposes the same knob here. The effective default when a consumer sets nothing remains
  the shell-level `:-2` fallback inside `hook-utils.sh`. A configured value the running shell's
  `read -t` will not accept, including a fractional value on a Bash release that has no fractional
  timeouts, falls back to that default instead of failing every read, and `0` is rejected outright
  because it would make `read` return without consuming anything. Acceptance is settled by probing
  the running shell rather than a Bash version table.

## [0.17.3]

### Changed

- **Test scaffolding: migrated `mktemp -p` temp file/dir creation to the portable `mktemp "$DIR/template"` form.** BSD/macOS `mktemp` has no `-p` flag; the directory now rides in the positional TEMPLATE argument instead, which both GNU and BSD `mktemp` accept identically. Test-only, with no hook behavior change. Part of #1527 (`block-dangerous-git.test.sh`, `block-hook-bypass.test.sh`, `block-no-verify.test.sh`, `cli-flag-verify.test.sh`, `flag-commit-pr-skill-bypass.test.sh`, `guardrails-test-helpers.sh`, `hardcoded-path-check.test.sh`, `secret-pattern-detection.test.sh`, `skill-reference-verify.test.sh`, `stale-path-verify.test.sh`, `workflow-resilience-check.test.sh`).

## [0.17.2]

### Fixed

- **`stale-path-verify`: partial-`Edit` reconstruction adjudicated citations on
  lines the edit never touched**, violating the diff-scope contract the hook
  states it holds. The anchor match is `grep -F`, a substring match, so when the
  whole `new_string` is a bare fragment the line anchor collapses onto the token
  anchor it was introduced to replace: an `Edit` whose hunk is `docs` recovered
  every line containing `docs` and reported a pre-existing stale citation among
  them.

  Reconstruction says it mirrors `skill-reference-verify`, and that sibling
  already carries the gate this guard omitted: an anchor is used only when it
  **occurs exactly once** in the file. Occurrences, not matching lines: two
  occurrences on one physical line are a single `grep` hit, and a line-uniqueness
  gate would adjudicate a citation sharing that line. Occurrences are counted by
  walking start offsets with awk's `index()`, not with `grep -o`, because
  `grep -o` emits only non-overlapping matches: an anchor of `docs/docs` against
  `docs/docs/docs` starts at two offsets whose spans overlap, so `grep -o`
  reports one and a self-overlapping anchor would pass the uniqueness gate it
  should fail, recreating the very advisory the gate was added to prevent. The
  anchor reaches awk through the environment rather than `-v`, since `-v`
  processes escape sequences in the value and would silently transform an anchor
  containing a backslash. Per the
  [tools reference](https://code.claude.com/docs/en/tools-reference) an `Edit`'s
  `old_string` "must appear exactly once", so a unique anchor pins the edit to
  the line carrying it; a non-unique anchor cannot say which occurrence the edit
  landed on and is dropped rather than guessed at. `replace_all: true` is read as
  the one shape where repetition is the edit's own footprint rather than an
  ambiguity, so uniqueness is not required there.

  Partially addresses
  [#1455](https://github.com/melodic-software/claude-code-plugins/issues/1455),
  specifically its Face B (over-recovery at or above the four-character token floor). Face A,
  the floor itself swallowing a sub-four-character replacement such as `js` →
  `md`, is untouched and remains open.

  **This narrows what the guard reports.** Dropping an ambiguous anchor can cost
  a true positive when an edit lands in text that repeats verbatim elsewhere in
  the file, so 0.17.0's measured firing envelope (0.20% of tracked markdown at
  50% precision) no longer describes the guard exactly. For a detect-then-judge
  advisory that is the right side of the trade: it is degraded far worse by
  being wrong when it speaks than by staying quiet.
- **`stale-path-verify`: an unstaged deletion was silently exempted.** The
  sparse-checkout exemption tested `git ls-files --error-unmatch`, which reports
  an index entry for an ordinary unstaged deletion exactly as it does for a
  skip-worktree entry, so it cannot tell the two apart. A genuine uncommitted
  removal, which is the working-tree disappearance this guard exists to
  adjudicate, was therefore skipped. The test is now the skip-worktree bit
  itself: `ls-files -v` tags a sparse entry `S`, or lowercase `s` when the
  assume-unchanged bit is also set, since `-v` marks assume-unchanged by
  lowercasing the letter. It tags an unstaged deletion `H`, and an assume-unchanged
  entry `h`. Only the skip-worktree letter, in either case, is exempted:
  assume-unchanged promises a path is unmodified on disk, not absent from it, so
  a deleted one is the same genuine disappearance as any other unstaged deletion.

Both were raised in review on
[#1432](https://github.com/melodic-software/claude-code-plugins/pull/1432) and
merged before they were resolved. Four behavioral cases pin them, verified red
against the 0.17.1 guard (`PASS=79 FAIL=4`) and green after; a fifth pins the
combined skip-worktree + assume-unchanged tag, and a sixth pins the
self-overlapping anchor described above, red against the `grep -o` counter
(`PASS=86 FAIL=1`), green against the `index()` one. The suite reports
`PASS=87 FAIL=0` at this snapshot.

## [0.17.1]

### Fixed

- **Git-alias CHAINS no longer bypass the git guards (`block-dangerous-git`,
  `block-noncanonical-commit`).** Both guards re-expand an inline/persisted git
  alias to re-check the real subcommand, but two coupled defects in that
  re-expansion let a dangerous op or a non-canonical commit reached through a
  SECOND alias hop slip past (verified rc=0 → fail open):
  - **The nested re-parse dropped the command-line globals.** The splice fed the
    recursive check words `0..gi` (wrappers + `git`) plus the expansion, dropping
    everything between `git` and the subcommand, that is, the `-c` / `--config` /
    `--config-env` options. So the nested hop saw empty config: no second-hop
    alias definition and no `--config-env` shape to refuse. The splice now spans
    `0..sub_idx`, carrying every command-line global into each hop, so the
    already-value-blind `--config-env` shape refusal and the plain/`.command`
    max-danger union fire at every depth (closes the `--config-env`-second-hop
    manifestation and its `.command`-spelled variant by construction).
  - **Re-expansion was capped at one level** on the false premise that git does
    not chain aliases (it does: an expansion whose first word is itself an alias
    is expanded again). The one-level cap is replaced by a save/restore seen-set
    of resolved subcommand names: recursion follows the chain to the real op, and
    a repeat is git's own alias-loop stop (nothing runs, so it is allow-safe), with
    termination guaranteed by the finite set of distinct alias keys. Covers plain
    inline chains, `--config-env` hops, the `alias.<sub>.command` spelling, and
    the commit guard's persisted-config alias chain.
  - **A `!` shell-alias body no longer inherits the outer chain's alias-loop
    state** (review finding on the fix above). git's alias-loop guard is
    in-process only: a `!` alias spawns a NEW git process whose loop guard
    starts empty, so a body that re-invokes a name from the outer chain
    (`git -c alias.a='!git -c alias.a="reset --hard" a' a`) is re-expanded
    there, not stopped. Every `!` reparse now runs under an emptied seen-set
    (restored afterwards). Termination: inline definitions reachable from a
    reparse are strict substrings of the parent segment's text, and the commit
    guard's persisted-config `!` hops, whose bodies never shrink, are bounded
    by a second save/restore seen-set of persisted name/expansion pairs, where
    a repeat models real git's endless fork of a self-referential persisted
    shell alias (`a = !git a`): nothing ever runs, so skipping is allow-safe.
  - **Chain traversal is now proportional to the chain's LENGTH, not exponential
    in it** (review finding on the fix above). Because each hop re-checks BOTH
    alias spellings independently, following the chain to the real op branched 2x
    per hop: a *benign* 10-hop, 402-character command cost 5.4s in
    `block-dangerous-git`, and an 8-hop, 356-character one cost 14.6s in
    `block-noncanonical-commit` (every leaf forked a `git config`), and a hook
    that stalls stops guarding. Two bounds, both guard-local:
    - **Equivalent analysis states collapse.** A verdict is a pure function of
      (alias seen-set, argv); every other input is invocation-constant, and a
      block is a process-wide `exit 2`, so a state reached a second time while
      the process still runs provably did not block and cannot decide otherwise
      now. Skipping the repeat is exact, not a coverage trade, and it is what
      collapses the common shape, where both spellings of a hop expand to the
      same thing, to one path per hop. Persisted-alias lookups are cached per
      (directory, subcommand) for the same reason, removing the per-leaf fork.
    - **A total re-expansion budget, fail-CLOSED.** Collapsing cannot bound a
      chain whose two spellings DIFFER, because each path carries its own
      trailing text forward and no two states are equal. The ceiling counts
      ANALYSES, not seconds, because a wall clock is host- and command-length-dependent,
      and it is calibrated against the linear walk the guards already accept: a
      memoized traversal spends one analysis per hop, so a branching walk is
      capped at the same order as a long non-branching chain (in
      `block-dangerous-git`, at strictly less than the ~430-hop chain its 16 KB
      command ceiling admits). It sits far above real usage; every legitimate
      command measured spends single digits. Exhausting it blocks: the guard
      could not finish deciding, so it must not allow.
  - **A persisted `!` alias chain that DESCENDS through nested repositories is no
    longer mistaken for a self-cycle** (`block-noncanonical-commit`; review
    finding on the fix above). One alias text can mean a different hop in every
    repository it appears in: with `alias.a = !git -C child a` in a repository
    *and* in its child, plus `alias.a = commit --allow-empty -m bypass` in the
    grandchild, real git descends twice and creates the non-canonical commit,
    but the cycle key was the name and expansion only, so the second hop read as
    a repeat, the walk stopped, and the guard returned 0 (verified fail-open).
    The effective repository is now part of that key, and it is COMPOSED across
    each `!` reparse rather than restarting from the payload cwd, because a `!`
    body runs as a new git invocation from the repository the outer one
    resolved, so a relative `-C` inside it stacks. Termination is unchanged where it came
    from the set: a body with no `-C` leaves the directory alone, so
    `a = !git a` and mutually referential pairs still stop on the first repeat.
    A body naming the directory it is already in (`-C .`) would otherwise mint a
    fresh key per hop and walk instead of stopping (measured 34.6s); it now
    collapses to a repeat (0.8s) via the identity described in the next bullet,
    which is also what supplies the `!` body's base, so a body invoked from a
    SUBDIRECTORY composes from the outer repository's top level, as git does.
    `block-dangerous-git` is not affected: it resolves inline aliases only, with
    no persisted lookup and no shell-alias seen-set.
  - **The guard no longer MODELS git's path semantics; it asks git**
    (`block-noncanonical-commit`; two review findings on the fix above, one root
    cause). Modeling resolution in shell text produced a bypass every time it was
    attempted, in both directions:
    - **Lexical `x/..` cancellation is wrong when `x` is a symlink.** With
      `base/link -> target/child`, `git -C link/.. …` enters `target` on a POSIX
      host, but textual cancellation reduced the lookup to `base`, so a
      `commit -m` alias in `target` went unseen.
    - **Resolving physically instead would be just as wrong, with the opposite
      bias.** Verified on git 2.54.0.windows.1: `cd -P link/..` reports the link
      target's parent while `git -C link/..` reports "not a git repository",
      because Win32 normalizes `..` textually. A shell resolver would send the
      guard to a repository git never enters.
    - **A `!` body starts at the outer repository's TOP LEVEL**, not where the
      outer command ran. Invoked from `<repo>/sub` with `alias.a = !git -C child
      a`, git reaches `<repo>/child`; carrying the subdirectory forward made the
      guard probe `<repo>/sub/child` and miss a nested repository's `commit -m`.

    The lexical normalizer is deleted rather than patched. Composed `-C` paths are
    now handed to git verbatim, and one primitive,
    `git -C <dir> rev-parse --show-toplevel --show-prefix`, supplies both the `!`
    body's launch directory and the canonical repository identity in the
    shell-alias cycle key, so the guard tracks git's behavior on every platform by
    construction. Where git chdirs the body (a nonempty prefix, or pure discovery)
    identity canonicalizes for free: `-C .`, `link/..`, a subdirectory, and every
    other spelling of one repository collapse to a single key, which is what stops
    a self-rewriting `-C` chain. Resolution failure **falls back to the literal
    composed directory** (best-available, not a gate), scoped to the alias walk
    only, so an ordinary `git commit -F -` resolves nothing and forks nothing
    (measured: 0 git subprocesses; the `-C .` chain stops after 4, not the 128
    traversal budget; a 20-hop inline chain still forks 0).

  - **A `!` shell-alias body under explicit locating globals launches where the
    CALLER stands, not at the work-tree top level** (`block-noncanonical-commit`;
    review finding on the fix above). git chdirs a `!` body to the top level only
    when it can compute a prefix, which is when the caller's directory sits INSIDE the
    effective work tree, which repository discovery always satisfies. An explicit
    `--git-dir`/`--work-tree` whose work tree does not contain the caller skips
    that chdir: verified on git 2.54.0.windows.1 (reported by review on 2.43.0),
    from `<out>`, `git --git-dir <g> --work-tree <w> -c alias.a='!git -C child p'
    a` runs `<out>/child`'s persisted `p`, while the same invocation from
    `<w>/sub` runs from `<w>`. Collapsing to the top level UNCONDITIONALLY probed
    the benign `<w>/child` and allowed while real git ran `<out>/child`'s
    `commit -m` (verified fail-open), and its mirror false-blocked a canonical
    commit. The launch directory is now read from git's own answer: nonempty
    `--show-prefix` (or a probe with no locating globals, i.e. pure discovery)
    returns the top level, an empty prefix under explicit globals returns the
    caller's composed directory. The inside-the-work-tree branch is unchanged, so
    a subdirectory caller still resolves from the top level, as git does.

  - **The launch-directory probe is boundary- and newline-safe** (two review
    findings on the fix above). Both were fail-open holes in the launch-directory
    lookup itself:
    - **The launch-directory CACHE key encoded each argv word `%q`, not `$*`.**
      Joining the replayed locating globals with `$*` flattened argv boundaries,
      so `--git-dir 'X --work-tree' --namespace Z` and `--git-dir X --work-tree
      '--namespace Z'`, which git interprets as different repositories, produced
      one key. In a payload with two git segments, the first poisoned the shared
      cache for the second, handing it the first segment's directory while git
      launched the second elsewhere and ran the caller's non-canonical alias.
      Keying each word `%q`-encoded makes the key injective on the argv, so no two
      distinct argvs collide.
    - **The toplevel and prefix are read in SEPARATE `rev-parse` calls.** One
      combined `--show-toplevel --show-prefix` call split on the first newline; a
      repository path containing an INTERIOR newline truncated the toplevel and
      misread the remainder as a prefix, switching the walk to the wrong directory.
      Two calls put each field in its own capture, so an interior newline can no
      longer be read as the boundary into the next field. The prefix call is
      skipped when the toplevel is empty, so the common allow path pays no extra
      fork.
    - **Each field is captured byte-exact through a sentinel** (a third review
      finding, on the two-call fix above). `$(…)` strips EVERY trailing newline,
      but a top-level path may itself END in one (POSIX permits any byte but NUL
      and `/`), so the strip returned a different sibling directory, the same
      fail-open, now at the tail rather than the interior. A sentinel byte printed
      after git's output absorbs the strip; git's terminator is then removed
      explicitly. git ends these two `rev-parse` forms with a BARE LF, not a CRLF,
      even on Windows (verified on git 2.54.0.windows.1 via `od -c`), so exactly
      one trailing `\n` is peeled and nothing else. A `tr -d '\r'`/`%$'\r'` peel
      would corrupt a path that legitimately ends in `\r`, the identical hole one
      byte over. Interior and trailing newlines (and a trailing `\r`) now survive
      in both fields. The framing is unit-verified against every newline position
      (interior, single- and double-trailing, CRLF terminator); an end-to-end
      fixture is impractical because reaching a newline top level requires either a
      literal newline in the parsed command or a newline-ending payload `cwd`, and
      the latter is stripped one layer earlier, a SEPARATE, pre-existing entry
      point shared with `main`, tracked as
      [#1536](https://github.com/melodic-software/claude-code-plugins/issues/1536)
      rather than absorbed here.

    The invocation's LOCATING globals are replayed onto that probe, not just its
    `-C`. `--git-dir` and `--work-tree` locate a repository as surely as `-C` does
    (git's own usage lists both as globals before `<command>`), and asking without
    them answered "no work tree" for a perfectly locatable one, so
    `git --git-dir=<r>/.git --work-tree=<r> -c alias.a='!git commit -F -' a` run
    outside a tree had a **valid canonical commit refused**. The replay keeps the
    ask-git property intact: `git --git-dir=X --work-tree=Y rev-parse
    --show-toplevel` is still git's answer, not a reconstruction of one. Its `-m`
    twin is pinned too, so the replay did not simply switch the fail-closed branch
    off.

    `.` and `..` both need special handling only if the guard resolves paths
    itself, and it no longer does. Every `.` spelling (`.`, `./././.`) resolves to
    one identity, so a self-rewriting chain stops on the cycle key without a
    `.`-cancelling pass. `..` is left to git as well rather than refused outright:
    refusing every `..` path would be cheap and fork-free, but it false-blocks a
    legitimate `git -C sub/.. commit -F -`, which is now a regression case
    alongside its `commit -m` twin. Asking git separates the two, blanket refusal
    cannot.

    Words after the subcommand are no longer read as repository globals. They are
    that subcommand's own arguments, or, for an alias, text git APPENDS to the
    expansion, so a trailing `-C` is not a global:
    `git -c alias.a='!git b #' a -C <other-repo>` resolved to `<other-repo>` and
    missed a `commit -m` reached in the CURRENT one, because git starts the body at
    the current repository's top level and the `#` discards the appended words.
    Directory resolution now sees only the invocation prefix, which also stops
    `git commit -C HEAD` (`--reuse-message`) reading as a directory named `HEAD`.

    **Standing limitation, unchanged and still open:** the guard does not evaluate
    shell relocation, so a `!` body that moves the process (`!cd child && git …`)
    is analyzed against the invoking repository rather than the destination. Real
    git resolves the destination's aliases, so an alias defined only there is not
    seen. Modeling this means evaluating arbitrary shell word expansion, which
    this guard deliberately does not do; asking git cannot help either, because
    git is never told about the `cd`. Tracked in
    [#1486](https://github.com/melodic-software/claude-code-plugins/issues/1486),
    with a reverted working attempt and the four findings that landed against it as
    a map of what a real fix must handle.

    Identity is a **best-available answer, not a gate**: when git cannot resolve a
    work tree the walk continues with the literal composed directory, which is the
    behavior this guard already had. An interim revision failed CLOSED there and was
    dropped, because it never earned its place: its own justification was that a
    commit could not have succeeded there anyway (so it protected against nothing),
    while it produced three separate false positives, each refusing a VALID
    canonical commit reached through a repository the OUTER probe could not see:
    `--git-dir`/`--work-tree` on the invocation, then `-C` inside the body. The class
    it was added for is open either way, since the persisted-alias lookup still drops the
    locating globals, here and on `main` alike
    ([#1501](https://github.com/melodic-software/claude-code-plugins/issues/1501)).
    Deferring resolution to the nested invocation is the real fix and is tracked as
    its own design question
    ([#1500](https://github.com/melodic-software/claude-code-plugins/issues/1500))
    rather than bolted on at this depth.

  Guard-local change only (no `hook-utils.sh` change, no cross-plugin sync).
  Test matrices extended in both guards with two- and three-hop chains, the
  `--config-env` and `.command` second-hop variants, a persisted-config alias
  chain (fixture repo), the shell-alias outer-chain re-invocation (blocked) with
  its canonical/undefined twins (allowed), a persisted chain crossing a `!` hop
  (blocked / `-F -` allowed), 20-hop dual-spelling chains under a hard wall-clock
  ceiling (safe terminal allowed, dangerous terminal still blocked, so the collapse
  costs no coverage), a 60-hop single-spelling chain (allowed: the budget bounds
  branching, not depth), a divergent-spelling chain (blocked on the budget), a
  three-level nested-repository fixture whose grandchild `commit -m` must block
  (with its canonical twin allowed), a `-C .` self-reference that must collapse to
  a cycle (with a twin proving a real `commit -m` behind a `-C .` hop still
  blocks), a `!` body invoked from a SUBDIRECTORY that must resolve from the outer
  repository's top level (canonical twin allowed), a `!` body under explicit
  `--git-dir`/`--work-tree` whose caller sits OUTSIDE the work tree that must
  launch in the caller's own child repository (bypass + false-block twins), with
  the inside-work-tree pair proving the top-level branch is unchanged, a
  symlinked-parent `-C link/..`
  fixture gated on the platform actually resolving through the symlink (asserted on
  POSIX, skipped loudly on Windows, where git is itself textual), `-C ./././.`
  collapsing to a cycle without a `.`-cancelling pass, `-C sub/..` reaching a
  `commit -m` (blocked) beside its canonical twin (allowed, which is why `..` is
  not refused outright), and benign controls (safe multi-hop chain allowed; alias cycle, self-
  and mutually referential persisted shell aliases terminate and allow without
  hanging). Closes #964.

## [0.17.0]

### Added

- `stale-path-verify`, a twelfth guard, advisory on `PostToolUse` `Write|Edit`
  of markdown. It flags a repo-relative path cited in an inline code span that
  this repository's own history shows was **deleted** and that is gone from the
  working tree.

  This ships the rescope of the `asserted-path-verify` guard withdrawn at
  0.16.0 (see that release's *Not shipped*), resolving
  [#1314](https://github.com/melodic-software/claude-code-plugins/issues/1314).
  The withdrawn guard tested **absence** behind a first-segment gate, inferring
  that a path was a claim about this tree because its leading directory existed
  here. That inference is invalid: `docs/`, `scripts/`, `lib/` and `.claude/`
  are conventional names shared by every repo that uses them, so the gate
  selected for path *shape* rather than repo *ownership*. Swept across all 975
  tracked markdown files it fired on 23.7% of them at **zero** precision.

  The gate is now **provenance**: the exact repo-relative path must appear in
  `git log HEAD --no-renames --diff-filter=D --name-only`. Absence proves
  nothing on its own: it becomes evidence only against a baseline of presence,
  and history is the only thing that can establish one.
  - `--no-renames` is mandatory. Under git's default rename detection a moved
    file is recorded as `R` and `--name-only` prints only the *new* path, so the
    stale path never enters the set and the guard silently drops to zero
    findings. A behavioral test case pins it.
  - `HEAD`, not `--all`: a path that only ever existed on an abandoned branch is
    not a stale mainline citation.
  - The history walk is built lazily, only after a cited path has already failed
    the working-tree existence test, so the overwhelmingly common quiet path
    never pays for it.
  - A shallow clone truncates that history, which would leave the guard inert
    while appearing healthy, so it emits a visible prerequisite notice naming
    `git fetch --unshallow` instead.
  - The walk's exit status is checked before anything is populated. A clone that
    is not shallow can still fail mid-walk, a partial clone offline or a damaged
    object store, emitting the deletions it already resolved and then exiting
    nonzero. Read through a pipe that status is invisible, and a truncated set
    is indistinguishable from a complete one: the guard would adjudicate against
    a fraction of history while looking healthy. A failed walk takes the same
    announced degradation as a shallow clone, and a behavioral test case pins it
    against a fixture whose walk emits one deletion and then fails
    (review-caught).
- An `Edit` that replaces a bare substring **inside** an existing code span is
  reconstructed from disk, mirroring `skill-reference-verify`. The surrounding
  backticks are pre-existing and never enter `new_string`, so the hunk holds no
  complete span to scan and a newly-stale citation would otherwise be missed
  entirely. Only the lines the hunk's own text occurs in are read back, and only
  candidates containing one of the hunk's 4+ character word tokens are
  adjudicated. Both filters are needed to hold diff-scope: a word token alone is
  short enough to occur in lines the edit never touched, since a bare `docs` in
  unrelated prose matches every citation under `docs/`, so an untouched stale
  citation elsewhere in the file would fire. Every line of `new_string` is on
  disk verbatim by `PostToolUse` time, so anchoring on the line can only ever
  select a subset of what the token would, and the edited line is always in it.
- The existence gate reads **present**, not reachable. `-e` alone reports false
  for two paths that are deliberately there: a dangling symlink, where the link
  exists and only its target does not, and a path tracked at `HEAD` but left
  unmaterialized by a sparse checkout. Both would otherwise clear the provenance
  gate and be reported stale, so the gate also accepts `-L` and, for a candidate
  that has already satisfied provenance, consults index membership.
- Markdown **link destinations are out of scope**; only inline code spans are
  scanned. On-disk link integrity belongs to the repo's offline link checker,
  and under the provenance oracle no link-kind candidate contributed a finding.
  Dropping them removes the document-directory base, `../` canonicalization,
  percent-decoding and lexical normalization, a large share of the withdrawn
  guard's complexity, none of it earning signal.
- `CHANGELOG.md` writes are excluded, mirroring `skill-reference-verify`: an
  append-only historical record documents exactly the removed paths this oracle
  selects for.
- A finding names the surviving file when exactly one tracked path now carries
  the cited basename. Basename matching is far too weak to trigger on, since `README.md`
  and `SKILL.md` match hundreds of paths, but once history has established the
  path was removed, a unique match is very likely where it went.

### Changed

- The guard is declared **detect-then-judge**, not deterministic. Its oracle is
  mechanical, but the conclusion is not: a doc may cite a removed path
  deliberately, as a deletion or completion record, and that citation is correct
  exactly as written.
- This is a **charter change, not a tightening**. The withdrawn guard claimed to
  catch hallucinated paths; a provenance gate structurally cannot. An invented
  path was never in the repository, so it never enters the deleted-path set and
  the guard stays silent by construction. Separating "asserted about *this* tree"
  from "documented about a *consumer's* tree" needs a signal a repo-root oracle
  does not have, since both are absent locally and conventionally shaped, so that
  class is deliberately deferred until one exists.
- README guard counts and the per-hook kill-switch table are re-measured against
  the wired hook set rather than carried forward: the prose said "eleven safety
  guards" and "four advisory guards", and the kill-switch table omitted
  `block-convention-violation` and `skill-reference-verify` while both were
  wired and toggleable.
- The guard is registered as a hook-telemetry producer:
  `docs/conventions/hook-telemetry/data/stale-path-verify.schema.json` publishes
  its `data` payload and the convention's implementer table carries the row.
  Under the convention's discovery contract a sink treats a hook with no
  matching schema as unknown and ignores its `data`, so an unpublished producer
  emits telemetry nothing can consume (review-caught).
- The two degradation branches emit telemetry `status: skipped` rather than
  `ok`. They run precisely when the deleted-path oracle was unavailable, so
  reporting `ok` made a sink read an un-run check as a healthy one, the same
  looks-healthy-while-inert failure the visible prerequisite notice exists to
  prevent, reintroduced on the observability surface. A behavioral case pins the
  shallow-clone branch's status (review-caught).

## [0.16.3]

### Fixed

- **Shared `hook-utils.sh`: a bare or trailing unquoted `NAME=value` Bash
  command no longer leaks the assignment value into the privacy-safe
  telemetry/audit subject.** `hook::extract_bash_subject` stripped a leading
  `VAR=value` prefix only when a following command word consumed it, so a
  command whose LAST token was an unquoted assignment (e.g. `TOKEN=ghp_…`)
  survived to the subject and emitted `Bash:TOKEN=ghp_…` into
  `hook-events.jsonl` and any wired `HOOK_TELEMETRY_SINK`. A resolved token
  still shaped like a shell assignment now bails to the bare `Bash` subject,
  matching the existing quoted-value bail (`VAR=x cmd` still reduces to
  `Bash:cmd`). Synced from `lib/hook-utils.sh`; the subject is
  telemetry/audit-only, so no guard or formatter block/allow behavior changes.

## [0.16.2]

### Fixed

- **`skill-reference-verify`'s partial-Edit reconstruction now anchors on the hunk's own text, and
  only where that text occurs exactly once, instead of on its word tokens (#1453).** The guard's
  header comment claimed the token filter held the diff-scope contract, so that a pre-existing
  unrelated reference sharing a recovered line never fires, but a 4+ character word token is short enough to
  occur where the edit never landed: a hunk of unrelated prose containing `legacy` grepped back every
  `*-legacy` reference in the file, including an untouched broken one, which then passed the
  substring gate and fired from an edit that never touched it. Anchors are now the hunk's own lines,
  each on disk verbatim by `PostToolUse` time, and an anchor is used only when it **occurs exactly
  once**; anything repeated cannot say which copy the edit landed on and is dropped rather than
  unioned. Occurrences, not matching lines: two copies on one physical line are a single `grep` hit,
  so inserting `legacy` into a line that already carried an untouched `` `/alpha:ghost-legacy` ``
  would otherwise still fire. The token filter survives as a second gate on what the locator returns,
  never as the locator. `replace_all` is read from the payload and exempted: there every occurrence
  is a site this call edited, so requiring uniqueness would silence the guard on a genuine multi-site
  break. Costs, stated rather than papered over: an edit landing in text that repeats verbatim
  elsewhere goes unreported, and under `replace_all` a line that independently read the same is kept
  even though the edit never touched it. Both are the right side of the trade for a detect-then-judge
  guard, degraded far worse by speaking wrongly than by staying quiet, and reconstruction stays a
  best effort rather than a proof. Four regression tests cover the shared-token, bare-token,
  same-line-double-occurrence, and `replace_all` shapes; the existing partial-replacement
  true-positive cases keep passing, with the composite (complete-reference-plus-bare-word) case
  reshaped onto a realistic multi-line hunk since a single Edit's `new_string` cannot land in two
  disjoint places on disk. `stale-path-verify` and `cli-flag-verify` carry the same reconstruction
  shape and are not fixed here; the guard-wide false-positive class they belong to is tracked on
  `#547`, and `#1432` (`65b4f67c`) is the sibling fix this ports from.

## [0.16.1]

### Fixed

- **Headless reconfigure recipe now preserves install scope (#1406).** The `claude plugin
  uninstall` → `claude plugin install ... --config` recipe in `skills/setup/SKILL.md` defaulted
  both halves to `-s user`. When this plugin is installed at `project` or `local` scope, that
  silently uninstalled a separate user-scope record while the effective project/local install kept
  loading, and the reinstall landed at a scope that does not load. Both commands now carry
  `-s <scope>`, sourced from what `claude plugin list` reports for this plugin, the same fix
  already applied to `session-flow` and `rate-limits` in #1393.
  The recipe also now requires the reinstall to re-supply **every** key whose value should
  stay non-default, not only the key being changed: uninstalling drops the stored
  `pluginConfigs` entry, so an omitted key silently falls back to its manifest default.
  Record the current values before uninstalling.

## [0.16.0]

### Added

- `block-dangerous-git` distinguishes the `--force-with-lease` forms instead of
  treating them all as safe, under a new `push-lease-unsafe` form token. A lease
  passes only when its expectation is one git cannot re-resolve to something
  newer while the push runs; everything else is blocked, in the two kinds
  [git-push(1)](https://git-scm.com/docs/git-push) itself treats differently.
  - **No expected value.** Bare `--force-with-lease` and
    `--force-with-lease=<refname>` lease against the remote-tracking ref, which
    git warns "interacts very badly with anything that implicitly runs
    `git fetch`" and is "trivially defeated if some background process is
    updating refs in the background". Blocked unless `--force-if-includes`
    (git 2.30+) is present, which git documents as the mitigation for exactly
    these forms.
  - **A movable `--force-with-lease=<refname>:<expect>`:** `origin/main`,
    `HEAD`, a tag, an *abbreviated* object id (per
    [gitrevisions](https://git-scm.com/docs/gitrevisions), git resolves a short
    hex word as a ref before trying it as an object-id prefix, so a tag named
    `dead` beats the object whose id starts `dead`), or hex of the wrong width
    for the repository's hash format. Blocked unconditionally: git declares
    `--force-if-includes` a "no-op" alongside an explicit `:<expect>`, so
    nothing mitigates this form.

  What passes: `<expect>` an object id of **the pushed repository's own hash
  width** (40 hex under SHA-1, 64 under SHA-256, read once from
  `git rev-parse --show-object-format`; undeterminable fails closed), or the
  empty string, which asserts the ref must not exist. The other width is not
  accepted: git ignores a ref whose name is full-width hex for its own format,
  but a 64-hex name in a SHA-1 repository, or a 40-hex one under SHA-256, is
  an ordinary ref git resolves at push time, so it moves like any other name.
  git's repository-locating globals (`-C`, `--git-dir`, `--work-tree`,
  `--namespace`) are replayed onto that probe, so `git -C <sha256-repo> push`
  from a SHA-1 directory is judged by the target. git scopes
  a pin to its own ref, so a bare fallback alongside a pinned entry still governs
  every other ref being updated. Where one ref carries several lease entries git
  consults the first and ignores the rest, and the guard follows that same
  first-match rule rather than latching on any later spelling. A trailing
  `--no-force-with-lease` cancels every previous lease. Unique-prefix
  abbreviations (`--force-w`, `--force-i`) are handled; a push dry-run still
  disarms the check, and after `--` the words are operands rather than flags.

## [0.15.1]

### Fixed

- **PreToolUse blocking guards were declared with `timeout: 10`/`15`, 40-60x below the platform's
  own documented `command`-hook default of 600s for `PreToolUse` (only `UserPromptSubmit` (30) and
  `MessageDisplay` (10) lower it; `PreToolUse` does not, per <https://code.claude.com/docs/en/hooks>,
  fetched 2026-07-25), causing the harness to kill them before completion under real machine load
  and let the guarded tool call proceed with no `permissionDecision` from that guard.** Measured at
  86.1% of PreToolUse runs killed at the declared timeout across 3,923 runs on one machine
  (melodic-software/claude-code-plugins#1345). Confirmed against this session's own local
  `~/.claude/projects/*/*.jsonl` transcript: a `hook_cancelled` attachment for
  `block-convention-violation.sh` (`timedOut: true`, `durationMs: 10184` against `timeoutMs: 10000`)
  was immediately followed by the guarded Bash tool call executing and returning a real result. The
  guard's verdict was silently lost, not merely slow. Standalone timing of all seven affected guards
  in this repo (no concurrent hook load) completed in well under 1.5s each, and the source contains no
  network calls or unbounded loops, confirming the guards are not inherently slow; the declared
  timeout was simply provisioned far below what the platform allows and below what real (contended)
  runs need. `timeout` raised from 10/15 to **60** (10-40x more headroom over the every real duration
  sample this investigation captured, while staying well short of the 600s platform default so a
  genuinely hung process is still bounded) for the seven **blocking** PreToolUse guards:
  `secret-pattern-detection`, `hardcoded-path-check`, `block-no-verify`, `block-dangerous-git`,
  `block-hook-bypass`, `block-noncanonical-commit`, `block-convention-violation`. The two **advisory**
  PreToolUse hooks (`flag-commit-pr-skill-bypass`, `workflow-resilience-check`, which never block
  regardless of outcome) and the PostToolUse hooks are unchanged: a missed advisory notice is not the
  fail-open security defect this fix addresses. This mitigation narrows the timeout-driven fail-open
  window; it does not remove it. A harness-killed hook process cannot itself report a decision, and
  what should happen to the guarded tool call when a *blocking* guard is killed (deny by default vs.
  today's silent fallback) is a harness-level policy question outside a plugin's control, tracked
  separately.

## [0.15.0]

### Added

- `skill-reference-verify` (advisory, PostToolUse Write|Edit): flags a
  `/plugin:skill` reference in markdown that does not resolve. Gated twice: it
  does nothing outside a marketplace repo, and within one it only adjudicates a
  plugin that repo's own manifests own. Resolution goes through manifest `name`
  and skill frontmatter `name`; a renamed skill's DIRECTORY name is deliberately
  not an alias, since treating it as one would suppress exactly the stale
  pre-rename references this guard exists to catch. The reference is the leading
  command token of a code span, so argument-bearing invocations
  (`/plugin:skill --apply`) are scanned. `CHANGELOG.md` is excluded as an
  append-only historical record: a rename entry must keep naming the old command.
  Declared **detect-then-judge**, not deterministic, because globbing a plugins tree is
  exact only where the reference is locally owned, so the finding is a prompt for
  a human verdict and never an auto-fix.
- A README enforceability-tier section stating each guard's oracle class, so the
  detect-then-judge guard cannot be read as deterministic.

### Fixed

- README guard counts were stale before this change: the prose said "nine safety
  guards" and the table omitted `block-convention-violation` while ten were
  wired. Counts are now measured against the manifest's toggle set, and the
  missing row is present.

### Not shipped

- An `asserted-path-verify` guard was built alongside this one and withdrawn on
  measurement. Swept across all 975 tracked markdown files it fired on 23.7% of
  them, roughly one in four writes, producing 389 findings with **zero** true
  positives. 72% were consumer-project config paths (`.claude/**` and similar)
  that a doc describes for a CONSUMING repo and that correctly do not exist in a
  marketplace; its first-segment gate passed only because this repo happens to
  carry same-named top-level directories. Fixing the three dominant causes still
  left ~4% firing at zero true positives, so a repo-root filesystem test is the
  wrong oracle for a repo whose docs are largely about other repos' trees. The
  measurement is attached to its follow-up issue for rescoping rather than
  discarded.

## [0.14.3]

### Documentation

- `hooks/guardrails-test-helpers.sh` now points at
  `docs/conventions/shell-test-helpers/README.md`, the repo's owner doc recording that per-plugin
  shell assert-helper duplication and per-script exit-code taxonomies are deliberate, not drift. No
  behavior change.

## [0.14.2]

### Fixed

- **`block-hook-bypass` no longer lets an interpreter-producer write bypass the gate under the PowerShell
  tool (live-reproduced bypass).** The PowerShell branch classified only PowerShell cmdlet/redirect write
  forms (`ps::write_bypass`) and then `exit 0`ed **before** the shell-agnostic scans, so
  `python3 -c "open('x','w')…"`, the identical command the Bash lane blocks, executed unguarded when
  issued through the PowerShell tool. Reproduced end-to-end: same command, Bash → blocked, PowerShell →
  file written. The interpreter rule now also runs on the PowerShell lane. The **Bash** lane keeps its
  precise `python3 -c` scan (its `strip_literals` is genuinely quote-aware and Bash has no `<# #>` block
  comments or `&{}` script blocks) and additionally recognizes a **path-qualified** interpreter
  (`/usr/bin/python3 -c`, `.exe`), anchored on the `python3` basename so `notpython3` stays inert.
- **The PowerShell lane deliberately DIVERGES from the Bash lane and uses a fail-closed sink instead of a
  precise scan.** PowerShell is not faithfully bash-tokenizable, and a precise regex/normalize stack could
  not keep up, since successive review rounds each surfaced a fresh evasion (path-qualified target, `&{python3}`
  script block, quoted-`#` comment truncation, with `<# #>` block comments and `-ArgumentList`
  arg-splitting still open). Following the repo's SINK DOCTRINE (`ps::classify_git_command` /
  `ps::might_invoke_git`), the lane now blocks on the mangle-resistant **co-occurrence** of (a) a raw write
  indicator (`_py_write`) and (b) a python3 interpreter token **plus** a `-c` inline-code flag, both seen
  on the quote-intact, backtick-recovered command (`ps::might_write_via_python3`). This uniformly closes
  the quoted / path-qualified / brace-glued / backtick-obfuscated / block-comment / arg-split forms. `-c`
  is **required** (position-independent), so a legitimate script or module run (`python3 build.py`,
  `python3 -m tool …`) that merely touches an `open(`-like path is **not** blocked; a **computed** flag
  (`python3 ('-'+'c') …`, `-ArgumentList ('-'+'c'),…`) is caught by fail-closing on a non-tokenizable arg
  subexpression (`ps::has_special_constructs`) when no literal `-c` is present, and a computed launcher
  TARGET that hides the interpreter name (`Start-Process -FilePath ('py'+'thon3') …`, `saps $exe …`) fails
  closed: any launcher present together with an unquoted computed construct (`$`/`(`) blocks, regardless of
  how the target is bound or how many options precede it (`-FilePath ('py'+'thon3')`, `-FilePath:$p`,
  `-NoNewWindow -FilePath $exe`), while a literal non-python launcher (`Start-Process notepad …`) carries
  no such construct and stays allowed. A `-c` concatenated with an adjacent variable/subexpression
  (`python3 -c$code`, `python3 -c(…)`), which PowerShell joins into one `-c<source>` argument, is treated
  as a computed inline-code flag and fails closed (a longer literal flag like `-config` is not `-c`). A call
  operator / dot-source of a DOUBLE-quoted interpolated target (`& "$env:PYTHON_BIN" …`, `& "$(…)" …`) runs a
  computed interpreter and fails closed; a SINGLE-quoted target does not interpolate (`& '$x'` is a literal
  name) and stays allowed. **Accepted behavior
  change (fail-closed):** a command that only *mentions* `python3 … -c` + a write indicator in prose, a
  line/block comment, or a quoted string now **over-blocks** (three prior allow-fixtures flipped to
  expect-block); here-string mentions stay inert (blanked first, like the git lane). **Accepted residual:**
  a stdin heredoc (`python3 - <<PY … PY`, no `-c`) is uncovered, as it is today. Regression fixtures cover
  real `open(`/`pathlib` writes, every evasion form (path-qualified, script block, block comment,
  arg-split, all MUST block), the flipped mention cases (MUST block), and script/module runs + read-only
  `os.path.normpath` + non-python quoted exe + here-string mention (MUST stay quiet). This was the
  in-comment "deferred to A2b" gap.

## [0.14.1]

### Fixed

- **`block-hook-bypass` `python-write` no longer false-positives on read-only `os.path.*path(` helpers
  (#1178).** The `_py_write` write indicator's `path[[:space:]]*\(` was an unanchored substring: it
  matched `path(` as the suffix of a longer identifier, so a pure path-arithmetic command
  (`python3 -c "…os.path.normpath(os.path.join(a,b))…"`), and every other `os.path.*path(` helper
  (`abspath`, `realpath`, `relpath`, `commonpath`), was blocked as a file-write bypass despite writing
  nothing. The `pathlib` / `path(` indicators are now identifier-boundary anchored so they still catch
  the write-capable `pathlib.Path(` producer while clearing the read-only helpers. Real writes stay
  blocked (`.write_text(`/`open('f','w')` match independently). Regression fixtures for each `*path(`
  helper (MUST-stay-quiet) plus a `pathlib.Path().write_text` (MUST-block) added to
  `block-hook-bypass.test.sh`.

## [0.14.0]

### Changed

- **Vendored convention resolver probes the well-known default neutral path (#163434).** The synced
  copy of `lib/resolve-convention-pattern.sh` now resolves the neutral convention SSOT by a fixed
  3-rung precedence: an explicit `## convention_source` pointer, else the well-known default path
  `docs/conventions/source-control/commit-convention.yml` when present, else the team markdown-H2.
  The CC-layer content gate enforces the same pattern the drafting side drafts against, with no
  pointer required in the common case. Back-compat: absent both a pointer and the well-known file,
  enforcement resolves from the markdown-H2 exactly as before.

## [0.13.0]

### Added

- **Vendored convention resolver understands the neutral convention SSOT (#1141).** The synced copy
  of `lib/resolve-convention-pattern.sh` now honors a team-tracked `## convention_source` pointer to
  a repo-relative flat-scalar YAML file: machine keys resolve from that file when it declares them
  (markdown-H2 fallback per key), the `Conventional Commits` keyword and the `pr_title_pattern`
  deferral marker work identically on both surfaces, a non-`posix-ere` `dialect:` declaration
  disables enforcement with a diagnostic, and a declared-but-broken pointer (absolute/backslash/`..`
  path, missing file) fails closed to no-enforcement rather than silently re-reading markdown values
  a migration may have retired. Policy floor unchanged: the pointer is honored from the team file
  only. Seam contract: `docs/conventions/commit-convention/README.md`.

## [0.12.3]

### Fixed

- **`hardcoded-path-check` skips when the project dir is not a git working
  tree (#1094, residual of #1038).** Claude Code sets `CLAUDE_PROJECT_DIR` for
  any directory, a home-directory session being the common case, and there
  the scope guard passed while every per-file exemption rung was unreachable:
  the `.claude` carve-outs don't cover machine-local plugin config
  (`~/.claude/<plugin>.conf`), and `git check-ignore` errors outside a work
  tree, leaving only the global kill switch. The scope guard now also skips
  when `git rev-parse --is-inside-work-tree` does not report a working tree
  (same rationale as the #1039 no-project skip: hardcoded paths only harm
  portable repo artifacts, and a non-worktree project dir has none). Bare
  repos skip too. README scoping bullet updated; tests pin the skip, the
  unchanged real-work-tree behavior, and the carve-outs now exercised inside
  real work trees.

## [0.12.2]

### Fixed

- **Machine-path bodies: right boundary is now the segment class, not a
  mandatory trailing separator (#1093).** The old bodies required a separator
  AFTER the child segment, which inverted detection both ways: a real bare
  path value at end of line (`root = <drive>:/Dev/GitHub`) was MISSED, while
  prose satisfied the requirement anyway, since the space-permitting segment class
  greedily consumed words until a later slash on the same line, flagging a
  comment as "Windows repo path detected" while the actual violations passed
  clean. All five bodies in `machine-path-patterns.sh` now exclude whitespace
  and the double quote from the child-segment class and drop the trailing
  separator: bare values at a natural boundary (EOL, whitespace, quote) are
  detected, prose spans cannot match, and a bare ROOT with no child segment
  (`C:/Dev`, `/home`) still never matches. The driver's exclusion for the
  macOS `Shared` home directory covers the new bare form. 15 regression cases added (bare values
  in all five shapes, greedy-prose and root-plus-whitespace negatives, bare
  `Shared`). Synced-component note: the same pattern change lands upstream in
  `melodic-software/standards` `components/path-detection/`, and the local and
  upstream copies must stay byte-identical or the next standards sync reverts
  this fix.

## [0.12.1]

### Fixed

- **`flag-commit-pr-skill-bypass` honors local-only plugin enablement (audit f2
  residual, follow-up to 0.9.9's user-global fix).** `source_control_enabled()`
  counted a `settings.local.json` value only when the project `settings.json`
  already declared the same key, so a plugin enabled ONLY at local scope
  (`claude plugin install --scope local`, a first-class state per the official
  plugins reference) resolved as disabled and the `gh pr create` advisory never
  fired. A local value now participates in per-key resolution unconditionally
  (settings precedence Local > Project > User); the two tests that encoded the
  old "local-only key is ignored" model are inverted, plus a new
  local-only-enable-with-no-other-scope case.
  (Docs consulted per the fresh-docs mandate:
  <https://code.claude.com/docs/en/settings> scope precedence;
  <https://code.claude.com/docs/en/plugins-reference> `--scope local`.)

## [0.12.0]

### Added

- **Opt-in git `commit-msg` hook for tool-agnostic convention enforcement (audit f1
  depth layer, f4 backstop).** New `/guardrails:setup apply install-commit-msg`
  action installs `lib/git-hooks/commit-msg-convention.sh` (plus a copy of the
  enforcement resolver) into the operator's personal `.git/hooks/`, validating the
  subject of EVERY commit in the repo, covering editor commits, `git commit -F <file>`,
  IDE integrations and humans outside Claude, against the same team-tracked pattern
  the CC-layer gate reads. Trust-surface contract:
  - **Never runs from bare `apply`.** Only the explicit `install-commit-msg`
    argument writes anything, and only the two guardrails-owned files in the
    operator's own hooks dir. `core.hooksPath`, hook-manager configs, and tracked
    files are never touched; the committed team lane is deliberately not
    scaffolded (a human PR decision, and `core.hooksPath` changes are the exact
    shape `block-no-verify` refuses).
  - **Chain-or-refuse:** managed repos (`core.hooksPath`, lefthook, husky,
    pre-commit) → refuse with the manager-side remediation; an existing
    `commit-msg` hook is never overwritten: chain (renamed to
    `commit-msg.pre-guardrails`, run first, its rejection final) or refuse.
  - **Sentinel-marked** (`guardrails-commit-msg-convention`) so
    convention-inference tooling excludes the installed hook as a signal
    (echo-cycle guard); sentinel-marked re-install is idempotent ("refreshed").
  - **Unresolved = no enforcement** (never the bundled CC default); resolver
    removed → fail open, never block blind; `fixup!`/`squash!`/`amend!` subjects
    exempt (autosquash); a chained pre-existing hook's rejection is final.
  - **Deadlock-by-design exit:** the rejection message instructs fixing the
    subject and never suggests `--no-verify` (which `block-no-verify` refuses in
    Claude sessions anyway); in-session the CC-layer gate blocks first, making
    this hook the cross-tool backstop.
  15-case contract suite (`lib/git-hooks/commit-msg-convention.test.sh`).

## [0.11.0]

### Added

- **`block-convention-violation`, the CC-layer content gate (audit f4).** A ninth
  guard validating the DECLARATIVE convention where a team has explicitly tracked
  one: the commit subject of the canonical stdin form (first non-empty line of the
  Bash heredoc / PowerShell here-string body) and the `gh pr create --title` value
  are checked against the POSIX-ERE pattern resolved from the consumer's tracked
  `.claude/source-control.md` by the vendored enforcement resolver
  (`resolve-convention-pattern.sh`, synced from `lib/`, under the commit-convention
  seam at `docs/conventions/commit-convention/`). Contract highlights:
  - **Unresolved = no enforcement.** No team-tracked pattern, a non-ERE pattern, or
    an unreadable config → the gate no-ops; it never blocks against the bundled
    Conventional Commits default.
  - **Never blocks `gh pr create` itself,** only a present-and-violating
    `--title`/`-t` value; the documented inline fallback stays usable.
  - **Inherits `block-noncanonical-commit`'s exemption taxonomy:** `--amend`,
    `-C`/`-c`, `--fixup`/`--squash`, `-F <path>`, and an in-progress
    merge/rebase/cherry-pick/revert are never content-gated.
  - **Declared bypass coverage:** `gh pr edit --title`, `--fill`, direct API
    calls, babysit retitles, and non-heredoc stdin producers
    (`printf … | git commit -F -`) are out of scope, documented in the hook
    header.
  - Kill switch: `block_convention_gate_enabled` userConfig (default true).
  Matched on `Bash|PowerShell` like the sibling git guards; PowerShell commands
  reduce through the bundled classifier first, so unparsable PS never reaches a
  content decision here (the mechanic gates own those).

## [0.10.3]

### Fixed

- **Git/commit guards are no longer bypassed via the PowerShell tool.** The
  `block-no-verify`, `block-noncanonical-commit`, `block-dangerous-git`, and
  `flag-commit-pr-skill-bypass` guards matched only the `Bash` tool, so the same
  `git commit --no-verify` ran unblocked through Claude Code's opt-in PowerShell
  tool (`CLAUDE_CODE_USE_POWERSHELL_TOOL=1`), a bypass proven live on Windows.
  Their PreToolUse matchers are now `Bash|PowerShell`, and a bundled classifier
  (`lib/powershell/ps-command.sh`) reduces a PowerShell command to a
  Bash-tokenizer-faithful form or fails closed: the canonical PowerShell commit
  form (a here-string piped to `git commit -F -`) is allowed exactly as the Bash
  `-F -` form is, while a PowerShell command carrying a construct the Bash
  tokenizer cannot faithfully parse (backtick, `--%`, `(`/`)`/`{`/`}` grouping,
  an unbalanced here-string, a dynamic invocation such as `iex`/`invoke-expression` or a
  call/dot-source of a string literal, or a process launcher / nested shell:
  `Start-Process`/`saps`, `pwsh`/`powershell`/`cmd`) is refused unless it is
  provably git-free. The refusal is decided by whether the command could reach git
  at all, recovering backtick obfuscation (`` g`it com`mit `` → `git commit`),
  reading quoted command words and launched argv, and treating an opaque run
  string as possibly-git, never by trusting a negative `commit`/`push` shape
  match on a scan the obfuscating construct has already mangled (the fail-open
  class fixed in #740/#903). Because the sink keys on git-presence,
  `block-dangerous-git` fails closed on ANY git-shaped unparsable PowerShell, not
  only commit/push, so an obfuscated `git reset --hard` / `clean -fd` /
  `checkout` cannot slip through, and its block message names those destructive
  forms rather than the commit form.
- **`block-hook-bypass` now covers the PowerShell file-write surface.**
  `Set-Content`, `Add-Content`, `Out-File`, `Tee-Object` (including the `ac` and
  `tee` aliases and backtick-escaped names), `New-Item -Value` (alias `ni`), the
  `Export-*` serialize-to-file family (alias `epcsv`), `[IO.File]::WriteAll*`/
  `AppendAll*` and StreamWriter, `iex`/`invoke-expression` (opaque run string,
  failed closed), and content-producer `>`/`>>` redirects (echo/Write-Output/
  Write-Host, a string or here-string literal, or a `$variable` value) that bypass
  the Write/Edit hook gate are blocked on the PowerShell tool. Producer-scoped like
  the Bash detection (a tool's own output redirect, for example `git diff > out.txt`, is
  still allowed; `New-Item -ItemType Directory` with no `-Value` is not a content
  write). `sc` is matched only in its unambiguous Set-Content form (a `-Value`/
  `-Path`/`-LiteralPath`/`-Stream` parameter): it is Set-Content's alias in Windows
  PowerShell 5.1 but sc.exe in PowerShell 7, so a genuine `sc query` service call
  stays allowed. Scope: this closes the write-GATE bypass; secret-pattern and
  hardcoded-path CONTENT scanning of PowerShell writes remains on the
  `Write|Edit`-matched guards (deferred).
- **Review round 4 (post-restack bot findings, all within-parity holes of covered
  constructs):** the `.exe`-suffixed launcher spellings (`cmd.exe /c git …`,
  `powershell.exe -Command …`) and the `start` alias of Start-Process now reach the
  fail-closed launcher sink; the `write` alias of Write-Output counts as a redirect
  producer; module-qualified writer spellings
  (`Microsoft.PowerShell.Management\Set-Content`) match the writer cmdlets; a
  parenthesized redirect producer (`('secret') > f`, `(Write-Output x) > f`) is
  unwrapped and judged by what it produces (a grouped tool run stays allowed); and a
  call/dot-source of a QUOTED writer name (`& 'Set-Content' …`,
  `& 'Invoke-Expression' …`) is detected on the quote-intact text before blanking. A
  quoted path to an arbitrary program (`& 'C:\tools\x.exe'`) stays allowed, the
  same quoted-command-word residual the Bash guard carries.
- **Review round 5 (computed-expression shapes fail closed):** a launcher whose
  program is a computed expression or variable (`Start-Process ('g'+'it') …`,
  `saps $tool …`, optionally behind one named parameter) is treated as
  possibly-git rather than provably git-free; a call/dot-source of a computed
  target (`& ('Set-'+'Content') …`, `& $w …`) fails the write gate closed the
  same way iex does; and an expression-literal redirect producer (`36 > out.txt`,
  `[char]65 > out.txt`, which are spaced value writes, not attached-digit stream
  redirects) counts as a content write.
- **Review round 6:** a quoted string merely ending in the characters `@'`/`@"`
  (`Write-Output '@'`) no longer reads as a here-string opener, because paired quote
  spans are stripped before the opener test, so following code lines cannot be
  swallowed into a phantom body; backslash path separators normalize to forward
  slashes in the reduced command so a path-qualified `C:\Git\cmd\git.exe reset
  --hard` tokenizes to basename git (a safe `…\git.exe status` stays allowed);
  the call/dot-source probes and both write-gate call checks accept a
  statement/block separator boundary (`;& …`, `{& …}`), not only whitespace;
  and every stream's producer cmdlet (`Write-Error … 2>`, `Write-Warning … 3>`,
  verbose/debug/information) counts as a redirect content write.
- **Review round 7:** fd-dup merge redirects (`2>&1`, `*>&1`) strip before
  segment splitting, so a tool capture (`git status 2>&1 > out.txt`) is no
  longer cut into a phantom numeric segment and wrongly blocked (over-block
  regression from round 5); invoked script blocks unwrap like parenthesized
  producers (`& { Write-Output secret } > f` blocks, `& { git diff } > f`
  stays allowed); and `.exe`-suffixed git spellings normalize in the reduced
  command so the POSIX hook matches the basename too (`C:\Git\cmd\git.exe
  reset --hard` blocks on a Linux-run hook, not only under msys).
- **Review round 8:** a module-qualified redirect producer
  (`Microsoft.PowerShell.Utility\Write-Output secret > f.txt`) compares by
  cmdlet basename, closing the last spelling gap in the producer head check.
- **The PowerShell coverage bar is documented as Bash-parity, not airtight.** These
  guards are accidental-destruction friction, not a boundary against deliberate
  evasion, and the Bash guard they extend does not stop deliberate evasion either.
  The PowerShell surface is held to what the Bash guard already sees through
  (`sh -c`/`bash -c` → `pwsh`/`powershell -Command`; `nice`/`sudo`/`env` →
  `Start-Process`), no higher. Beyond-parity vectors are shared Bash+PS residuals,
  not covered: a command word supplied entirely by an unexpanded variable
  (`& $tool commit`, `iex $var`), deep nested-shell / `cmd /c` quoting, .NET
  reflection beyond the common `[IO.File]`/StreamWriter writes, and any shell
  variable / command substitution.

### Changed

- **Guard block messages are shell-agnostic.** `block-noncanonical-commit` shows
  the PowerShell here-string form when the call originates from the PowerShell
  tool (not a Bash heredoc), and `block-hook-bypass`'s remediation no longer
  assumes Bash.

## [0.10.2]

### Changed

- **`--config-env` git aliases for a guarded subcommand are now refused by SHAPE, not
  resolved (`#740`).** `--config-env=<key>=<envvar>` names an environment variable that
  holds the alias expansion; that value can be fed from an ambient variable, an inline or
  `env` command-line prefix, an `export` (including `set -a`, an `export NAME` promotion,
  or an assignment-prefixed `export`), or a nested `bash -c` / `!`-alias in any enclosing
  wrapper. Every attempt to resolve the value, to decide whether `git <alias>` runs a
  guarded operation, reopened a fail-open as reviewers found new propagation paths. Since
  the `--config-env=alias.<sub>=<envvar>` option and the `<sub>` it defines always sit in
  the same git invocation, the guards no longer read the value at all: an alias for the
  INVOKED subcommand whose last definition on the command line is `--config-env` is blocked
  structurally (`hook::git_alias_expansion`). Nobody legitimately defines a commit or reset
  alias this way on a guarded invocation, since the canonical form is a gitconfig alias or
  the plain subcommand, so the shape alone is sufficient, and the whole env-resolution attack
  surface is removed rather than backstopped.
- **Inline `-c`/`--config` aliases are unchanged.** Their expansion is literally present
  and bounded, so both guards resolve and re-check it as before: last value wins,
  case-insensitive key match, and `!` shell-alias / git-alias expansions re-parsed one
  level deep.
- **The `alias.<sub>.command` subkey is now classified as an alias definition too
  (`#740`).** git reads both `alias.<sub>` and its `alias.<sub>.command` subkey as the
  alias for `<sub>` (`git -c alias.rh.command='reset --hard' rh` runs it); the classifier
  previously matched only the plain spelling, so a dangerous alias smuggled through
  `.command`, via `-c` or `--config-env`, was treated as a non-alias and ran unchecked.
  Both spellings are now detected. Because which spelling git runs when both are set is
  git-version-dependent, the classifier does NOT mirror git's cross-spelling precedence; it
  fails closed on the MAX-DANGER UNION: the last value WITHIN each spelling decides that
  spelling, then the guard refuses if EITHER is `--config-env`-shaped and re-checks EVERY
  inline spelling, blocking if any resolves to a guarded operation and allowing only when
  both spellings are benign. On a git where a benign later `.command` genuinely overrides a
  dangerous plain alias this over-blocks, which is fail-safe.
- **Removed the env-value-resolution machinery** that existed only to read a `--config-env`
  value and the environment feeding it: `hook::snapshot_env` / `HOOK_ENV_SNAPSHOT`,
  `hook::git_effective_config_values` / `HOOK_GIT_CONFIG_UNRESOLVED`,
  `hook::git_reparse_shell_alias` with its shell-alias env inheritance
  (`HOOK_GIT_ENV_INHERITED`), `hook::shell_track_persistent_env` / `HOOK_SHELL_VARS`, and
  `HOOK_GIT_ENV_ASSIGNMENTS`. `hook::git_resolve_index` walks env-assignment prefixes only
  to locate the git token, never to collect their values.
- **Behavior change for `--config-env` aliases.** A `--config-env` alias for the invoked
  subcommand now blocks even when the named variable holds a harmless value, since the value is
  never consulted. Still allowed (decidable safe without reading a value): a `--config-env`
  that sets a NON-alias key, one that defines an alias for a subcommand that is not
  invoked, and one whose LAST value for the key is an inline `-c`/`--config`.
- **The shape refusal fires at every alias-recursion depth (`#740`).** A wrapping inline
  alias whose expansion is itself a `--config-env` alias for the invoked subcommand
  (`git -c alias.rh='--config-env=alias.foo=AV foo' rh`, which git runs) previously slipped
  through: the refusal was gated behind `HOOK_NO_ALIAS`, which suppressed it at recursion
  depth ≥ 2. The value-blind `--config-env` shape refusal is now ungated so it fires at
  every depth; only the one-level inline-alias re-expansion remains bounded by
  `HOOK_NO_ALIAS`.

## [0.10.1]

### Fixed

- **`hardcoded-path-check` no longer scans when no project is active.** The
  scope guard previously fell through and scanned unconditionally when
  `CLAUDE_PROJECT_DIR` was unset, contradicting the README's "only police
  files under `$CLAUDE_PROJECT_DIR`" contract, and the gitignore escape hatch
  was gated on the same variable, so in exactly that case the one documented
  per-file exemption was unreachable (real incident: forced `~/` rewrites onto
  a machine-local `~/.gitconfig` edited from a no-project session). The hook
  now skips entirely with no active project: a no-project target is
  machine-local, not the portable repo artifact this guard protects.
  Deliberately different from `secret-pattern-detection`, which scans even
  without a resolvable root, since secrets are dangerous anywhere. README "Consumer
  seams" bullets updated to state the no-project behavior explicitly.
  (Official hooks reference consulted per the fresh-docs mandate:
  <https://code.claude.com/docs/en/hooks>. `CLAUDE_PROJECT_DIR` is "the
  project root", with no guarantee of presence in no-project sessions.)

## [0.10.0]

### Added

- **`statusMessage` declared on every hook's `hooks.json` handler** (9 handlers)
  and **telemetry added to `workflow-resilience-check`**, which previously
  emitted none. It now emits at every meaningful outcome (no-fan-out /
  already-throttled / advisory finding), matching every sibling guardrails
  hook (hook-observability convention, `docs/conventions/hook-observability/`).

### Fixed

- **Missing-`jq` degraded state is now user-visible.** `block-dangerous-git`,
  `block-hook-bypass`, `block-no-verify`, `block-noncanonical-commit`,
  `cli-flag-verify`, `flag-commit-pr-skill-bypass`, `hardcoded-path-check`,
  `secret-pattern-detection`, and `workflow-resilience-check` previously wrote
  their jq-missing notice to stderr on an exit-0 path, and per the official Claude
  Code hooks reference, exit-0 stderr is discarded entirely and was never shown
  to the user or Claude. Each now routes through the shared `hook::require_jq`
  helper (once-per-session `systemMessage` + `additionalContext`, matching the
  fleet's formatter-hook convention). `cli-flag-verify`'s separate
  bundled-verifier-missing path (install corruption) gets the same treatment,
  previously fully silent (not even stderr).
- **`scripts/check-silent-skips.sh` tightened**: a bare `>&2` write no longer
  satisfies the gate's visibility requirement (it never actually satisfied the
  doctrine: exit-0 stderr is invisible, and the gate's own assumption was wrong).
  The 9 hooks above were the only fleet sites relying on that leniency.

## [0.9.8]

### Fixed

- **`hardcoded-path-check` pre-filter no longer fails open on the broadened
  checkout roots.** 0.9.7 widened the detailed drive-letter bodies to accept
  `Projects` and `Dev` (both capitalizations), but the cheap `scan_text`
  pre-filter gate still tripped only on `Users|/home/|repos`. Content whose
  sole machine path used a widened root (e.g. `<drive>:\Projects\…`, `<drive>:\Dev\…`)
  early-returned before the detailed scan ever ran, a fail-open in a security
  gate. The gate now lists every root token the detailed bodies accept, keeping
  it a strict superset; a `Projects`-root regression test guards it.

### Changed

- **`block-no-verify` guard description broadened to match shipped behavior.**
  The `block_no_verify_enabled` userConfig description still enumerated
  "lefthook disables" only; it now states the actual configurable default set
  (lefthook, husky, pre-commit, simple-git-hooks).

## [0.9.7]

### Changed

- **`block-no-verify` hook-manager bypass detection is now configurable and
  covers more managers by default.** The env-var disable check matched only
  `lefthook*`, silently missing `HUSKY=0` and other managers. It now resolves a
  configurable prefix set (`block_no_verify_hook_manager_prefixes` userConfig)
  defaulting to `lefthook, husky, pre_commit, simple_git_hooks`; consumer values
  are reduced to identifier characters before use, so a value can never inject
  regex metacharacters.
- **`hardcoded-path-check` machine-path detection broadened past `repos`.** The
  drive-letter-anchored checkout-parent pattern matched only `<drive>:\repos\…`, so a
  hardcoded `<drive>:\Projects\…` or `<drive>:\Dev\…` path went undetected. It now also
  matches `Projects` and `Dev` (both capitalizations); a consumer's own checkout
  root was and remains caught by the driver's project-root literal scan.

## [0.9.6]

### Fixed

- **`flag-commit-pr-skill-bypass` advisory now honors user-global plugin
  enablement.** The `source_control_enabled` probe read only the consuming
  project's `.claude/settings.json` (plus its local override), so when
  source-control was enabled solely at user-global scope
  (`~/.claude/settings.json`), a common install, the probe false-negatived and the `gh pr create` advisory
  never fired. Enablement now resolves across user-global, project, and local
  scopes in Claude Code's precedence order (user-global base, project overrides,
  local overrides), matching how the platform actually merges `enabledPlugins`.

## [0.9.5]

### Fixed

- **`block-hook-bypass` no longer fails open when the redirect target is quoted.**
  The producer-scoping narrowing dropped a quoted redirect TARGET along with inert
  quoted prose, leaving the segment as `echo x >` with no surviving operand, so
  the file-write check saw no target and `echo x > "$out"`, `echo x > 'out.txt'`,
  and `printf y > "$file"` wrote real files while returning 0. A quoted span that
  belongs to a redirect-operand word (the word began right after a `>`) is now kept
  as literal content instead of dropped, so the write signal survives the strip;
  partial quoting (`echo x > "$dir"/out.txt`) is covered too. Keeping the literal
  content preserves the `/dev/null` exemption (`echo x > "/dev/null"` stays
  allowed), so the fix adds no false positive, and a quoted span anywhere else
  (prose, a `--body "…"` payload, a quoted echo argument) still drops.
- **`block-hook-bypass` no longer false-fires when an `echo`/`printf` token and a
  `>` redirect merely co-occur in one Bash command.** The `echo > file` heuristic
  matched any command string containing both tokens, so capturing a subprocess's
  stdout to a scratchpad data file (`bash fetch.sh 526 > pr526.json && echo
  "EXIT: $?"`), a bounded poll loop with a status `echo`, or a `gh issue create
  --body "…"` whose text merely mentions the tokens were all blocked. The check is
  now producer-scoped: it splits the literal-stripped command into simple-command
  segments and flags only a segment whose command word is `echo`/`printf` AND that
  redirects stdout into a real file, so the redirect's producer must be the
  echo/printf, not a co-located but unrelated one. It correctly fires inside loop,
  conditional, and brace-group bodies (`for …; do echo x > f; done`). The
  literal-strip now also carries an open quote across physical lines, so a
  multi-line quoted argument (a `--body "…"` payload spanning newlines) stays
  inert instead of leaking its tokens from the second line on. `printf … > file`
  content-authoring is now caught alongside `echo … > file`.
- **The producer scan now peels command prefixes, so a producer hidden behind a
  valid shell prefix is no longer a trivial bypass.** The head-only producer match
  looked only at a segment's first token, so `FOO=bar echo x > file`,
  `command echo x > file`, `builtin printf x > file`, and `env echo x > file` all
  slipped through even though their stdout is redirected into a real file, which the
  prior anywhere-in-command detector caught. The segment head now peels
  environment assignments and the command-name modifiers `command`/`builtin`/
  `exec`/`env` before the echo/printf check, closing that hole. Peeling is
  block-safe: the producer gate still requires echo/printf, so revealing a
  non-producer command word never causes a block. External command-runner
  utilities that carry their own options (`nohup`/`nice`/`time`/`timeout`/`sudo`/
  `xargs`, non-bare `env`) remain an accepted, documented floor.
- **An fd-duplication redirect before the stdout redirect no longer splits the
  producer off from its `> file`.** Segmenting on every `&` cut `echo x 2>&1 >
  file` and `echo x >&2 > file` at the dup's `&`, orphaning the trailing stdout
  redirect so neither blocked. The `&` in a redirect (`>&`, `<&`, `&>`) is now
  protected from the control-operator split, so the simple command stays one
  segment and its `> file` is scanned as the echo's own; `&&` and a background
  `&` still split as separators.
- **Compound-command headers and pipeline negation before a producer are now
  peeled.** `! echo x > file`, `if echo x > file; then …`, and the `while`/`until`/
  `elif` forms wrote the file yet slipped past the head-only match, since only
  `do`/`then`/`else`/`{` were peeled. The header set now also peels
  `if`/`elif`/`while`/`until`/`!`, completing the before-command keyword class.
- **An unmatched quote inside a `#` comment no longer leaks a quote span onto the
  next line.** `strip_literals` carries an open quote across physical lines, so an
  unclosed `"` in a trailing comment (`true # "`) previously stripped the following
  line's real producer as a quoted span, and `true # "` + newline + `echo x > file`
  returned 0. An unquoted `#` at a word boundary (line start, or after a blank or
  one of `;|&()<>`) is now dropped to end-of-line WITHOUT touching the quote state,
  so the comment cannot leak a span. A mid-word `#` (`echo a#b > file`) and a
  parameter expansion (`${v#x}`) stay literal, so those real writes still block.
- **A leading redirection before the command word no longer hides the producer.**
  Bash permits redirections before the command word, so `> real.txt echo x` writes
  the file, yet the segment-head producer match (anchored at `^(echo|printf)`) never
  saw it and returned 0. A leading redirect is now peeled (operator + its target
  word) to expose the producer, while the redirect itself stays in the segment so
  `_echo_file_out`/`_echo_devnull` still decide whether a real write exists, so a
  leading input redirect or `/dev/null` discard stays allowed.
- **The bare `coproc` header before a producer is now peeled.** `coproc echo x >
  file` writes the file but `coproc` was absent from the peeled header set, so it
  returned 0. `coproc` is added to the command-header peel. Only the bare keyword is
  peeled; the named form `coproc NAME { … }` remains a documented floor (NAME is
  indistinguishable from a command word by prefix-peeling, and its redirect is
  group-level, the same brace-group floor).
- **Options of the `command`/`exec` modifiers are now peeled too.** Both were
  peeled but their options were not, so a producer behind a valid option leaked:
  `command -p echo x > file` and `exec -a name echo x > file` wrote the file yet
  returned 0. The producer scan now also peels the modifier options documented by
  bash built-in help (`command [-pVv]`, `exec [-cl] [-a name]`, and a `--`
  end-of-options marker), consuming the value word of the argument-taking
  `exec -a name` so the echo/printf behind it is still seen. Option peeling applies
  only to `command`/`exec`, while `env`/`builtin` keep their bare-only floor. As an
  exception, `command -v`/`-V` DESCRIBE their argument instead of running it, so
  `command -v echo > file` (which writes the word "echo", not echo's output) stays
  allowed, since the guard blocks only a genuine echo/printf producer.
- **Backslash-escaped separators no longer split a producer from its redirect.**
  The segment split treated an escaped separator as a command boundary, so
  `echo x \; > file` and an escaped-newline continuation (`echo x \` + newline +
  `> file`), both a single simple command in bash that writes the file, landed
  the producer and its `> file` in different segments and returned 0. Escaped
  separators (`\;`, `\|`, `\&`, `\(`, `\)`, and an escaped newline) are now
  protected from the split so the simple command stays one segment.

## [0.9.4]

### Fixed

- **`cli-flag-verify` scans only the content the tool call wrote, never the whole file
  from disk.** The PostToolUse check re-read the entire edited file, so any edit to a
  file already containing an unrecognized flag elsewhere re-fired the advisory about
  lines the edit never touched. The hook now scans the tool payload, an Edit's
  changed hunk or a Write's full content (a PostToolUse Write payload cannot distinguish
  a new file from an overwrite, so whole-content is the closest the payload allows),
  per the hook-precision convention's diff-scoping rule. Repro-first: the
  pre-existing-flag stay-quiet case fails against the prior hook and passes now, with
  a hunk-introduced-flag MUST-FIRE counterpart. Markdown fence state is derived from
  the hunk alone, so a fence-straddling edit can misclassify in either direction, the
  accepted trade of hunk scoping. A partial-replacement edit whose hunk is a bare
  flag fragment (no binary in the changed region) reconstructs bounded on-disk
  context, the lines carrying the hunk's flag tokens, so a swapped-in unknown flag
  still fires, while a pre-existing unrelated flag sharing that line stays quiet.

## [0.9.3]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.9.2]

### Fixed

- **`hardcoded-path-check` no longer hard-denies every absolute path under a home-rooted
  project.** The repo-path branch matched `PROJECT_ROOT` as a bare substring with no
  context gate, so a session rooted at the user home flagged any real path under it
  (`AppData\...`, `Desktop\...`) as a checkout-root leak. The branch now engages only
  when the resolved project root is a real git checkout that is neither the home
  directory nor one of its ancestors; a missing home resolution leaves the branch
  active (fail toward detection). Adds the branch's first MUST-FIRE regression case
  plus two stay-quiet repros (non-git home project; checkout equal to home). The
  sibling percent-env false positive lives in the upstream-owned pattern library and
  ships separately via the standards distribution.

## [0.9.1]

### Fixed

- **`cli-flag-verify` now buffers stdin via `hook::buffer_stdin` instead of reading fd0
  directly.** It was the last hook entry script whose stdin parse ran `jq` against the
  inherited, unbounded fd0, in `hook::read_file_path`, leaving it exposed to the Windows
  Win32-pipe late-EOF stall the [0.8.0] migration closed for every other hook. The payload
  is now buffered once through the bounded `read -t` helper and piped into
  `hook::read_file_path`. As an advisory hook it skips silently on any read failure, empty
  stdin (rc 1) and read timeout (rc 2) alike, matching its advisory siblings
  `flag-commit-pr-skill-bypass` and `workflow-resilience-check`.

## [0.9.0]

### Added

- **`block-noncanonical-commit`: `git commit` must pipe its message via `-F -`.** The advisory that
  previously covered this was overridden 11 times in a single session; an advisory that is always
  overridden trains the reader to filter it out. The guard enforces the *mechanic*, not the ritual:
  `git commit -m "<multi-line>"` flattens newlines unpredictably across shells, and the stdin form is
  what prevents it. Exempt, because no message-on-stdin form exists for them and gating them would
  strand real work: `--amend`/`--no-edit`, `-C`/`-c`/`--reuse-message`/`--reedit-message`,
  `--fixup`/`--squash`, `-F <path>`, and any commit taken while a merge, rebase, cherry-pick, or
  revert is in progress. Kill switch `block_noncanonical_commit_enabled`; allow-list
  `block_noncanonical_commit_allow` (`message-flag` permits a bare `-m`). Detection reuses the
  argv-grammar-faithful parser, so `bash -lc` wrappers resolve and a commit body merely *mentioning*
  `git commit -m` never fires. Aliases are expanded before the subcommand verdict, inline `-c`
  (last value wins, as git applies it) and aliases persisted in git config alike, closing the hole
  where `git c -m x` reads as subcommand `c` and walks straight through. `--config-env` aliases are a
  documented residual: the shared parser stores their value undifferentiated from `-c`, so the
  environment variable *name* arrives in place of the expansion (tracked separately). `git -C <path>` is honored when probing sequencer state, so a conflict
  resolution driven at another repo reads that repo's state rather than the session cwd's.

### Fixed

- **`flag-commit-pr-skill-bypass` no longer demands `--trailer`.** The old condition required both
  `-F -` **and** `--trailer`, but `/commit` omits the trailer when the resolved `trailer_policy` is
  `none`, so in a repo whose convention forbids a co-author trailer, the skill's own conformant
  output was flagged on every commit. The trailer is policy; only the stdin form is mechanic. This
  also had to be settled before the new guard could block on the same condition: requiring
  `--trailer` to pass would have permanently blocked `/commit` in that configuration.

### Changed

- **`flag-commit-pr-skill-bypass` is now `gh pr create`-only.** The `git commit` branch moved to
  `block-noncanonical-commit`, so the two never double-fire on one command. `gh pr create` stays
  advisory and cannot become otherwise: `/pull-request create` issues that exact command itself, and
  [anthropics/claude-code#22655](https://github.com/anthropics/claude-code/issues/22655) (expose
  `skill_name` to hooks) is closed as not planned: a hook cannot tell a skill-driven call from an
  ad hoc one, so blocking it would deadlock the skill.

## [0.8.0]

### Changed

- All seven hook entry scripts read stdin via the shared `hook::buffer_stdin` helper
  (bounded `read -t`, default 2s) instead of a bare `cat`, so a Windows Win32-pipe
  late-EOF stall can no longer hang a hook, and with it every tool call, indefinitely.
- **Blocking guards now fail closed on a stdin read timeout.** When `hook::buffer_stdin`
  returns 2 (the read timed out before a complete JSON payload arrived), the five
  blocking guards (`block-dangerous-git`, `block-hook-bypass`, `block-no-verify`,
  `secret-pattern-detection`, `hardcoded-path-check`) exit 2 with the BLOCKED reason on
  stderr instead of skipping: a guard that could not evaluate the tool call must not
  wave it through. Empty stdin still skips, matching the previous empty-payload
  behavior. The two advisory hooks (`flag-commit-pr-skill-bypass`,
  `workflow-resilience-check`) skip on any read failure, as before.

## [0.7.1]

### Fixed

- **`flag-commit-pr-skill-bypass` jq-absent skip is now visible** (prerequisite-visibility
  doctrine). The hook previously no-op'd silently when `jq` was missing; it now writes the
  same one-line stderr notice its sibling guardrails hooks emit
  <!-- ai-slop-ignore-start: verbatim retired hook notice text, quoted as emitted -->
  ("advisory disabled — install jq to enable")
  <!-- ai-slop-ignore-end -->
  before exiting 0.

## [0.7.0]

### Added

- **`/guardrails:setup` skill on the uniform contract** (fleet conformance
  wave, dim 8). `check` reads the guard scripts and `hooks.json` as the
  source of truth and probes Bash 5.0+, `jq` (absence = every guard fails
  open, surfaced as the FAIL it is), each guard's effective toggle, the
  `cli-flag-verify` scan surface, and the `block-dangerous-git` allowlist.
  `apply` is guidance-only with no write path; reconfiguration guidance
  states `--config`'s fresh-install-only semantics. All-toggles-disabled
  downgrades prerequisite FAILs to INFO.

## [0.6.2]

### Changed

- Header comment ordering in `machine-path-patterns.sh` corrected to the `shell=bash` →
  description → pragma → code convention: the `SC2034` disable and its rationale comment now
  sit immediately before the pattern definitions they guard, instead of ahead of the module
  description. Comment-only change; pattern bodies are unchanged.

## [0.6.1]

### Changed

- **Per-OS machine-path regex bodies sourced from a shared, standards-managed file.** The five
  `HPP_*` pattern bodies (`HPP_WIN_USER_BODY`, `HPP_MACOS_USER_BODY`, `HPP_LINUX_USER_BODY`,
  `HPP_WIN_REPO_BODY`, `HPP_ESCAPED_WIN_REPO_BODY`), previously a hand-synced copy of the same
  bodies carried by `ci-workflows`' `machine-specific-paths` action and `medley`'s
  `tools/shared/path-detection`, now live in `machine-path-patterns.sh`, the org's
  standards-managed materialization (`melodic-software/standards#172`). `hardcoded-path-patterns.sh`
  sources it and keeps only its own scan wrapping (OS-context suppression, exclusion pipes).
  Patterns are byte-identical to the prior inline copy; no behavior change.

## [0.6.0]

### Added

- **`block-dangerous-git` guard** (PreToolUse on Bash, blocking): stops irreversible git operations
  before they run: `push --force`/`-f` (never `--force-with-lease`), the equivalent
  leading-`+` refspec and `--mirror` force-push forms (a push dry-run disarms), `reset --hard`,
  `clean` with a force flag (a dry-run flag anywhere disarms the check, since git honors it regardless
  of order), worktree-wide `checkout`/`restore` pathspecs (`.`, `:/`, exclude-only sets, and
  long-form magic carrying `top`; path-scoped forms and index-only `restore --staged .` pass), and
  forced `checkout -f`/`--force` and `switch -f`/`--discard-changes` (both throw away local
  modifications). Accepted unique-prefix abbreviations of the blocked long options match too
  (git parse-options accepts them: `reset --h` runs `--hard`). The parse-cap fail-closed path
  never consults the allow-list. `branch -D` is deliberately not blocked: deleted refs are
  reflog-recoverable and sanctioned skill flows issue it inline. Per-repo/per-user allow-list via
  the `block_dangerous_git_allow` userConfig option (comma list of `push-force`, `reset-hard`,
  `clean-force`, `checkout-dot`, `restore-dot`, `checkout-force`); kill switch the
  `block_dangerous_git_enabled` userConfig option set to false. Capability adapted from
  mattpocock/skills `git-guardrails-claude-code`; the implementation is the house argv-grammar
  parser, whose word-exact matching avoids upstream's substring false-blocks (all `git push`
  blocked; `checkout .github/…` matching `checkout .`).

### Changed

- The argv-grammar tokenizer, git-executable resolver, and subcommand walk that `block-no-verify`
  carried privately moved into the shared hook-utils library (`hook::bash_parse_segments`,
  `hook::git_resolve_index`, `hook::git_resolve_subcommand`) so both git guards share one parser.
  `block-no-verify` behavior is unchanged with one alignment: the `core.hooksPath` block now applies
  exactly to `git commit` / `git push` (its documented scope) instead of firing on any git
  subcommand mid-walk.

## [0.5.1]

### Changed

- Shared `hook-utils.sh` resynced with the fleet's new prerequisite-visibility
  helpers (jq-free notice emitters, once-per-session gate, jq gate). No
  behavior change for this plugin's guards: their documented jq fail-open with
  a stderr notice is unchanged.

## [0.5.0]

### Changed

- **Per-hook kill switches and tuning scalars migrated to native `userConfig`** (the
  fleet-wide kill-switch doctrine ruling). Each guard's toggle is now a `userConfig`
  boolean named `<guard>_enabled` (default `true`), read by the hooks through the
  native `CLAUDE_PLUGIN_OPTION_<KEY>` hook-process mirror; `cli-flag-verify`'s binary
  set and skip list are now the `cli_flag_verify_bins` / `cli_flag_verify_skip_bins`
  options. Configure interactively with `/plugin configure guardrails` or headless via
  `claude plugin install --config KEY=VALUE`.
- **BREAKING:** the `HOOK_<NAME>_ENABLED`, `HOOK_CLI_FLAG_VERIFY_BINS`, and
  `HOOK_CLI_FLAG_VERIFY_SKIP_BINS` environment variables are retired and no
  longer read. A consumer that set any of these in a
  settings `env` block must re-express the value as the matching `userConfig` option.
  Zero-config behavior is unchanged (all guards on, same defaults).
  Consumer-side telemetry through `HOOK_TELEMETRY_SINK` is unaffected.
