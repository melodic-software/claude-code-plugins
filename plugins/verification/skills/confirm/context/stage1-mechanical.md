# confirm: Stage 1 direct-run mechanical rules

When the `toolchain` plugin is not enabled (or when checking direct-run counting, lockfile-install,
ecosystem `requires` probe, or skip-classification rules), run project build, test, and lint
commands directly and name `claude plugin enable toolchain` (or installing `toolchain` first if
missing) in the report. Apply these rules before the Stage 1 gate order in [SKILL.md](../SKILL.md):

- **Syntax-only and failed-to-start:** syntax-only or failed-to-start commands are never passes.
- **Missing dependencies:** unattended runs (`--unattended`, `CLAUDE_CODE_REMOTE`, `claude -p`,
  loop) install nothing and report `skip (dependencies missing: unattended run)`. Attended runs may
  install only from lockfile without scripts via `npm ci --ignore-scripts`, `uv sync --frozen --no-build --no-install-local` ([uv --no-build](https://docs.astral.sh/uv/reference/cli/#uv-sync--no-build), [--no-install-local](https://docs.astral.sh/uv/reference/cli/#uv-sync--no-install-local)), or `dotnet restore --locked-mode` (no `sudo`; never install tools or declared prerequisites; any other package manager installs nothing and is reported as `skip (dependencies missing)`; stop as `STOPPED` if `git status`/`git diff --binary` changes). <!-- portability-ok: R2/R6 vetted lockfile install allowlist and toolchain ecosystem filter -->
- **Ecosystem `requires` probes** (`lib/references/ecosystem-commands.md#command-prerequisites`):
  an unmet single-condition `opt-in` skips without probing; otherwise run each probe (30s timeout,
  `$REPO_ROOT` substituted) after PATH/opt-in checks (under `run-from: ecosystem`, run the command
  at locations where every probe passed); any failure/timeout -> skip command at that location with
  `skip (prerequisite missing: <names>)` + `hint`, never run hint, install the prerequisite, or run
  the gated command.
  Append `; echo $?` to each probe and judge by that code: `test -f` fails silently.
  Read `opt-in` and `requires` from the layered record:
  `automation.json#conventions.ecosystems.<ecosystem>`, else `docs/conventions/ecosystems/<ecosystem>.yaml`,
  over the organization's record, key by key, where the org record alone is a record. Find it with
  `bash "<plugin-root>/reference/ecosystem-org-record.sh" <ecosystem>`, which prints its path as
  the second tab-separated column.
- **Skip classification and edge cases:** name every skip + reason. Missing/old tool
  (`skip (unsupported: ...)`), missing deps, or missing prerequisite = environment skip; opt-out/N/A
  is not. Edge cases: `/verification:confirm all` with no git changes still runs Stage 1 across
  every ecosystem; a changed file outside any known ecosystem is skipped in Stage 1 with a note
  while Stage 2 still assesses intent match.
