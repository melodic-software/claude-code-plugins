# confirm: evidence loop

A `NEEDS WORK` verdict sends the change back to implementation, at most 3 times per branch. The
count lives in `<memory_dir>/<slug>/verification/evidence-loop.<branch-slug>.json` (default
`.work/`), never committed:

```json
{"cap": 3, "count": 1, "heads": [{"sha": "<full sha>", "verdict": "NEEDS WORK", "at": "<UTC date-time>"}]}
```

- `<branch-slug>` is the gathered current branch, lowercased, with `/` and every other character
  outside `[a-z0-9._-]` replaced by `-`. With no current branch (a detached head) the loop is not
  tracked: nothing is read or written, and the line reads `Evidence loop: not tracked (detached head)`.
- Read the file before the verdict. A missing file is `count` 0 with no heads. A file that does not
  parse, or whose `cap` is not 3 or whose `count` is outside 0 to 3, is named in the report and read
  as `count` 0 with no heads.
- After each verdict a verifier returns (the final verdict, where none ran), append an entry to
  `heads` (the full `git rev-parse HEAD`, the verdict, the time); earlier entries stay, so a head
  re-judged keeps its first `NEEDS WORK` record. `count` rises by 1 when the verdict is
  `NEEDS WORK`, no earlier entry for that `sha` is `NEEDS WORK`, and `count` is below 3. A head is distinct by its `sha`: a head that only rebased
  the same change and is judged `NEEDS WORK` counts.
- Write atomically: write the whole object to `evidence-loop.<branch-slug>.json.tmp` in the same
  directory, then rename it over the file with `mv`, so no reader sees a half-written file.
- Skip the write under the same rule as the verdict record: a non-empty gathered working-tree status
  means the verdict judged uncommitted changes, not that head. The line then reads
  `Evidence loop: <k>/3 (not written: uncommitted changes)`, `<k>` the count read.

What the count decides, read before this verdict's write:

| Count before | Verdict | Loop-back | `Evidence loop:` line | Next |
|---|---|---|---|---|
| 0 to 2 | `NEEDS WORK` | yes: the gaps go back to implementation | `<count after>/3` | fix the gaps, then `/verification:confirm` |
| 3 | `NEEDS WORK` | no | `3/3 cap reached, last NEEDS WORK` | open the pull request through the project's PR flow; its own park-and-retry path takes over |
| any | `CONFIRMED` or `NOT VERIFIED` | no | `<count>/3` | as the verdict routes |

In this marketplace's pipeline that path is `max-verify-fails` and `verify-cap-attempts` in
`docs/conventions/pr-pipeline.yaml`: pr-verify FAILs at that many distinct heads hold the pull
request from unattended merge, the pr-merge lane closes a lanes App pull request for a fresh attempt
at its issue, and the issue is parked once its fresh attempts are used up.

The report's Assessment and the manifest carry the `Evidence loop:` line, and the `Capture:` line
with the capture status, its reason and its count (Stage 2 step 1).

**Evidence retention.** Each run's local evidence (the `affected` output, the `/testing:run-e2e` (if enabled)
run directory or a pointer to it, raw captures) goes in its evidence directory,
`<memory_dir>/<slug>/scratch/evidence/<branch-slug>/<sha>/`; a run on uncommitted changes uses
`<sha>-uncommitted/`, and a detached head uses `detached` for `<branch-slug>`. After the run, under
that `<branch-slug>/` directory keep the directories of the 3 heads with the latest entries in
`heads` and delete every other directory, `-uncommitted` ones included except this run's; under
`detached/`, keep the 3 most recently written. The pasted manifest lives as long as the pull request
or issue that carries it.
