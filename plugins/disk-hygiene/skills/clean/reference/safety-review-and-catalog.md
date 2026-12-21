# Safety review, catalog, and opt-in elevation

Review ranking signals, Windows hint claims, investigated catalog rules, opt-in elevation, outcome
vocabulary, and primary references for `disk-hygiene:clean`. Core safety boundaries, non-overridable
checks, handle semantics, and `handoff-verify` live in [safety-model.md](safety-model.md); hook,
belt, guard, and kill-switch enforcement live in [safety-enforcement.md](safety-enforcement.md).

## Contents

- [Review ranking](#review-ranking)
- [Windows hint claims](#windows-hint-claims)
- [Investigated catalog](#investigated-catalog)
- [Opt-in elevation](#opt-in-elevation)
- [Outcome vocabulary](#outcome-vocabulary)
- [Primary references](#primary-references)

## Review ranking

Hints alone reach few entries (the #3347 audit measured 1 of 76), so the scan also ranks entries by
three review signals, computed in `ranking_signals.py` from fields every entry already carries. No
signal opens, stats or reads a path, so ranking adds no collection pass:

| Signal | Reads | Reaches an entry when |
|---|---|---|
| `discovery-hint` | `hints` | a hint matched its name |
| `sibling-mtime-cluster` | `path`, `kind`, `mtime_ns` | two or more files or directories sharing its parent have modification times chained no more than 2 s apart: likely one operation's output |
| `size-collision` | `path`, `kind`, `stat_size`, `device`, `inode` | another non-empty file of exactly its size sits in its directory or a sibling directory (the target's own files collide only among themselves), hard links to one object excepted: a duplicate or a repeated regenerating process |

Each entry gets `review_rank`: `status` `ranked` with a `position` and the `signals` that placed it,
each naming its `signal` and `group`, or `status` `unranked` with a null `position` and no signals.
Entries reached by more distinct signals come first; within one signal count, entries sharing their
first group sit together. An unranked entry is one no signal reached, never one ranked in the
middle, so absent evidence reads as absent. The snapshot's `review_ranking` holds the counts,
`entries_by_signal`, what each signal reads, and every group with its member count and readable
`detail`; `scan-complete` carries `ranked_entries`, `unranked_entries` and `entries_by_signal`. A
`--sizes-only` scan keeps no entries and has no ranking.

A signal is evidence, never proof, the same standing as a hint. The rank orders what the operator
reviews and nothing else: no eligibility, tick or blocker decision reads `review_rank` or
`review_ranking`, so the rank never changes a tier, a tick, a blocker or eligibility
(`test_ranking_signals.py` holds this by previewing one plan against the snapshot, the snapshot with
the rank stripped, and the snapshot with every entry forged to position 1). Like every snapshot
field, the rank is covered by the approval token's snapshot digest, so editing it after preview
voids the token. Of the audit's other worked examples, a PID in a staging name checked
against live processes and a log line naming the writer need a process probe or a content read the
scan does not collect, so neither is a signal. Gaps in a numbered set could be read from names but
are not a signal yet.

## Windows hint claims

The three Windows hints in [baseline-policy.json](baseline-policy.json) restate how third-party
software lays out its own files. Each is a discovery signal at confidence `low`, and each `reason`
tells the reader to confirm the owner before acting. Re-fetch the basis before relying on a claim.

- **`windows-vs-background-download-layout`.**
  - Claim: Visual Studio's `BackgroundDownload.exe` runs from directories under `%TEMP%` whose names
    are random characters, a dot and three more characters. The pattern `????????.???` also matches
    unrelated directories, hence the `low` ceiling.
  - Basis: user reports, not vendor documentation: [Microsoft Q&A
    1193782](https://learn.microsoft.com/en-us/answers/questions/1193782/visual-studio-backgrounddownload-exe-using-all-the)
    ("Their names is just a string with random characters, + a dot and 3 more random characters")
    and an [MSDN forum
    thread](https://learn.microsoft.com/en-us/archive/msdn-technet-forums/74cdf2f1-ddd9-4c7e-9b26-39affa701c7b)
    (`C:\Windows\Temp\2fe0kele.cx0\resources\app\ServiceHub\Services\Microsoft.VisualStudio.Setup.Service\`). <!-- portability-ok: Windows path prose -->
  - As of: 2026-09-30.
  - Recheck when: a Visual Studio Installer release changes where `BackgroundDownload.exe` runs
    from, or a scan hints a `????????.???` directory that holds no `resources\app\ServiceHub` tree. <!-- portability-ok: Windows path prose -->
- **`windows-docker-desktop-update-bsdiff`.**
  - Claim: Docker Desktop's Windows update unpacks delta patches as `*.bsdiff` files under
    `%TEMP%\DockerDesktop\<random>\resources\`. <!-- portability-ok: Windows path prose -->
  - Basis: a user-posted Docker Desktop installer log, not vendor documentation: a [comment on
    docker/for-win#14316](https://github.com/docker/for-win/issues/14316#issuecomment-3730679402)
    quotes `courgette64.exe -applybsdiff` steps reading
    `...\AppData\Local\Temp\DockerDesktop\lccuktfdvuw\resources\com.docker.admin.exe.bsdiff`.
    A Windows-host scan also hinted `*.bsdiff` directories
    ([#5233](https://github.com/melodic-software/claude-code-plugins/issues/5233), item 8). The
    Docker Desktop release-notes page has no `bsdiff` entry; no other Docker page was searched.
  - As of: 2026-09-30.
  - Recheck when: Docker documents its update download layout, or a scan hints a `*.bsdiff` entry
    outside a `DockerDesktop` directory under `%TEMP%`.
- **`windows-electron-updater-cache`.**
  - Claim: an app built with electron-builder keeps updater downloads in
    `%LOCALAPPDATA%\<lowercased app name>-updater`, with the staged installer in its `pending` <!-- portability-ok: Windows path prose -->
    subdirectory.
  - Basis: `electron-userland/electron-builder` on `master`: `packages/app-builder-lib/src/appInfo.ts`
    (`updaterCacheDirName` is `this.sanitizedName.toLowerCase() + "-updater"`),
    `packages/electron-updater/src/AppUpdater.ts` (`path.join(this.app.baseCachePath, dirName ||
    this.app.name)`), `AppAdapter.ts` (`getAppCacheDir` returns `LOCALAPPDATA` on `win32`) and
    `DownloadedUpdateHelper.ts` (`cacheDirForPendingUpdate` joins `cacheDir` and `"pending"`).
  - As of: 2026-09-30.
  - Recheck when: an electron-updater release note changes the cache directory name or its
    `pending` subdirectory, or a scan hints a `*-updater` directory that has no `pending`
    subdirectory.

## Investigated catalog

`catalog.json` and a rendered `CATALOG.md` under the data root record what an investigation or the
operator concluded about an entry. A record holds `target`, `path`, `identity` (device, inode,
kind), `descendant_set`, `owner`, `provenance`, `evidence` (each item's `source` is a file path,
command, or URL), `disposition`, `tier`, `size`, `first_seen_run`, `last_seen_run`,
`last_verified`, `source` (`engine` or `human`), and `question`.

`catalog` merges a findings file (`{"records": [...]}`, `source: engine`) and an operator answers
file (`{"answers": [...]}`, `source: human`) into the catalog. Both take snapshot-relative
`path` values plus `owner`, `provenance`, `disposition`, `tier`, and `evidence` (`<skill-dir>` is the
directory whose `scripts/` path `SKILL.md`'s engine commands give):

```text
"<hook-python>" "<skill-dir>/scripts/hygiene.py" catalog \
  --snapshot "<run-dir>/snapshot.json" --run-id "<run-id>" \
  [--findings "<run-dir>/findings.json"] [--answers "<run-dir>/answers.json"] \
  --data-root "${CLAUDE_PLUGIN_DATA}"
```

- A record is a hint. It records a conclusion, never an approval. Preview and apply do not read it,
  so a catalogued `remove` still needs the same preview, approval token, and revalidation as an
  entry that was never catalogued.
- An operator answer follows the entry, not the scan target. A record with `source: human` whose
  identity (device, inode, kind) and descendant set still hold matches the same entry when another
  scan target reaches it, whatever path that scan gives it, so the answer is not asked again. The
  scan annotates the entry, or sets `target_prior_disposition` when the scan target itself is the
  answered entry. A record under this target and path whose identity holds decides, unless it still
  has an open question: then an answer recorded under another target replaces it. An engine record
  is reused only under its own target and path.
  A matched answer is not copied: the next answer recorded under this target becomes its own record
  and wins here. The `catalog` report lists a matched entry under `unchanged` as `<path> |
  <disposition> | <owner> | answered under <target>`.
- A changed identity (device, inode, kind) or descendant set invalidates the record. Under its own
  target it is replaced by an unresolved `keep` with its question, and the next scan stops
  annotating it. An entry reached from another target whose identity or descendant set differs
  from the answer is treated as never answered and is asked.
- An engine finding with no owner is not a conclusion: the record stays `keep` and the report asks
  who owns it. Unknown stays visibly unknown, and `prior_unresolved` marks it on the next scan.
- An operator answer clears the question with or without an owner, so `{"path": "<name>",
  "disposition": "keep"}` is a "keep, don't re-raise" answer. While identity holds, later engine
  findings do not overwrite it and the entry is not asked again.
- The catalog accounts for an entry when it is in scope: every immediate child of the target; every
  entry at any depth that is hinted, or empty (`logical_size` 0 with empty `size_qualifiers`); and,
  at a user-home or `--root-children` target, every immediate child with empty `protected_reasons`
  and no hints (`out-of-place`, the section 2 positional read). Any other deeper entry is ordinary.
  Give one record per owning tool or product instead of one per file: a finding or answer with an
  `owner` and `"owner_level": true` covers every entry below its path while its identity holds. The
  `catalog` output lists each in-scope entry with no record and no owner-level ancestor under
  `uncataloged`, with its `reasons`; report every one, so nothing that looks out of place is skipped.
  A `--sizes-only` snapshot has no entries, so `catalog` refuses it. The catalog reads only snapshot
  fields and walks nothing.
- The scan sets `prior_disposition` on an entry whose record still holds. Report new or changed
  entries first, one line for each unchanged entry, and end with the questions. Records for entries
  the snapshot did not inventory are kept unchanged.

## Opt-in elevation

The version 2 overlay field `elevation` is `never` by default, and the `scan-complete` output
reports the effective value beside `policy_sources`. With `never`, the skill never elevates or
triggers UAC or sudo. `uac-prompt` opens one narrow lane on Windows, inside the
[unsupported-platform handoff](unsupported-platform-handoff.md). It covers a path in the approved
tier whose per-path `handoff-verify` returns `contested` with `needs-elevation` as its only reason.
For those paths the skill writes an elevated PowerShell script under the run directory, shows the
operator its full contents, launches it with `Start-Process -Verb RunAs -Wait` so it waits behind the
UAC prompt the operator approves, and reads the per-path results back from a log file the script
writes.
**Pointer:** when checking what `-Verb RunAs` and `-Wait` do and where `-Verb` applies, fetch
[Start-Process](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/start-process)
(Example 5; the `-Verb` and `-Wait` parameters; Notes) live.

The lane never runs on Linux or macOS (no sudo there), never for a protected entry or any other
contest reason, never without the per-tier approval, and never for a preview-time `needs-elevation`
blocker: that preview is `blocked` and still stops the tier. The script never invokes the engine,
because engine invocations stay on the Bash lane's exact shapes. It re-checks each path natively
before removing it: the path is still present, is not a reparse point, has the identity the
snapshot recorded (volume and file ID), and holds no entry the snapshot did not record, and a
`DELETE`-access exclusive-open probe finds no live handle, where a sharing violation skips the path as `locked`.
The Windows handle probe itself reports an access-denied open as `needs-elevation`, so a
`needs-elevation`-only verdict can mean the handle check is the one that failed; the elevated
re-check must repeat it, and skips any path it cannot re-prove. The manual lane's other rules still apply: one path at a time, no
container-wide deletion, and a fresh approval for a permanent fallback.

Only the file the `policy_file` option names or an explicit `--policy` can set `uac-prompt`. The
team and personal files live in a repository the operator may not control, so the loader rejects
`uac-prompt` there and accepts only `never`. When layers disagree, the last layer that sets the
field wins.

**What the guard does not see.** Neither guard surface denies the launch. The engine gate fires only
on commands that name the engine, and the belt's PowerShell lane flags deletion spellings on the
command line. `Start-Process -Verb RunAs` carries none, and the deletions live inside the script
file. So the kill switch does not block this lane: offer it only when the kill-switch probe reports
execution enabled. Nothing checks the script against the approved list except the operator, who
reads the script's contents and then answers the UAC prompt. Making the belt deny
`-Verb RunAs` would be a guard change and stays with the owner.

**Partly verified.** On 2026-10-01 a native PowerShell replica of this lane's per-path re-check
passed on Windows with no failures. Launched with `Start-Process -Verb RunAs -Wait` and approved at
the UAC prompt, it ran with a High-integrity token. Against a folder only Administrators and SYSTEM
could modify, it removed only paths whose re-check was clear, and kept the missing,
identity-changed, reparse-point, unrecorded-child and locked cases. `-Wait` returned only after a
descendant that outlived the script exited.
That pilot did not exercise the engine itself on Windows, the `handoff-verify` trigger, per-tier
approval, a script written under the run directory, real system paths, Recycle Bin removal, policy
overlay precedence, or credential prompts outside the console or for a standard user. The skill's
shipped lane has not run end to end; treat that part as documented intent, not observed behavior.

## Outcome vocabulary

| Outcome | Meaning | Next action |
|---|---|---|
| `locked` | A current handle was observed | Close the owning application yourself, rescan |
| `changed-or-link` | Identity changed or a link appeared | Keep; investigate and rescan |
| `protected` | Hard or consumer protection matched | Keep |
| `needs-elevation` | Access could not be proven without greater privilege | Defer to a human-run elevated workflow, or on Windows with `elevation: uac-prompt`, the [opt-in elevated script](#opt-in-elevation) |
| `handle-state-unverified` | Handle tool/authority/timeout prevented proof | Keep; install/configure the declared verifier if desired |
| `delete-failed` | Final OS operation failed after preflight | Keep remaining content; inspect the reported error |

## Primary references

References:
[Skill frontmatter reference](https://code.claude.com/docs/en/skills#frontmatter-reference),
[PreToolUse decision control](https://code.claude.com/docs/en/hooks#pretooluse-decision-control),
[Hooks in skills and agents](https://code.claude.com/docs/en/hooks#hooks-in-skills-and-agents),
[GNU Bash shell expansions](https://www.gnu.org/software/bash/manual/html_node/Shell-Expansions.html),
[Python 3.11 `os`](https://docs.python.org/3.11/library/os.html),
[Python 3.11 `os.path`](https://docs.python.org/3.11/library/os.path.html),
[Git `ls-files`](https://git-scm.com/docs/git-ls-files),
[Windows `CreateFile`](https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-createfilew),
[Windows reparse points](https://learn.microsoft.com/en-us/windows/win32/fileio/reparse-point-operations),
[`GetLogicalDrives`](https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-getlogicaldrives),
[Linux `mountinfo`](https://man7.org/linux/man-pages/man5/proc_pid_mountinfo.5.html),
[`lsof`](https://lsof.readthedocs.io/en/stable/), and
[Linux `unlink(2)`](https://man7.org/linux/man-pages/man2/unlink.2.html).
