# Leftover sandboxes

How preflight fills `leftover_sandboxes` and `tmp_free`. `<tmp>` is `$TMPDIR`, else `/tmp`.

Probe read-only:

```bash
find <tmp> -type d -name 'claude-eval-*' -prune
find <tmp> -type d -name 'claude-eval-*' -prune -exec du -skc {} +
df -k <tmp>
```

The first `find`'s lines are the count, nested sandboxes included (`-prune` stops it descending
into a sandbox), the sum of the `du` `total` lines is the size, and `df` gives `tmp_free`. An
unreadable `<tmp>` reports `unknown`, never `0`. A permission error below it, such as another
user's directory, means a partial count: report it as `at least <n>`. A non-zero `du` exit or a
permission error means a partial total: report the size as `unknown` or `at least <total>`.

Preflight removes nothing, blocks on neither field, and prints no removal command. `<tmp>` can be
shared: two sessions running with the same `TMPDIR` each keep their sandboxes there, and a glob
over `<tmp>/claude-eval-*` deletes the other run's live or kept sandboxes too. Neither age nor the
absence of a `claude plugin eval` process tells them apart, since a kept sandbox has no process by
design while it waits for its `read`. When the count is above zero, print the count and size and
point at [Removing a read's sandboxes](#removing-a-reads-sandboxes): each run's owner removes its
own sandboxes by results file.

## Stale run roots

How preflight fills `stale_run_roots` on Linux and WSL2. A run root is a direct child of
`$HOME/.ev`, one per run ([SKILL.md, Run](../SKILL.md#run) step 3). A legacy run root is a
directory directly under `$HOME` whose name is `.ev` or `ev` followed by at least one more
character (`.ev-16626f-a`, `ev8635`, `eval-runs`), other than `$HOME/.ev`, left by runs from before
`$HOME/.ev` held them. A name outside those two prefixes, such as `e4`, is never one. A missing
`$HOME/.ev` and no legacy root report `0`. Probe read-only, the third and fourth commands once per
root the first two print:

```bash
find "$HOME/.ev/" -mindepth 1 -maxdepth 1 -type d -mmin +4320
find "$HOME/" -mindepth 1 -maxdepth 1 -type d \( -name '.ev?*' -o -name 'ev?*' \) -mmin +4320
find '<root>' -mindepth 1 -maxdepth 1 -type d -name 'claude-eval-*'
du -skc '<root>'
```

The first two commands' lines are the roots older than 3 days (4,320 minutes since the root last
gained or lost an entry), listed by path; `-type d` skips a symlink. A legacy root counts only when
the third command prints a line for it, since a matching directory with no `claude-eval-*`
sandbox directly inside it is not a run root. The sandbox count is the sum of the third command's lines over the counted
roots, the `claude-eval-*` sandboxes nested in them. The size and unreadable-path rules are the
ones above: a root `find` cannot read makes the sandbox count `unknown`, and a `sealed/` `du`
cannot enter makes the size `at least <total>`.

Preflight lists these roots and removes none of them. The next run's start removes each one
[Pruning stale run roots](#pruning-stale-run-roots) accepts; that check also reads every entry's
mtime under the root, so it keeps a listed root with a file changed within 3 days. It keeps a root that holds no
`claude-eval-*` sandbox, a run that stopped before its first case: remove that one by
[Removing a run root](#removing-a-run-root).

## Pruning stale run roots

Every run removes the run roots no run still uses before it creates its own
([SKILL.md, Run](../SKILL.md#run) step 3), so the sandboxes of a run that died before its closing
step do not stay forever:

```bash
python3 "<skill-dir>/scripts/prune-run-roots.py"
```

It checks every direct child of `$HOME/.ev` except the [Docker link swap](#docker-link-swap)'s
`.docker-link-swap.*` state files, and every legacy run root ([Stale run roots](#stale-run-roots)),
and removes one only when all of these hold:

- it is a directory, not a symlink, and its `realpath` is a direct child of the `realpath` of
  `$HOME/.ev`, or a legacy run root: a direct child of the `realpath` of `$HOME` named `.ev?*`
  or `ev?*` that is not the `realpath` of `$HOME/.ev`;
- it holds at least one `claude-eval-*` directory directly inside it, and an undotted (`ev?*`)
  legacy root holds nothing else directly inside it, so a user folder such as `~/evals` is kept;
- nothing in it changed for 3 days: neither the root nor any entry under it, read without
  following symlinks, has a newer mtime. A directory it cannot open, such as a mode-000 `sealed/`,
  counts by its own mtime. This is stricter than the age [Stale run roots](#stale-run-roots)
  reports by, which reads only the root's own mtime, so the prune can keep a root preflight lists,
  such as one whose `trace.jsonl` changed within 3 days, and prints `kept (changed within 3 days)`
  for it;
- no process has a file open under it or its working directory there, read from `/proc`. A
  `/proc` mount shows only the processes of the PID namespace that mounted it
  ([pid_namespaces(7)](https://man7.org/linux/man-pages/man7/pid_namespaces.7.html)), so a
  process outside it is invisible to this check, and so is another user's process whose `fd`
  links it may not read ([proc_pid_fd(5)](https://man7.org/linux/man-pages/man5/proc_pid_fd.5.html));
  the age rule still holds for both.

A `claude-eval-*` sandbox sitting directly in `$HOME/.ev` gets the same 3-day idle and open-file
rules. A loose file directly in `$HOME/.ev`, not a symlink and not a `.docker-link-swap*` state
file, is removed once it is older than 14 days and no process holds it open.

It removes a root the way [Removing a run root](#removing-a-run-root) does, `chmod 700` on each
`sealed/` included. A path given as an argument is checked by the same rules, so `$HOME/.ev`
itself and a path neither under it nor a legacy root are refused. Each path gets one line:
`removed`, `kept` or `refused` with its reason, or `left behind` with the error and exit 1. A
legacy entry that is a symlink, or a directory holding no `claude-eval-*` sandbox, is left,
and its line says what removing it by hand takes. Exit 2 removes nothing: `$HOME` or `$HOME/.ev`
resolves to `/`, `/tmp`, `/var/tmp` or the system temp directory, or `/proc` cannot be read. On exit 1 or 2, print
the output for the user and go on with the run. A run kept for a later read is read before this
rule's age passes, or the next run removes it.

## Removing a read's sandboxes

A run this session made under a run root (Linux and WSL2) skips this section:
[SKILL.md, Run](../SKILL.md#run) step 5 removes the whole root by
[Removing a run root](#removing-a-run-root), its sandboxes included. A read of another session's
run-root results finds its sandboxes outside `<tmp>`, so the loop below skips them all: name their
run root for the user as a [stale run root](#stale-run-roots) would be named.

After the `read` action's promote line (SKILL.md, Reading the delta), or wherever the reading
stopped, remove the sandboxes the run in this file kept. First finish everything the traces are
needed for: the spot-read, the trace evidence an INVALID cause needs for its fix, and whether a
without-arm trace loads a large skill (the Cost anchor). A relative `tracePath` resolves against
the JSON file's directory. Its sandbox is the nearest directory named `claude-eval-*`, the path
itself or an ancestor ([Record](#record)). The JSON file is untrusted input: a checked-in sample or
a downloaded artifact can name any path. Collect the distinct sandboxes that still exist and keep
one for removal only when all of these hold:

- the `tracePath` has no `..` segment and is the sandbox's `out/trace.jsonl`;
- the sandbox is not a symlink, and its `realpath` is a direct child of the `realpath` of `<tmp>`
  (`$TMPDIR`, else `/tmp`, as above); a sandbox under any other directory, a run made with a
  different `TMPDIR` included, is not removed;
- the sandbox holds `out/` and `sealed/` directories;
- the path holds no `'` and no control character, so it goes inside single quotes literally.

List every other candidate for the user with the condition it failed, and remove nothing for it.
Remove exactly the kept ones by literal path, each single-quoted. The loop checks the symlink,
location, name and layout conditions again itself, so it confines `chmod -R`, and the `ok:` lines
the removal acts on, to layout-bearing `claude-eval-*` directories directly under `<tmp>`. It does
not check the other conditions again (the `tracePath` segments, that the sandbox is the one the
`tracePath` names, the quoting), and a concurrent run's `--keep-temp` sandbox passes it, so picking
the right sandboxes remains the selection step's job. It opens the sandbox directory before the
layout test, since a kept sandbox can be one the test cannot read, and it prints each skipped path
with the reason:

```bash
t=$(realpath "${TMPDIR:-/tmp}"); for d in '<sandbox>' '<sandbox>'; do r=$(realpath "$d"); if [ -L "$d" ] || [ ! -d "$d" ] || [ "$(dirname "$r")" != "$t" ]; then echo "skipped (not a directory directly under $t): $d"; continue; fi; case $(basename "$r") in claude-eval-*) ;; *) echo "skipped (not named claude-eval-*): $d"; continue;; esac; if ! chmod u+rwx "$r"; then echo "skipped (chmod cannot open it): $d"; continue; fi; if [ ! -d "$r/out" ] || [ ! -d "$r/sealed" ]; then echo "skipped (no out/ and sealed/): $d"; continue; fi; chmod 700 "$r/sealed"; chmod -R u+rwx "$r" && echo "ok: $r"; done
```

Then remove each path the loop printed after `ok:` with its own call, `rm -rf '<path>'`, the literal
path single-quoted, one path per call, so the delete names a path a reader and a delete guard can
check instead of a loop variable. A `chmod cannot open it` skip is a path left behind that needs the
`sudo rm -rf` fallback below; any other skip is a deliberate refusal, so remove nothing for it. A
path printed `ok:` that still exists after its `rm -rf`, or one the loop printed neither as `ok:` nor
as skipped, was left behind too. Remove nothing else: never a glob over
`<tmp>/claude-eval-*`, which also holds other runs' sandboxes, and nothing for a `tracePath` with
no `claude-eval-*` directory on it. A run
without `--keep-temp` has none left to remove; say so. When the removal is refused (a declined
prompt, a denied command, a path left behind), print that command with the remaining paths for
the user to run, and note that a directory `chmod` cannot enter still needs `sudo rm -rf`.
Preflight's `leftover_sandboxes` count stays the backstop for a run that never reached a read. A
run that wrote no results file has no `tracePath`s to select by: its sandboxes stay until the
session that owns them names them by literal path in the loop above. Preflight never picks them.

A later read of the same file finds its traces gone: the gate's unresolved-trace INVALID then comes
from this removal, not the run. Say so and report the earlier read's verdict if it is known; do not
prescribe a rerun for that reason alone. The same holds after [Removing a run root](#removing-a-run-root).

## Removing a run root

[SKILL.md, Run](../SKILL.md#run) step 5 removes the run directory step 3 created,
`$HOME/.ev/<short-run-id>`, by the literal path `mktemp` printed, which needs no results file.
First finish everything the traces are needed for, the list that opens the read's removal in
[Removing a read's sandboxes](#removing-a-reads-sandboxes). A session that ended before that step
leaves the root for `stale_run_roots` ([Stale run roots](#stale-run-roots)) to list and a later
run's start to remove ([Pruning stale run roots](#pruning-stale-run-roots)). The loop acts
on a path only when all of these hold, and prints every other one with the reason:

- it is a directory and not a symlink;
- its `realpath` is a direct child of the `realpath` of `$HOME/.ev`;
- it holds at least one `claude-eval-*` directory.

The path holds no `'` and no control character, since it goes inside single quotes. Each sandbox in
the root gets the same handling as the loop in [Removing a read's sandboxes](#removing-a-reads-sandboxes):
`chmod u+rwx` on the sandbox, `chmod 700` on its `sealed/`, then `chmod -R u+rwx` on the root, which
the loop prints as `ok: <path>`. Then remove that root with its own call, `rm -rf '<path>'`, the
literal path single-quoted. A `claude-eval-*` entry that is a symlink is not opened; `rm -rf`
removes the link, not its target.

```bash
e=$(realpath "$HOME/.ev"); for d in '<run-root>'; do d=${d%/}; r=$(realpath "$d"); if [ -L "$d" ] || [ ! -d "$d" ] || [ "$(dirname "$r")" != "$e" ]; then echo "skipped (not a directory directly under $e): $d"; continue; fi; if ! chmod u+rwx "$r"; then echo "skipped (chmod cannot open it): $d"; continue; fi; if [ -z "$(find "$r" -mindepth 1 -maxdepth 1 -type d -name 'claude-eval-*' -print -quit)" ]; then echo "skipped (holds no claude-eval-* sandbox): $d"; continue; fi; find "$r" -mindepth 1 -maxdepth 1 -type d -name 'claude-eval-*' -exec chmod u+rwx {} \; -exec sh -c '[ ! -d "$1/sealed" ] || chmod 700 "$1/sealed"' sh {} \;; chmod -R u+rwx "$r" && echo "ok: $r"; done
```

Then check each path. A `not a directory directly under` skip is a deliberate refusal: remove
nothing for it. A `chmod cannot open it` skip, a path printed `ok:` that still exists after its
`rm -rf`, or one the loop printed neither as `ok:` nor as skipped, was left behind: print the loop
with it for the user, and note that a directory `chmod` cannot enter still needs `sudo rm -rf`. A
`holds no claude-eval-* sandbox` skip is a run
that stopped before its first case started: `rmdir '<run-root>'` removes it when it is empty;
otherwise list its contents for the user and remove nothing. Never remove `$HOME/.ev` itself or a
glob over its children, which holds other runs' roots.

## Sandbox start

A run under the default `<tmp>`, or under a long `$TMPDIR`, can end with no session or no shell:
the validity gate's `session started` check fails it as a harness failure. Rerun with `TMPDIR` set
to the per-run path `$HOME/.ev/<short-run-id>` ([SKILL.md, Run](../SKILL.md#run) step 3), which
must be at most 24 characters; preflight's `eval_tmpdir` field refuses a longer one before any
spend.

Why 24: on Linux the shell sandbox starts two socat bridges whose Unix sockets are named
`claude-http-<16 hex>.sock` and `claude-socks-<16 hex>.sock` in the process's temp directory, and a
socket path holds at most 107 bytes plus its terminating null. Under `plugin eval` the session's
temp directories sit inside the run's `<dir>/claude-eval-*` sandbox (a probe saw
`<dir>/claude-eval-*/tmp/claude-<uid>/`), so the socket path is `<dir>` plus that nesting plus the
socket name. Neither the nesting nor the `claude-eval-*` name length is documented, so the bound is
the measured one, not the failure point: on a WSL2 host on 2026-10-31, a 63-character `<dir>`
failed every Bash call with `Sandbox is required but failed to initialize: Failed to create bridge
sockets after 5 attempts`, and a 24-character `<dir>` with the same case and tree ran Bash and
scored.

Under a `TMPDIR` in `/tmp`, the workspace `.git` and the session tmp are also read-only to Bash,
and by the run's settings the whole `TMPDIR` is, so a case that writes there fails even when its
sandbox starts: [records.md, Sandbox and credential store](records.md#sandbox-and-credential-store).
A `TMPDIR` outside the system temp directory avoids that too.

- **Pointer:** [anthropics/claude-code#104631](https://github.com/anthropics/claude-code/issues/104631)
  for the default temp directory (the cause is the reporter's attribution); for a long `$TMPDIR`,
  correlate with the socket path limit in [unix(7)](https://man7.org/linux/man-pages/man7/unix.7.html),
  which no upstream source names as the cause. The socket names and the `Failed to create bridge
  sockets after <n> attempts` error are in `initializeLinuxNetworkBridge` in
  [sandbox-runtime's `linux-sandbox-utils.ts`](https://github.com/anthropic-experimental/sandbox-runtime/blob/main/src/sandbox/linux-sandbox-utils.ts).
  Probes on Claude Code 2.1.310 are in
  [#9514](https://github.com/melodic-software/claude-code-plugins/issues/9514#issuecomment-6400874417)
  (the session temp directory inside the sandbox) and
  [#9611](https://github.com/melodic-software/claude-code-plugins/issues/9611); the 63- and
  24-character pair is in [#11740](https://github.com/melodic-software/claude-code-plugins/issues/11740).
- **As of:** 2026-10-31.
- **Recheck when:** either upstream issue closes, a release note touches `plugin eval` sandbox
  paths or `TMPDIR`, sandbox-runtime renames its bridge sockets, or a `<dir>` of 24 characters or
  fewer fails with the bridge-socket error.

## Auto memory

A case whose prompt invites saving state (a pause, a handoff) runs with auto memory off. Otherwise the
no-plugin arm can write its notes to auto memory, the run denies that write, and the validity gate
counts the denial, since it never sets aside a write in the config directory
([reading-results.md](reading-results.md)). Such a case names `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1`
in its description, and [SKILL.md, Run](../SKILL.md#run) step 3 adds it to the CLI's `env` prefix,
so it applies to every case of that run. Set it in the shell that launches the run, never in the
case's own `env` field, whose accepted keys the docs row below defines.

- **Pointer:** the `env` row of
  <https://code.claude.com/docs/en/plugin-evals#prompt-md-fields> for what a run inherits from the
  shell and what a case's `env` accepts, and
  <https://code.claude.com/docs/en/memory#enable-or-disable-auto-memory> for the variable. Probe:
  `ho-wip-commit-on-pause` in [#7296](https://github.com/melodic-software/claude-code-plugins/issues/7296):
  its no-plugin runs were denied an auto-memory write in all three runs with auto memory on, and
  in none with it off.
- **As of:** 2026-11-04.
- **Recheck when:** either section changes, or a release note gives `plugin eval` runs their own
  auto-memory setting.

## Docker link swap

On WSL2, for every eval that grants `Bash`, run the swap without asking when all three hold:
`DOCKER_CONFIG` is unset, every link (or `~/.docker` itself) points under `/mnt/`, and no link
target holds a `tls/` directory (the Windows contexts store's TLS keys; `docker-links.py` refuses
with exit 2 and names it). Say in the run report that the swap ran. `run` passes the command's exit
code through, so a refused swap is told apart by its stderr line `docker-links: refused:`. The
owner decided on 2026-11-05 to run the swap without asking when all three conditions hold. When
any condition fails, refuse and name the links. The Docker behavior behind the decision is in
[Record](#record).

Wrap the run step's CLI command, unchanged:

```bash
python3 "<skill-dir>/scripts/docker-links.py" run -- env TMPDIR=<dir> claude plugin eval …
```

`<dir>` is the run step's directory, `$HOME/.ev/<short-run-id>`, at most 24 characters. A longer
one is untested, and at 63 characters no run started a shell sandbox
([Sandbox start](#sandbox-start)). The root stays on disk under `$HOME`, not `/run/user/<uid>`: that
is a small tmpfs that kept `--keep-temp` sandboxes can fill, which fails every eval on the host
with ENOSPC and breaks the session sockets stored there.

It changes `~/.docker` outside the repository, and only for the run. It replaces
every link the preflight's `find` lists, or `~/.docker` when that is itself a link, with a copy of
its target, runs the command, and puts the links back when the command exits, fails, or is
interrupted. Anything written into the copies is discarded. A dangling link, whose target does
not exist, is removed for the run and recreated with the same target after. Overlapping runs on one machine share one swap, and the last to exit restores. A
run killed before it could restore (`~/.ev/.docker-link-swap.json` names no live run) is put back
by the next run's start, or by `docker-links.py restore`, which refuses while a live run still
holds the copies. The manifest and its lock file `~/.ev/.docker-link-swap.lock` stay out of the
home root; `~/.ev` is created with mode 700 when missing. A manifest an earlier version left at
`~/.docker-link-swap.json` is moved under `~/.ev` and restored the same way, and the old
`~/.docker-link-swap.lock` is then removed; a manifest at both paths is refused with exit 2, for a
restore by hand. Never edit, move or delete the links any other way, and never repoint
`DOCKER_CONFIG`. A plugin in this repository's
own checkout still meets the linked-worktree refusal after the swap; take that route from the hub
as well. Why every link and not a list of names: [records.md](records.md#sandbox-and-credential-store).

## Record

- **Pointer:** the `--keep-temp` row of <https://code.claude.com/docs/en/plugin-evals#command-options>
  documents a per-run sandbox directory but not its name or location. The `claude-eval-*` name in
  the temp directory, the read-only `sealed/`, `out/` and `config/` subdirectories, and the
  `sealed/` directories only `sudo` could remove come from an observation on a WSL2 host on
  2026-10-13 (569 directories after about an hour of runs, issue #7431), and match the sandbox
  paths in `plugins/testing/evals/sandbox-probe-plain/samples/echo-printed.json`. The mode-000
  `sealed/` that refused `chmod -R u+w` and yielded to a per-sandbox `chmod 700` (the loop in
  [Removing a read's sandboxes](#removing-a-reads-sandboxes)) comes from a
  WSL2 host on Claude Code 2.1.309 on 2026-10-23 (issue #9414). A kept run's `tracePath` lies
  inside its `claude-eval-*` sandbox, as the `read` action's removal assumes; the validity gate
  reads it as the sandbox's `out/trace.jsonl` (`scripts/run-validity.py`).
- **As of:** 2026-10-23.
- **Recheck when:** a `--keep-temp` run prints a sandbox path outside `<tmp>/claude-eval-*` or a
  `tracePath` with no `claude-eval-*` directory on it, the docs name the sandbox directory, or a
  release note says runs remove their sandboxes.

- **Pointer:** the Docker link swap's no-ask rule rests on two Docker Desktop behaviors. First,
  its WSL integration writes the `~/.docker` links into `/mnt/c` again at startup, over whatever
  is there ([docker/for-win#11668](https://github.com/docker/for-win/issues/11668)), so a
  one-time host fix does not last. Second, the WSL-side CLI uses the `default` context on the
  integration's unix socket, and the Windows contexts behind the link are npipe endpoints it
  cannot dial (`docker context ls` on a WSL2 host). Docker's
  [WSL 2 backend](https://docs.docker.com/desktop/features/wsl/) page covers the integration but
  not the links.
- **Recheck when:** Docker Desktop's WSL integration changes how it writes `~/.docker`, or the
  WSL CLI's default context changes.
