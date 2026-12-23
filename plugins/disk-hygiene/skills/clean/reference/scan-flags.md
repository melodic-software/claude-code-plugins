# Scan flag detail

Flag-by-flag behavior of the `scan` flags `--quiet`, `--root-children` with `--root-child`,
`--sizes-only`, and `--in-flight-refs`, plus the inventory flag `--deep` and the policy-rule age
window, for `/disk-hygiene:clean`. The parse contract, the rejection rules, and the
confirmation gate stay in [SKILL.md](../SKILL.md#arguments-and-boundaries).

## `--quiet`

`--quiet` shapes the scan's stdout and nothing else: it omits `children_rollup`, prints
`truncated_paths` as a count instead of the list, prints `truncation_reasons` as a per-reason tally
instead of a path map, and shortens the closing note, leaving every
counter, byte total, error and policy source in place. The snapshot file carries the rollup, the
truncated-path list and each path's reason in full in both modes, so read per-child detail and the coverage gaps there and
pass `--quiet` whenever the run only needs the frontier summary. `truncation_reasons` covers every
unwalked path, including a directory whose scan failed (`scan-error`, also listed in `errors`), which
`truncated_paths` omits, and every sibling a `--root-children` run left unselected
(`root-child-unselected`), so the tally can sum to more than the `truncated_paths` count.

## `--root-children` and `--root-child`

`--root-children` is the only way to address an OS-managed volume root (for example `C:\` or `/`):
it never walks that root recursively. The same flags also select immediate children of any other
target, so after a depth-1 home audit the operator can re-inventory the approved directories and
loose files in one snapshot without walking the rest of the home. Without `--root-child` names the engine returns
`root-children-selection-required` listing admitted immediate children. On every volume root, an
OS-managed one or a non-OS one such as a Windows Dev Drive, the strict ladder applies: OS-owned
(including `System Volume Information` and `$Recycle.Bin`), hidden, dot-prefixed, `$`-prefixed,
system, reparse, mount, protected-shell-folder, and non-regular types are withheld, and regular
files use the same admission ladder as directories. Only a target that is not a volume root, such
as a home directory, gets the relaxed listing: hidden and volume-OS-named children stay
selectable so approved home children can be named. Every target admits regular files and
directories through the same link, cloud-placeholder, virtual-disk, protected-name and mount checks,
and withholds other types as `not-regular-file-or-directory`; a selected file then gets the same
scan, preview and apply checks as a directory. With one or
more explicit `--root-child <name>` flags, after the human clears the confirmation gate's
root-children row, it audits only those admitted children into one snapshot. A general "clean
everything" is not selection.

A mount point that is not a volume root (a tmpfs `/tmp` on WSL) is refused as a target, and the
refusal's `hint` names `--root-children`. With that flag and no `--root-child`, the engine lists the
mount's immediate children under the strict ladder (loose files admitted, nested mounts withheld as
`nested-mount-point`), sets `mount_point_target: true`, and walks nothing. Under `--quiet` the full
listing goes to the `--output` path (`listing_path`) and stdout carries `admitted_kinds` and the
withheld-reason counts. A `--root-child` selection on a mount point is refused: scan an admitted
child directory as its own target. No snapshot of a mount-point target exists, so no entry reaches
preview or removal from this listing.

## `--deep`

`--deep` selects the deep mode of the read-only `inventory` subcommand: every level of the target
is listed with bottom-up directory sizes instead of only its immediate children. It is the default
when the target is the user's home directory, so a bare `/disk-hygiene:clean ~` runs the deep
inventory before any `scan`, and the flag matters for any other target. The skill runs `inventory`
only for a home directory or with `--deep`; the engine's immediate-children listing is for a direct
call. It is not a `scan` flag: it takes no `--max-depth`, snapshot or entry cap, and it produces a
JSONL report that `preview` and `apply` refuse. The gates are unchanged:
[safety-model.md](safety-model.md#deep-inventory-is-report-only).

Every `KEEP` row needs a specific reason: who produced the entry and what still uses it. The
validator always fails an empty reason. It fails a reason that is only a category phrase
("tool-managed", "OS-owned", "managed by `<tool>`") unless the phrase names the tool ("managed by
`<tool>`") and `evidence` shows that tool still references the entry.

Rows stream to `<data-root>/inventory/inventory-<stamp>.jsonl` with no entry cap, beside a `.json`
summary (`deep-inventory-report`; status `inventory-failed` and exit 5 when the validator rejects a
row). A run that passes validation keeps the newest three `.jsonl` reports, each with its `.json`,
and deletes older pairs. A partial named with its writer's PID is removed when the walk stops, SIGTERM included, or
on the next run once that PID is gone. The shared listing schema is defined in
`scripts/deep_inventory.py`: one row per entry with the columns `name`, `ext`, `size`, `mtime`,
`owner`, `producer`, `category`, `disposition`
(`KEEP`, `CANDIDATE`, `UNKNOWN`), `reason`, and `evidence`. A directory's `size` is the sum of the
files beneath it. Named categories: `superseded-version` (sibling entries, directories or files,
under a parent that holds two or more dotted version names), `plugin-cache-version` (cache versions
no installed plugin references), `tmp-producer` (`/tmp` entries by producer prefix),
`transcript-dir` (project transcript directories whose source path is gone), `dangling-symlink`,
and `not-walked` (an unreadable subtree, or a mount point including a bind mount, one `UNKNOWN`
row). Every other entry is `unclassified`. Bind mounts come from `/proc/self/mountinfo`; when that
cannot be read the summary carries the reason in `mount_state_error` (otherwise null) and only a
mount on another device is skipped. Without `--deep`, each immediate child's size is summed under
the same rules: a mount, unreadable entry or bounded store beneath it still gets its own row.

A known-large store (a package cache, a tool's per-project data) is never listed entry by entry:
each directory the effective policy's `inventory_bounded_stores` names is one row with a
`coverage` field, its size summed under an entry budget (`STORE_ENTRY_BUDGET` per store and
`BOUNDED_ENTRY_BUDGET` across all of them, in `scripts/deep_inventory.py`). A store a classifier
recognizes keeps its category and disposition; any other is `bounded-store`, `UNKNOWN`.
`coverage.size_is_lower_bound` is true when the budget ran out or part of the store could not be
read (`incomplete_reason`). The summary lists these rows largest first in `bounded_rows` (capped,
`bounded_rows_truncated`), counts them in `bounded_row_count` and `bounded_lower_bound_count`, and
sets `fully_inventoried` false whenever a bounded or `not-walked` row exists or mount state was
unreadable: report those as coverage gaps, never as clean or empty. The baseline policy lists
well-known tool stores at their default home-relative locations; a policy layer appends more with
`additional_inventory_bounded_stores` ([overlay schema](policy-overlay.schema.json)), passed to
`inventory` with the same `--policy`, `--user-policy` and `--project-dir` flags `scan` takes. A
glob is home-relative unless absolute, and `*` matches one path segment. A target that is a store
or sits inside one is walked in full.

`superseded-version` keeps the newest version (a release outranks its own prerelease), a version a
running process executes, and a version a symlink points at, read from the symlinks beside the
versions, in their parent directory, and in `~/.local/bin` and `~/bin`. A version chosen by a file
rather than a symlink (an nvm alias, `.tool-versions`) is not seen, so its row can be a
`CANDIDATE` for a version that is in use.

`plugin-cache-version` candidates carry the `.orphaned_at` marker age and whether it is past the
sweep window (`ORPHAN_SWEEP_DAYS` in `lib/plugin_cache_versions.py`), in `evidence` and in the reason,
so a version Claude Code removes itself reads differently from one it has not.

`tmp-producer` covers the entries of `/tmp` itself, not `$TMPDIR`, and produces rows only when the
target is `/tmp` or contains it, so a home inventory has none: run `--deep /tmp` as its own
target. It runs only where `/tmp` is an ordinary directory a target can name (Linux): macOS rejects
`/tmp` (a link) and `/private/tmp` (an OS-managed root), so the category has no rows there.

`superseded-version` and `tmp-producer` also keep an entry a running process uses (its executable,
working directory or an open file; another user's process is not readable, so its use is not seen);
where `/proc`
cannot be read (macOS, Windows), a row that would be a `CANDIDATE` on that basis is `UNKNOWN`,
because nothing checked the process table. Other read-only listings that
need the same columns reuse this schema instead of defining their own
([#5214](https://github.com/melodic-software/claude-code-plugins/issues/5214),
[#4006](https://github.com/melodic-software/claude-code-plugins/issues/4006)); their scope stays
their own.

## `--sizes-only`

`--sizes-only` goes through the same large-scan gate as an ordinary unbounded walk: a known-large
root returns `large-target-confirmation-required` without `--max-depth` or `--confirmed-large-scan`.
It does not stop at VCS or protected directories: it sums through them, read-only, for exact totals,
and keeps no per-path entries. It has no entry cap. The snapshot carries `inventory_mode: sizes-only`
and `rollup_precision: exact` when every subtree was walked; a depth cut, a directory that failed to
scan, or a mount-state error marks `rollup_precision: partial`.

When an inventory scan hits the entry cap, the error lists the top five top-level children by entry
count so far. The child still being walked is a lower bound, and children not yet reached are not
counted. Size candidates with `--sizes-only`, then rerun with `--root-children --root-child <name>`
on bounded children or with `--max-depth`.

## `--in-flight-refs`

`--in-flight-refs <file>` lists paths that open work still points at. An entry at, under, or holding a
listed path is unticked, keeps its tier, is never `preselected`, and carries `in_flight_reason`,
whether or not a policy rule matched it. A hit is a reason for caution, not proof, and never changes a
tier. The engine makes no network call, so the skill collects the references first.

Before the scan, dispatch a read-only subagent. It searches open issues and PRs (`gh search issues`
and `gh search prs`, `--state open`) for the target's absolute path, and reads the session-flow
handoff save-points in `<memory_dir>/handoffs/` for it. The skill-frontmatter belt does not apply
inside a subagent ([SKILL.md](../SKILL.md#1-create-a-read-only-snapshot)). It returns
`{path, reason}` pairs: `path` absolute, `reason` naming the reference ("referenced by PR #123",
"referenced by handoff `<file>`"). The parent writes them as
`{"references": [{"path": "...", "reason": "..."}]}` to `<run-dir>/in-flight-refs.json` and passes
`--in-flight-refs`; any other field, or a relative path, fails the scan. When `gh` is unavailable or
not authenticated, scan without the flag and say in the report that open issues and PRs were not
checked.

## Rule age window

A rule with `min_age_days` leaves an entry touched inside the window unticked, with `in_flight_reason`
shown. `min_age_basis` picks the timestamp the window is measured from: `mtime` (the default),
`atime`, or `ctime`. `atime` can be unreliable under `noatime` or `relatime` mounts. A directory is as
new as its newest inventoried descendant; incomplete coverage (not-walked, depth-cut, scan error)
counts as in-flight.

`ctime` is whatever Python's `st_ctime_ns` reports, so read a `ctime` window, on Windows above all,
as the running interpreter defines that field, and as a value that can change meaning when the
interpreter does. What it holds on each platform, and any planned change: the
[`os.stat_result` entry](https://docs.python.org/3/library/os.html#os.stat_result).

## Coverage and hint fields

`truncation_reasons` maps every unwalked path to `vcs-boundary`, `protected`, `depth-cut`,
`scan-error` or `root-child-unselected`, as a tally under `--quiet`. A directory whose scan failed is
in it as `scan-error` and in `errors`, and an unselected `--root-children` sibling is in it and in
neither `truncated_paths` nor the entries, so its keys can outnumber `truncated_paths`.

`target_logical_bytes` and `target_reclaimable_local_bytes` count walked subtrees only.
`totals_are_lower_bounds` is `true` on every scan that left any subtree unwalked and on every
`--root-children` scan, so read those totals as lower bounds then.

A hint may set `entry_types` (`file`, `directory`, `link`, `other`) to match only those entry kinds,
`link` being a symlink or reparse point; a hint that sets none matches every kind. The baseline
`*.tmp` and `*.lock` hints match files and links, so a directory such as `~/.codex/.tmp` is not
hinted. The scan does not probe processes, so a `common-lock-file` hint stays at confidence `low`
and whether the lock is stale is proven during investigation (step 2 of the skill).

A hint may also set `requires`: facts the matched entry must show (`zero_bytes`, `absent_siblings`,
`absent_children`, `unreferenced`; the [overlay schema](policy-overlay.schema.json) defines each).
A requirement that fails, or cannot be read, drops the hint, and the entry records why in
`unmet_hint_conditions`. Report that list beside a name that looks like a leftover and is not one,
such as a non-empty `.npmrc`. Checking a requirement lists no directory. What each baseline
home-root hint claims, and its source: [home-leftover-hints.md](home-leftover-hints.md).

Every entry also carries `review_rank`, and `scan-complete` carries `ranked_entries`,
`unranked_entries` and `entries_by_signal`, unchanged by `--quiet`. What each signal reads and why
an unranked entry has no position: [review ranking](safety-review-and-catalog.md#review-ranking).

The snapshot lists up to 200 sorted `empty_directory_paths` with `empty_directory_paths_truncated`;
`scan-complete` stdout carries only `empty_directory_count`.
