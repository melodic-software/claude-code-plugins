---
bump: patch
---

### Fixed

- `block-no-verify` now stops the Bash routes that install a git hook, which git would run on a later commit, merge or checkout with no permission check:
  - `-c core.hooksPath` (also `-ccore.hooksPath` and `--config-env`) on any git subcommand, not only `commit` and `push`. `-c core.hooksPath=/dev/null` still passes on a fixed list of read and checkout subcommands (`rev-parse`, `check-ignore`, `worktree`, `checkout`, `status` and similar), so the hooks' own git calls and the documented `worktree add` shapes keep working, while an alias or `submodule foreach` cannot reach a commit with hooks off.
  - `-c`, `git clone -c`/`--config` and `git config` writes of `hook.<name>.*` (config-based hooks), `include.path`, `includeIf.*.path`, `init.templateDir` and a non-boolean `core.fsmonitor`, or of a key named through an expansion; `git config --edit` (or `git config edit`), whose editor can write any key; `git config --rename-section` into `core`, `hook`, `include`, `includeIf` or `init`; and `git init` or `git clone` with `--template`.
  - `GIT_CONFIG_KEY_<n>` naming one of those keys or built from a variable, `GIT_CONFIG_PARAMETERS` carrying one, `GIT_TEMPLATE_DIR`, and `GIT_CONFIG_GLOBAL` or `GIT_CONFIG_SYSTEM` set to anything but `/dev/null`, whether set by a prefix, `export`, `declare -x`, `env` or `$env:` in PowerShell.
  - Shell writes into a hooks directory (`.git/hooks/`, a bare repository's `hooks/`, `$(git rev-parse --git-common-dir)/hooks/`) or into a git config file (`.git/config`, `config.worktree`, `~/.gitconfig`, `~/.config/git/config`): `>`, `>>` and `>&file` redirects, `tee`, `cp`, `mv`, `install`, `ln` (and a link to a hooks directory or config file), `rsync`, `chmod`, `dd of=`, `sed -i`, `curl -o`, `--output-dir` and `-O`, `wget -O` and `-P`, `tar -C` and `unzip -d`, with bundled short flags, options after the operands and a `timeout` prefix. Relative targets resolve through earlier `cd` and `pushd`, a directory destination through the names copied into it, and a glob or brace target near `git` or `hook` fails closed.
- Reading hooks (`cat .git/hooks/pre-commit`, `ls .git/hooks`), `git config --get`, `git hook list`, `lefthook install`, and writes to a project's own `hooks/` folders (`plugins/*/hooks/`, `src/hooks/`) still pass.
