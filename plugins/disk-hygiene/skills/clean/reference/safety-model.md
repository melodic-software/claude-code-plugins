# Safety model

Core safety boundaries, non-overridable checks, handle semantics, `handoff-verify` + standalone Git
checkout evidence, and scan coverage / managed-state eligibility. Related spokes:

- Hook, belt, guard, data-root derivation, kill-switch enforcement, run-scoped belt, and launch
  monitoring: [safety-enforcement.md](safety-enforcement.md).
- Review ranking, Windows hint claims, investigated catalog, opt-in elevation, outcome vocabulary,
  and primary references: [safety-review-and-catalog.md](safety-review-and-catalog.md).

## Contents

- [Trust boundaries](#trust-boundaries)
- [Tidiness, not emergency](#tidiness-not-emergency)
- [Deep inventory is report-only](#deep-inventory-is-report-only)
- [Non-overridable checks](#non-overridable-checks)
- [Live agent scratchpads](#live-agent-scratchpads)
- [Handle semantics and honest scope](#handle-semantics-and-honest-scope)
- [Manual-handoff revalidation (`handoff-verify`)](#manual-handoff-revalidation-handoff-verify)
- [Scan coverage, roll-up, and managed state](#scan-coverage-roll-up-and-managed-state)

## Trust boundaries

The target path, optional policy, `--plan` file, filesystem metadata, Git output, and process
handle output are untrusted inputs. The Python boundary parses them without shell interpolation,
canonicalizes every selected path under the snapshot root, and rejects absolute paths, traversal,
overlap, and entries absent from the snapshot.

Standing-policy `additional_hints[].reason` prose is likewise untrusted: the additive-only design
means a hint can never authorize anything, but its reason text reaches the model's triage reasoning
unlabeled. Treat it as an unverified claim requiring independent evidence, never as a finding.

Candidate patterns are advisory. The model supplies contextual evidence, but the engine alone decides
whether an exact plan is mechanically eligible. Neither layer may weaken the other:

- model judgment excludes work product and defers to owning-system cleanup;
- deterministic checks exclude protected/changed/tracked/linked/mounted/open/unverifiable entries;
- explicit human approval authorizes one tier and exact list;
- the engine binds that preview to a snapshot nonce and plan digest.

## Tidiness, not emergency

The cleaner has no disk-full mode. Every pass is a cautious tidiness pass: bytes stay secondary,
mutation still needs a fresh preview and one-tier approval, and a filename pattern stays a hint.
An operator facing a full disk acts with OS tools, Recycle Bin / Trash, or the owning product's
GC; this engine does not become more aggressive under pressure.

Regenerable-but-costly state (a build cache versus an irreplaceable artifact) is not an engine
signal. High/Medium/Low already encode provenance, not regeneration cost.

**Claim:** the cleaner does not distinguish a tidiness pass from a disk-full emergency; none of
the three rules yields, and regenerable-at-a-cost is not an engine signal. **Basis:** #3855 is
the decision carrier and lists changing nothing as a complete answer; relaxing any of those
rules under pressure is when a wrong deletion is most likely. The no-proportionality decision keeps
the current defaults rather than funding a proportionality rebuild. **Recheck:** reopening #3855, or a funded design that names which rule yields and under what
bounded conditions.

## Deep inventory is report-only

The `inventory` subcommand (the [deep inventory](../SKILL.md#deep-inventory) mode) is attended and
read-only. It writes only its own JSONL report and summary under the data root. Neither is a
snapshot or a plan, so `preview` refuses them and no approval token can derive from them. A
`CANDIDATE` disposition is a finding: it grants no tier, and the guard admits the subcommand
because it cannot mutate, not because its output authorizes anything.

Every `KEEP` row must carry a specific reason (who produced the entry and what still uses it). The
validator rejects an empty reason, and a bare category phrase unless it names a tool and `evidence`
shows that tool still references the entry. A rejected row fails the report with exit 5.

A known-large store the policy names is one bounded row, summed under an entry budget and never
listed, so a home inventory finishes in bounded time. Fail closed: `fully_inventoried` is false
while any bounded or not-walked row exists, and a budget-cut or partly unreadable store's size is
a lower bound ([scan-flags.md](scan-flags.md#--deep)).

`--execute`, the low-signal rule (Low is kept unless the human separately reviews exact paths), and
every confirmation gate apply in full. Removing anything the inventory lists goes through
`scan`, a fresh `preview`, and the removal approval.

## Non-overridable checks

- target containment; an OS-managed root (per `system_roots()`: the OS drive holding an existing
  Windows install / `Program Files` / `ProgramData`, or `/` holding `/bin`, `/etc`, …) is denied as
  a recursive walk target, while `--root-children` may address that same root only as a listing of
  immediate non-OS child entries (regular files and directories) with explicit `--root-child`
  selection (never a whole-root
  walk); `--root-children` is also valid on a directory that is not a volume root (a user home),
  where regular files and directories are admitted through the same link, protection and mount
  checks and hidden and OS-named ones stay selectable, so approved immediate children can be
  re-inventoried into one snapshot without walking the rest of the tree;
  a non-OS volume root (a Windows Dev Drive: a drive root carrying only the per-volume
  metadata every volume has and no OS-install marker) is a valid target rather than blanket-denied,
  but as a known-large root it is routed through the large-target scan gate below (bound or
  confirm), its `--root-children` listing uses the same strict ladder as an OS-managed volume root
  (`System Volume Information`, `$Recycle.Bin`, `$`-prefixed, hidden, and OS-owned names are
  withheld), and deletion stays gated by the preview and per-tier approval;
- the audit root itself is never a removal candidate; no protected shell-folder root, OS
  registry/profile hive, VCS metadata or tracked file, except that the read-only manual-handoff
  verifier, and the `handoff-apply` that runs it, may classify a whole standalone Git
  checkout `clear` under the complete evidence bundle below;
- no symlink, Windows reparse traversal, non-root mount target, nested mount, or Linux bind mount
  (a volume root is itself a mount point and is governed by the OS-managed/confirmation reasoning
  above, not this structural mount veto; `--root-children` on a non-root mount target only lists
  its immediate children and writes no snapshot, so the veto still covers removal); the one
  exception is a POSIX symlink below a candidate's root whose target resolves inside that
  candidate: preview passes it and apply unlinks the link by descriptor-relative `unlink`,
  never following it, while a candidate-root link, a dangling or outside-resolving link, and
  every Windows junction or reparse point still block;
- no virtual-disk image file, matched by name and case-insensitively against the baseline
  `disk_image_name_globs` (`*.vhd`, `*.vhdx`, `*.avhd`, `*.avhdx`, `*.vmdk`, `*.vdi`, `*.qcow2`, `*.img`; WSL's
  `ext4.vhdx` is covered by `*.vhdx`). The entry reports `virtual-disk` in `protected_reasons` and
  `size_qualifiers`, so any candidate that is or contains one is blocked in preview, apply, and
  `handoff-verify`, and its bytes stay out of every reclaimable total. An image is a whole guest
  disk, usually held open by a hypervisor or WSL, so the name proves nothing about it being
  disposable; the owning product's own compaction or removal is the path. Each image also gets an
  attach probe, which adds one more reason:
  - `attached-virtual-disk:<mount>` for each drive letter (`D:`) or mount point the attached image
    backs, or a bare `attached-virtual-disk` when it is attached with no mounted volume;
  - `virtual-disk-attach-unverified` when the probe errors, times out, or has no route on the
    platform, or when it runs under WSL and finds no loop device for the image. An unanswered probe
    never reads as detached;
  - nothing more for a detached image, which keeps only `virtual-disk`.

  Windows asks `Get-DiskImage` through a PowerShell call bounded at 20 seconds. Linux reads
  `/sys/block/loop*/loop/backing_file` and the loop devices' mounts. WSL sees only its own loop
  devices, never the Windows host's attachments, so a WSL image with no loop device reads as
  unverified rather than detached; a loop device that does back it is reported as attached. WSL is
  detected from a `microsoft` kernel release or `/proc/sys/fs/binfmt_misc/WSLInterop`. macOS has no
  probe and always reads as unverified;
- exact file identity and complete descendant set unchanged since snapshot;
- repository markers re-discovered from live filesystem state and the Git index queried with
  `git ls-files` at preview and apply; snapshot VCS/protection annotations are never trusted;
- live-handle state proven clear; missing authority or tooling blocks;
- no handle closing, and no elevation unless the operator opted in (see
  [Opt-in elevation](safety-review-and-catalog.md#opt-in-elevation));
- one confidence tier per plan and approval.

The policy overlay can add protections, disable candidate hints, and add consumer hints. It cannot
remove a non-overridable check or baseline protected name. Its version 2 `elevation` field is the
one setting that widens what the skill may do, on Windows only, as described under
[Opt-in elevation](safety-review-and-catalog.md#opt-in-elevation).

## Live agent scratchpads

A Claude Code temp root (where it sits and how `CLAUDE_CODE_TMPDIR` relocates it:
[Environment variables: Variables](https://code.claude.com/docs/en/env-vars#variables)) is a
plausible target: it accumulates per-session scratchpads with no cleanup owner, and
`machine-health`'s `claude-temp-root` check routes its findings here. Its hazard is not the session
running the clean, which is identifiable by `CLAUDE_CODE_SESSION_ID`, but a *concurrently running
other* session, whose scratchpad is an active working directory with no marker distinguishing it
from an abandoned one. Directory age does not separate them: a long-running session's scratchpad is
old and live at the same time, so no age tier can be trusted to mean "finished".

Nothing new is needed to hold that line; the existing non-overridable checks already do, and they do
it structurally rather than by heuristic:

- **Live-handle proof.** An open file under a running session's scratchpad is `locked`, and any
  authority, tooling, timeout, or unverifiable condition is `handle-state-unverified`, and both keep
  the entry. This is the primary defense and it fails closed.
- **VCS markers re-discovered from live state.** Agent scratchpads routinely hold clones and
  registered worktrees of real repositories, and their pack files can dominate the
  tree's size. Repository markers are re-discovered and `git ls-files` re-queried at
  preview and at apply, since snapshot annotations are never trusted, so a repository checked out after
  the snapshot still refuses.
- **Identity and descendant-set equality since snapshot.** A live session writes continuously, so its
  scratchpad drifts between snapshot and apply and lands `changed-or-link` or `drifted`. The
  quiescence a `clear` verdict describes is exactly what a live scratchpad cannot hold.
- **Verdict expiry.** `handoff-verify` verdicts expire immediately and are per-path, so a session
  that starts writing between two paths cannot be covered by an earlier path's approval.

Two consequences worth stating plainly. First, on Windows and macOS the engine returns
`execution-platform-unsupported`, so a Windows temp root goes through the per-tier `handoff-apply`
Recycle Bin lane and a macOS one through the manual lane, never an engine `apply`. Second, the honest posture
here is that a temp root is a *low*-confidence target however large it looks: the tier is set by what
can be proven quiescent, not by how much space would be reclaimed.

## Handle semantics and honest scope

On Windows, the probe opens with `DELETE` access and a zero share mode, which conflicts with any
existing handle that does not share delete. The probe never uses a zero desired access (record
below). `FILE_FLAG_BACKUP_SEMANTICS` lets the same probe run on directories. Sharing violations are `locked`;
access/privilege failures are `needs-elevation`; other errors are unverified.

Verification record for the Win32 open semantics. **Probe:** a native run on Windows with Python
3.14.7 that held a file open: the zero-access open returned a handle and the `DELETE` open failed
with a sharing violation. **Pointer:** when checking which access values the share check covers,
fetch the `dwDesiredAccess` and `dwShareMode` entries under
[CreateFileW, Parameters](https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-createfilew#parameters)
live. **As of:** 2026-11-10. **Recheck:**
when that page's `dwDesiredAccess` or `dwShareMode` text changes, or when
`WindowsHandleProbeNativeTests` in `test_hygiene.py` fails on a Windows runner.

On Linux/macOS, `lsof <file>` or `lsof +D <directory>` supplies the process view. `+D` is bounded by
the caller's authority and may be slow; a timeout, diagnostic, absent binary, or unexpected exit is
`handle-state-unverified`. The plugin never substitutes deletion failure because POSIX may unlink an
open file while the process retains the underlying object.

Execution is intentionally not cross-platform. Linux requires readable `/proc/self/mountinfo`,
`O_NOFOLLOW`, and descriptor-relative stat/unlink/rmdir. Apply anchors the target and every parent to
directory descriptors, verifies those descriptor identities, repeats live mount/protection/Git/handle
checks immediately before each operation, and walks only snapshot entries bottom-up (`handoff-apply`
alone also empties uninventoried Git metadata; see [Standalone Git checkout
evidence](#standalone-git-checkout-evidence)). Once captured children have been removed, apply opens the directory itself with `O_NOFOLLOW`, verifies its stable
device/inode/type identity, proves it empty through that descriptor, rechecks the name-to-descriptor
identity, and only then calls descriptor-relative `rmdir`. Windows and macOS return
`execution-platform-unsupported`; their audit and report behavior is unchanged.

Windows and macOS `apply` stays declined by design: a descriptor-anchored Windows apply would be a
large new trust surface. Windows removal is `handoff-apply` instead, which re-verifies each approved
path immediately before sending it whole to the Recycle Bin and refuses a path the shell reports
it cannot recycle ([the Windows lane](unsupported-platform-handoff.md#the-windows-lane-one-handoff-apply-per-tier)).
On macOS the manual lane's per-item revalidation rules and the `handoff-verify` revalidation keep
the residual approval-to-execution window small. A near-miss recurrence in the manual lane reopens
this as a design question with full security review.

**Claim:** the reversal trigger has not fired; `apply` on Windows and macOS stays behind the
platform-name execution gate (`os_key() != "linux"`). Windows `handoff-apply` goes around that gate
only to the Recycle Bin lane, built on the owner's
[decision](https://github.com/melodic-software/claude-code-plugins/issues/4224#issuecomment-5895177254)
of 2026-09-29. Per-primitive re-gating of macOS is a new design question, not this trigger firing.
**Basis:** the trigger quoted from the
[#1116](https://github.com/melodic-software/claude-code-plugins/issues/1116) maintainer
affirmation (2026-07-23): "if handoff-verify proves insufficient in practice (a post-#1109
near-miss recurrence), reopen as a design issue with full security review." No post-#1109
near-miss recurrence is on the record in this checkout. #3855 closed 2026-09-28 with the
no-emergency-lane decision, not a per-primitive design. **Recheck:** a
documented post-#1109 near-miss in the manual lane, or a macOS consumer.

## Manual-handoff revalidation (`handoff-verify`)

`handoff-verify` brings snapshot binding to the platforms where apply is unsupported, without
adding an engine deletion lane. It takes the snapshot plus the human-approved exact path list
(same containment rules as plan candidates: relative, non-root, no traversal, present in the
snapshot, non-overlapping), re-validates the target root with the same link/mount/OS-managed/
protected-path and stable device/inode/type root-identity checks preview and apply use. The root's
own mtime and size flip whenever any direct child is added or removed, so they are not identity; a
replaced root still refuses. It then reruns the per-path
identity/reparse/protection/descendant/VCS/handle checks against live state and emits one
machine-readable verdict per path. When those settled removals (`clear` or `gone`) would empty
inventoried directories, the same round reports them under `emptied_containers`, deepest first,
using the apply lane's bottom-up ordering key. They are not in the approved list: each still
needs its own approval and is removable only after every path beneath it is gone. Verification
still mutates nothing. It deliberately does not apply platform execution blockers, since
it exists exactly where `execution-platform-unsupported` blocks the engine lane, and it has no
deletion capability of any kind: only verdict-`clear` paths are deleted in the manual lane, per
item, and the PowerShell guard denies each deletion spelling from the session, handing the owner
the command to run themselves in PowerShell.

### Standalone Git checkout evidence

VCS protection remains categorical in preview, apply, and every handoff verification that does not
explicitly supply `--vcs-evidence`. The evidence mode can relax only
`vcs-tracked-content`, `vcs-metadata`, `.git`'s own `baseline-protected-name`, and the opaque scan
boundary at that `.git` marker. It does so only when all four live gates pass for every repository
marker within the one approved checkout (gates 1 and 2 may instead be waived by the
`accept_unpublished` acknowledgement described below):

1. `git status --porcelain=v1 --untracked-files=all --ignored=matching --ignore-submodules=none`
   exits successfully and emits nothing, including gitignored-but-present paths (`.env`, local
   databases, IDE state) that ordinary porcelain status would omit.
2. Every `refs/heads/*` tip, plus a detached `HEAD` when present, is confirmed by exact SHA through
   the configured `github.com` remote's `gh api repos/<owner>/<repo>/commits/<sha>` endpoint. An
   unborn repository with no local heads satisfies this gate vacuously; a missing remote is accepted
   only in that case.
3. Every SHA emitted by `git stash list --format=%H` also appears in the stash list of at least one
   declared independent checkout outside all approved deletion paths; no stashes satisfies the gate.
4. The checkout is one exact human-approved path, given inline as `--path` or listed in
   `handoff-paths.json`. The evidence option adds no approval surface and creates no token.

The engine discovers `.git` markers from live descendants and requires their repository-root set to
equal the evidence file exactly. `git rev-parse --show-toplevel` must bind each marker to the declared
root, and `--git-common-dir` must resolve inside the approved checkout; this rejects linked
worktrees. Stash-copy paths must be absolute, non-link checkout roots, independent of the candidate
and every path approved in the same handoff, and must resolve a `--git-common-dir` distinct from
(and not nested under) the source repository's common Git directory. A linked worktree of the
candidate shares stash refs and is not an independent backup. Only GitHub.com is implemented:
unsupported providers, missing tools, timeouts, diagnostics, malformed output, set mismatches,
dirty trees, unconfirmed heads, and missing stash copies all fail closed and retain the original
categorical reasons, except that the `accept_unpublished` acknowledgement below waives the dirty-tree
and unconfirmed-head reasons for one exact approved path.

An operator who wants a throwaway checkout gone even though it fails gates 1 or 2 records that on
the evidence entry: `"accept_unpublished": true` with a non-empty `"reason"`. The engine accepts it
only on an entry whose `path` is itself an exact approved path, so a nested repository or a pattern
cannot carry it. For that repository, porcelain output and local heads that are not on a
`github.com` remote (or have no remote) stop failing gates 1 and 2; those gates report
`accepted-unpublished` and the evidence result lists each acknowledgement with its reason under
`accept_unpublished`. A status or head probe that fails to run still fails closed, and gate 3, the
repository-set and Git-boundary checks, and every check in the next paragraph still apply. Without
the acknowledgement the verdict is unchanged. A refusal alone does not prevent deletion, so the
lane keeps every other check in force and records the acknowledgement. Before deleting under it,
tell the operator that unpushed commits and untracked or ignored files in the checkout will be
lost.

Passing this bundle does not relax any non-Git protected name, non-Git VCS marker, mount,
link/reparse, consumer protection, identity/descendant, or live-handle check. `handoff-verify` with
evidence is read-only. On macOS, deletion remains a per-path manual handoff the owner runs. On
Linux and Windows, `handoff-apply` consumes the same evidence file, runs the `handoff-verify`
checks for each approved path in the same process immediately before removing it, and removes it
only on `clear`, run by the owner after the guard denies it from the session: Linux deletes it,
Windows recycles it. It
removes on any `clear` verdict, with or without `accept_unpublished` on the entry; preview and
token apply never evaluate the acknowledgement. The verdict still expires immediately.

The command for an approved standalone checkout (`<skill-dir>` is the directory whose `scripts/`
path `SKILL.md`'s engine commands give). `--tier` may not rank above the lowest
`confidence_ceiling` among the checkout's hints, and a checkout with no hint is refused, removing
nothing. Any verdict but `clear` removes nothing; the owner runs the command the guard's denial
names only for the tier and paths it lists.

```text
"<hook-python>" "<skill-dir>/scripts/hygiene.py" handoff-apply --execute \
  --snapshot "<run-dir>/snapshot.json" --tier "<tier>" \
  --report "<run-dir>/report-handoff.json" --path "relative/checkout" \
  --vcs-evidence "<run-dir>/vcs-evidence.json" --data-root "${CLAUDE_PLUGIN_DATA}"
```

| Verdict | Meaning | Manual-lane action |
|---|---|---|
| `clear` | Every check passed against live state at emission time | Delete this exact path immediately. Verify one path per deletion, never one batch for all (earlier checks age while later paths are probed) |
| `gone` | The path no longer exists | Nothing to delete; report it |
| `drifted` | Identity, kind, or the captured descendant set changed since the snapshot | Keep; the approval no longer describes what is on disk, so rescan |
| `contested` | Protection, VCS state, a live handle, elevation, or unverifiable state | Keep; the reasons list names each contest, so resolve and re-verify |

Fail-closed mapping: every unverifiable condition (handle tool missing or timing out, unreadable
state, truncated coverage) lands in `contested`, never `clear`. A `clear` verdict authorizes
nothing by itself. It reports that revalidation found no change and no contest at that instant;
the human approval and the owner running each deletion remain the authorization. Verdicts expire immediately:
any delay or interruption means re-running handoff-verify. Managed-state exclusion stays where it
always was in the manual lane, with model judgment plus human review of the audit report, because
snapshot entries carry no owner claim for the engine to check.

`handoff-apply` is the one lane where the engine removes entries outside the snapshot. The snapshot
records a repository's `.git` directory without its descendants. On Windows the Git metadata goes
to the Recycle Bin with the checkout, after its contents pass the consumer-glob and readability
checks below. On Linux, after the working tree is removed, the engine empties the uninventoried Git
metadata contents through descriptor-relative calls and then removes the directory. These checks
bound that purge:

- A mount point at or under the metadata directory refuses it.
- A consumer protection glob is matched against every path of a live `os.walk` of the metadata
  directory; any match refuses it.
- A directory the walk cannot read fails closed as `needs-elevation` or
  `filesystem-state-unverified`.
- Each directory is opened with `O_NOFOLLOW` and its `st_dev` must equal the metadata directory's,
  so the purge never crosses a device.
- A link inside is unlinked as a link and never followed.

The mount, glob, and readability checks run once before anything is removed, where a refusal removes
nothing, and again immediately before the metadata directory is emptied, where a refusal leaves that
directory in place after the working tree is already gone. The purge also matches each child against
the consumer protection globs as it reaches it, so an entry created after those checks is refused,
not deleted. The hard-protection name check is not applied to the contents.

## Scan coverage, roll-up, and managed state

A depth-limited scan records every directory it declined to enter in `truncated_paths`. Truncated
directories have no captured descendant set, so the preview blocks them (and anything beneath them)
as `truncated-not-inventoried`; they are coverage gaps, never candidates.

`children_rollup` states that same coverage per immediate child of the target, so a gap is visible
against the child an operator actually reasons about rather than only in a flat path list. Every
immediate child the run covered gets exactly one row, whatever that row's coverage. Omission would
read as absence. (In `--root-children` mode the run covers the selected children only: an unselected
sibling is never opened, never inventoried, and owes no row. `root_children_selected` in the same
payload names what was in scope.)

| Field | Meaning |
|---|---|
| `name` | The immediate child's own name (never a path) |
| `kind` | The entry kind the walk recorded, one of `directory`, `file`, `link`, `other`, or `null` when no inventory record survived |
| `walked` | `true` only when the child's whole subtree was inventoried |
| `logical_bytes` | Recursive logical total, qualifiers included; `null` unless `walked` |
| `reclaimable_local_bytes` | Recursive total over unqualified files only, the bytes deleting the child is expected to return locally; `null` unless `walked` |
| `size_qualifiers` | Union of the qualifiers observed in the subtree (`cloud-placeholder`, `hardlinked`, `sparse`, `virtual-disk`, …); `null` unless `walked` |
| `entry_count` | Inventoried descendants, excluding the child's own record; `null` unless `walked` |
| `newest_mtime_ns` | Newest `mtime_ns` across the child and its inventoried descendants; `null` unless `walked` |
| `unwalked_reasons` | Sorted causes when `walked` is false: `depth-cut`, `protected`, `vcs-boundary`, `scan-error`, `descendant-not-walked`, or the bare `not-walked` fallback when the walk recorded no more specific cause. Empty when `walked` |

`walked` is the single discriminator, and every aggregate moves with it: all exact, or all `null`.
Two failure modes are closed by construction. A partial subtree sum is never presented as a child's
total. A child that was itself entered but holds an unwalked descendant is `descendant-not-walked`,
`null`. And `null` never degrades to `0`, because `0` is the genuine "this child is empty" answer
that keeps zero-byte residue first-class.

**That first case is a gap the flat entry list does not state, which is the sharpest reason to read
the roll-up.** A directory's own record gets the `not-walked` qualifier only from its own branch:
a VCS boundary, protection, a depth cut, or its own `scandir` failure. It is never propagated up from a
descendant, and only `target_identity` is special-cased to append it whenever anything truncated. So
an intermediate child holding an unwalked descendant keeps `walked: true`, an empty
`size_qualifiers`, and a `logical_size` that is a partial sum indistinguishable from a complete one:
a target holding `repo_child/.git` (a VCS boundary) plus `repo_child/src.py` records
`repo_child` at `logical_size: 10`, `size_qualifiers: []`, with only `repo_child/.git` in
`truncated_paths`. The roll-up is what makes that gap legible per child, since it draws
`descendant-not-walked` from the walk's coverage record rather than from the child's own qualifier,
so never read a directory's `logical_size` as a total without checking whether anything beneath it
is in `truncated_paths`.

The third failure mode, a byte figure that overstates what deleting would return, is closed by
pairing, not by omission. `logical_bytes` is a logical total, so a cloud placeholder's remote size, a
hard link's shared object, a sparse file's unallocated extent, and a virtual-disk image's capacity all inflate it; `size_qualifiers`
says which of those are present in the subtree and `reclaimable_local_bytes` counts only unqualified
files, exactly as `target_reclaimable_local_bytes` does for the target. Rank a child on the
reclaimable figure and state the qualified bytes separately with their reasons. Never read
`logical_bytes` as space a delete would give back. A `link` child is the limiting case: it reads
`logical_bytes: 0` because the walk never traverses a link, and 0 is the honest figure for deleting
the link itself, whatever the target holds.

The roll-up is assembled from what the walk already recorded: it opens no directory and stats no
path, so it cannot turn a bounded pass into an unbounded one. The engine's test suite holds that
line by counting `os.scandir`, its only directory-enumeration route, on a bounded pass with and
without the roll-up. The cost of that guarantee is the honest limit an operator has to read the
block with: under `--max-depth 1` a recursive total for a
non-empty child is not knowable without walking it, so every such child reads `depth-cut` and
`null`. The bounded pass delivers the complete frontier, per-child coverage, and exact numbers for
loose files and empty children; a per-child total is bought by fanning a deeper scan out over that
subtree.

The roll-up is written to the snapshot file on every run, so `scan --quiet` omits it from stdout.
The two copies are otherwise identical, and the snapshot is the copy the engine treats as the
record: the flag drops a duplicate, never data. Quiet output keeps `snapshot`, `status`, `target`,
the three coverage terms, `empty_directory_count`, `empty_file_count`, both byte totals,
`totals_are_lower_bounds`, `stdlib_shadowing`, `errors`, `policy_sources`, `elevation` and
`os_autoclean`, so every field a keep-or-review decision rests on survives, and it replaces the
closing note with a short one naming where the rows went. It prints `truncated_paths` as the number
of truncated paths, not the list, and `truncation_reasons` as a per-reason tally, not the path map: a
depth-2 home scan truncated about 140, which is most of what the
flag exists to avoid. The count is printed even at zero, so a clean scan reads differently from a
suppressed list, and the snapshot keeps the list and each path's reason for the preview and for reporting the gaps. That field set holds in `--root-children` mode too, which reports
`empty_directory_count` and `empty_file_count` on stdout for the same reason an ordinary scan does. The default stays the
full payload: a caller already parsing `children_rollup` off stdout must not be quietened by an
upgrade.

Root-children mode's quiet note is its own. That mode's default note carries a coverage
qualification the ordinary one has no reason to: the volume root itself and every skipped
OS-owned, hidden, system or reparse entry were never walked, so the inventory is partial by
construction. Nothing else on stdout encodes that. The skipped entries are recorded as
`root_children_skipped` in the snapshot as the full list (stdout carries the same field grouped by
reason with counts), and `truncated_paths` does not stand in for them,
so a quiet note that dropped the qualification would be dropping a fact rather than a duplicate.
The quiet root-children note therefore keeps the coverage sentence and drops only the rollup
prose.

The `scan-complete` summary reports hint coverage in three terms: `entries`, `hinted_entries`, and
`unhinted_entries` (`entries` minus `hinted_entries`). The third is what makes the first two
readable: without a denominator for what no hint judged, a run that annotated 7 of 40,247 entries is
indistinguishable from a thorough one. [Review ranking](safety-review-and-catalog.md#review-ranking) adds the signals that reach
past hints.

A scan of a known-large root, the user home directory or a non-OS volume root (a Windows Dev
Drive), is gated before it walks.
Absent an explicit `--max-depth` bound or a `--confirmed-large-scan` acknowledgement, the engine
performs a cheap top-level probe and returns `large-target-confirmation-required` instead of the
unbounded traversal, so an unauthenticated whole-volume walk cannot begin by omission. This is
scan-cost gating (time and resources), distinct from the hard rejection of an OS-managed root as an
invalid target.

`--sizes-only` goes through that same gate: a known-large root needs `--max-depth` or
`--confirmed-large-scan`. It does not stop at VCS or protected directories (it sums through them,
read-only, for exact totals), keeps no per-path entries, and has no entry cap. Its snapshot is refused by disposition.

Managed state is engine-ineligible. Even current native dry-run evidence is recorded only as a
report-only handoff because this engine cannot independently authenticate the owning product's state
or cleanup contract. The report each registry match produces is specified in
[managed-state-report.md](managed-state-report.md).

The baseline policy therefore ships no discovery hint for another product's managed state. A hint
for a class the engine will never act on tells the operator to look for residue the plugin has
already decided to hand off, and no managed-state hint is exempted from that rule. Residue inside
a managed directory is reported as a handoff to its owner, and
any gated lane for it is tracked separately (#4006). Do not re-add a baseline hint for managed state
without that lane.
