# Native auto-merge: concurrency and errors

The queue also runs pr-merge's verdict reader, `babysit_verify_evidence.py evidence --base-sha`,
from a checkout of main for the queued pull request at its live head, on a listing of its own, and
holds on its report (`evidenceHold` in `merge-holds.mjs`): every FAIL class the gate counts (a FAIL
at the head under any number, an earlier FAIL tied by number, commit or head branch, the
`merge.max-verify-fails` cap with other pull requests' FAILs for its issues, an untied FAIL whose
record cannot be read), `verify:unreadable` and `verify:too-old`. A FAIL uploaded after
`enable-auto-merge.mjs` read its run's one listing still holds. The refusals a pass decides
(`verify:missing`, `verify:spec-changed`, `verify:untrusted-spec`) stay with `verdictHold` and
`linkHold`. The same trusted approval of the head lifts it. Any refusal reaches `merge-holds.mjs`
with no pass, so it holds the same way and the same approval lifts it. On an allow the reader's
`--pass-out` file hands the step the counted passes with their runs, the first one's
`verdict.json` and the closing issues it read, so the step reads none of them again; a file that
does not read holds. The reader starts from pr-merge's head-ref map and carried
run cache, the `pr-merge-run-cache` artifact of the newest scheduled or hand-started pr-merge run
on main (`carry-run-cache.mjs read`; `ci-status` restores no Actions cache), so it reads only what
landed since that run: about 73 requests for one pull request, where a cold reader makes about 860
(measured 2026-10-25 on 6,620 artifacts, 294 of them FAILs). A head-ref map that does not read only
leaves it reading more. With no carried run cache, or one whose carried sections are all empty
(the artifact is kept for one day, so pr-merge with no successful scheduled or hand-started run
that long leaves none), the step reads the base branch's `merge_queue` rule and GitHub's
`/rate_limit`, which costs no request. A missing cache is shared, so every entry the queue builds
at once goes cold together, so the step first lists every artifact page once and the cold reader
starts only when the token's core pool then has at least one cold read's worst case under the
listing's caps (the step's own listing, 3 reads per listed FAIL, 3 incremental reads of at most 13
pages each, one count read, and 3 whole listings of up to 3 attempts of `ceil(total_count / 100) + 1`
pages, each with a top-up of at most 7, at most 24 pages near expiry read again and 34 artifacts read by id:
1,681 at 7,522 artifacts and 264 FAILs) times
`max_entries_to_build`, plus the
read floor (`limits.api` `read-floor` of the header's limit, inlined in the job env), left. The
reader plans its own floor to that live limit too (owner decision D418).
An entry with a carried run cache but no carried listing pays the listing's part
without this check. A listing, rule or rate limit that does not read, a stop in the
job's stop file, or less headroom than that holds the pull request, so the queue ejects it and the
ejection counts toward `merge.max-queue-ejections`. `ci-status` allows 20 minutes for a cold read,
about 6 to 11, at most about 15. It reads with `ci-status`'s token, which holds no `issues`
scope: an issue read that does not answer refuses `verify:unreadable`, which holds.
