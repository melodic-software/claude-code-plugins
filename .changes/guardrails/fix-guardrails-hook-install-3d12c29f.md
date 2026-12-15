---
bump: patch
---

### Fixed

- `block-no-verify` now stops the Bash routes that install a git hook, which git would run on a later commit, merge or checkout with no permission check:
  - `-c core.hooksPath` (also `-ccore.hooksPath` and `--config-env`) on any git subcommand, not only `commit` and `push`. `-c core.hooksPath=/dev/null` still passes on a subcommand that runs no commit or push verification hook, such as `worktree add`, `checkout` or `rev-parse`, so the hooks' own git calls and the documented `worktree add` shapes keep working.
  - `-c` and `git config` writes of `hook.<name>.*` (config-based hooks), `include.path` and `includeIf.*.path`, and `git config --edit` (or `git config edit`), whose editor can write any key.
  - `GIT_CONFIG_KEY_<n>` naming one of those keys, `GIT_CONFIG_PARAMETERS` carrying one, and `GIT_CONFIG_GLOBAL` or `GIT_CONFIG_SYSTEM` set to anything but `/dev/null`, whether set by a prefix, `export`, `declare -x`, `env` or `$env:` in PowerShell.
  - Shell writes into a hooks directory (`.git/hooks/`, a bare repository's `hooks/`, `$(git rev-parse --git-common-dir)/hooks/`, or a relative path after `cd .git/hooks`) or into a git config file (`.git/config`, `config.worktree`, `~/.gitconfig`, `~/.config/git/config`): `>` and `>>` redirects, `tee`, `cp`, `mv`, `install`, `ln`, `rsync`, `chmod`, `dd of=`, `sed -i`, `curl -o` and `wget -O`.
- Reading hooks (`cat .git/hooks/pre-commit`, `ls .git/hooks`), `git config --get`, `git hook list` and `lefthook install` still pass.
