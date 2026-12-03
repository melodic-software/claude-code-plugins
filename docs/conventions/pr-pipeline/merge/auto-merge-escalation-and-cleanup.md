# Native auto-merge: escalation and cleanup

A run that cannot finish that judgment (no verdict reads on an unlabel event, a rate-limit stop, no time left) disarms it instead; a run that reads no verdict still reads its comments, one call, to see the move. Right after the disarm posts the lanes App's `<!-- babysit-merge-unpin sha=<head> -->` record. It disarms and unpins the same way an arm whose newest lanes App pin names the live head once a hold that refuses the arm stands: a hold label, `needs-human` or the human-gated label, or a verdict that no longer counts a PASS or PASS-NOTES at the head or does not read (`trustedVerdictHold`); a run out of time or stopped by a rate limit leaves it armed. Just before either unpin it reads the pull request's state again (`AUTO_MERGE_STATE_QUERY`, one GraphQL call per unpin) and posts only when it is still open, out of the merge queue and unarmed at the head it judged; otherwise it logs why and posts nothing. A run that refuses an unarmed trusted person's pull request out of the queue, for any reason (a draft, a hold label, a lane source or no PASS), reads its comments and posts the same unpin whenever its newest lanes App record is a pin, at any head or edited, so an unpin that did not post after a disarm is posted by the next sweep; it posts nothing once the newest record is an unpin. An unpin is never posted while the pull request is in the merge queue, or its queue state does not read: an armed one there stays armed with its pin, so the queue's `pinHold` ejects the moved head. As the newest record, an unpin reads as no pin to `pinMoved`, `pinned`, `pinHold` and `babysit_postmerge.py`'s pin read, so the sweep judges the new head as unpinned and pins it before any arm. A session arm after an unpin is gated in the queue only by a recorded pr-verify FAIL at its head, the gate of a pull request the lanes App never pinned; the queue's other holds still apply. An unpin counts only on a pull request the lanes App did not open: on the lanes App's own, every one of those readers skips it, so its newest pin still holds a moved head until a newer pin. An unpin counts only from the lanes App, unedited: one a person wrote is ignored, and an edited one, or one whose edit time does not read, holds and disarms as an edited pin does. A pin posted after an unpin holds again. One a session armed, with no lanes App pin, is left armed.

The pr-verify wake (`wake-pr-merge`) and the eval-release wake, through one script
(`.github/scripts/pr-merge/wake-pr-merge.bash`), wake pr-merge
for a lanes App pull request and for a trusted person's at its pass, the two the token broker mints
that wake for, unless it is armed or labeled `do-not-merge`, or is a person's draft. The wake
downloads the trusted-actor list only for a `User`'s pull request, and fails closed (warning and
dispatching nothing) when `AUTOMATION_LANES_APP_SENDER_ID` is unset or invalid, the pull request
read fails, or the trusted-actor list cannot be read, so an unverified author never starts a run
the broker refuses as `untrusted-author`. The scheduled sweep is the fallback for every pull
request the wake leaves.

A `fail` verdict wakes pr-merge too, for the same two authors whatever their armed, held or draft
state, with `-f verdict=fail -f head=<sha>`, the head the verdict judged (the judging job's `judged-head` output). That run's `enable-auto-merge`
job, right after its lane token, runs `dequeue-failed.mjs`: it reads the queue entry on
`GITHUB_TOKEN` and, only while the pull request is queued at that head, dequeues it with the lane
token through `leaveQueueOnHold`, which writes the `hold-label-dequeue` outcome line. The run keeps
no post-merge report, so its arm step skips and it never arms; its `pr-merge-wake` outcome is
`pr-verify failed: <outcome>`. A withheld fail takes the same path, so it is dequeued only at the
judged head; at a later head its credential hold's own dequeue is refused (above).

Each verifier read is a full read. The arm step's skip records (`merge.skip-unchanged`) cross runs
only as the `pr-merge-verify-answers` artifact of a scheduled or hand-started run on main
(`verify-answers.mjs`, as the head-ref map is read). Every reader run keeps a file, empty when it
keeps no records, so the next run never skips on an older run's records: the arm step writes it
empty before the kill-switch check or any read, and overwrites it with its records at the end. Only
a `GITHUB_REPOSITORY` that is not `owner/repo`, a failed write, or an arm step that never starts
leaves no file.
