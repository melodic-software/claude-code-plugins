# The pr-merge lane: run cache

Before the loop, the workflow sets aside each candidate the last gating run refused on inputs that
have not changed, and reports it with that refusal, marked `carried`. A skip only repeats a refusal:
it never enqueues. The inputs are the head and `updatedAt`, labels, base SHA, check rollup at the
head, reviews, review threads, comments, closing issues, the verdict artifacts naming the pull request
or its head, the gate's config and code on the default branch, and the rung cap. Check runs and
statuses do not move `updatedAt`, so that is never the key alone. Only `risk:MED`, `risk:HIGH` and
the `verify:` refusals `fail`, `earlier-fail`, `repeated-fail`, `missing`, `too-old`,
`spec-changed` and `untrusted-spec` are skipped. A refusal whose gate process failed a write or has a review re-run due
is not. Neither is a pull request in the merge queue, nor `verify:missing` or `verify:earlier-fail`
while a PASS artifact names the head. `merge.skip-unchanged` bounds each skip: `max-minutes` (default 60) after the
refusal was judged, or `max-skips` (default 3) runs in a row, the candidate is gated again. `0` in
either turns skipping off. When every candidate would be skipped, the first is gated, and any read
that fails or comes back incomplete gates the candidate (`babysit_merge_skip.py`). The refusals live
in the run cache the next run starts from, built from two artifacts a scheduled or hand-started run
uploads, each read from the newest such run on the default branch holding it, found the way the
head-ref map is (`.github/scripts/pr-merge/carry-run-cache.mjs`). `pr-merge-run-cache`, from the
`merge` job, carries the refusals and the carried verdict reads; `pr-merge-verify-run-cache`, from
`enable-auto-merge` and only when it kept a read, carries the verifier's carried verdict reads, of
which only the `carried-*` sections are added. A file that does not read is dropped with a warning
and the other is still used. Neither passes
through `actions/cache`, which any job in the default branch's cache scope can write. Even a forged
file can only repeat a refusal, for at most `max-minutes` from the judgment time it names. A change the key does not cover,
such as a demotion record, a ruleset, an edit to a comment older than the newest 50 or a gate import
outside the keyed paths, delays re-gating by at most those limits; a skip never merges, enqueues or
drops an escalation.
