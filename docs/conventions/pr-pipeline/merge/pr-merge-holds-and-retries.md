# The pr-merge lane: holds and retries

An eligible pull request its score holds gets one `<!-- babysit-merge-risk -->` reasons comment
naming the score, the reasons and the head. While `merge.report-only` is false, a run that finds the
lane identity's reasons comment from an earlier run unchanged (same score, reasons and head) for at
least `merge.risk-escalation-minutes` (default 60, timed from the comment's last change; 0 is no
minimum) escalates the refusal when a holding reason is one only a person clears
(`diff_risk.person_reasons`: a CRITICAL security finding, bound or not unless the head's
main-run review is still pending (`main-review-pending`), a
trusted-actor widening, a cost hold, or a listing past the files API's cap; [when work stops for the owner](../../../contracts/loop-lane/README.md#when-work-stops-for-the-owner));
any other reason, such as review evidence not bound to the head, keeps its comment and is judged
again each run. An escalation
([loop-lane §2](../../../contracts/loop-lane/README.md#2-escalation-contract))
posts a new comment, that comment's text ending with a line saying the refusal persisted and needs a
person, then adds the tracker's human-gated role label when no label matches it ignoring case, so
the pull request leaves the WIP count and reaches the attended queue. A new comment notifies and is
dated beside the label, which the head-moved clear needs to pair them; an edit would do neither. An
unchanged escalation is never posted again. The minimum lets a review still
running at the head, which scores MED, finish first. Changed reasons rewrite the comment and
restart the time, except on a comment already escalated at that head, where they are posted as a
new escalation so the label never stands beside a comment without the escalation line; a new head,
or a score back at LOW, writes no label. A comment that differs only in line endings or trailing
whitespace counts as unchanged. A LOW score rewrites a
refusal comment naming that head, unless it is escalated, to say the refusal no longer holds, so a
later refusal at the head starts its time afresh. The merge gate never removes the label; the
`head-moved` clear above removes it once the head moves, and otherwise a person does. When the
label's newest removal came after the escalation comment's last change and was a person's (a User
of kind `human` on the trusted-actor list read at the default branch, never a retargeted base,
with write access; an unreadable default branch lifts nothing), it lifts that escalation: a later
run that finds the comment unchanged (same head and reasons) adds no label. A removal by a bot,
the lanes App included, by an account off that list, or made through a GitHub App
(`performed_via_github_app`) lifts nothing, and a new head or new
reasons escalate afresh, each as a new comment. The same holds for pr-merge's verifier, held-major
and shared-copy escalations. Under `merge.lane-prs` `native`, `enable-auto-merge` escalates a lanes
App pull request instead, and posts its escalation to a person as a new comment the same way. Once
it arms a lanes App pull request, or GitHub accepts (or already holds) the async merge of a stack's
bottom layer, it rewrites each of its own refusal comments there to say the arm or merge request at
that head superseded it, with no marker left, so none still reads as unarmed.

Finding closure (owner decision, #8450, narrowed to whole reviews): a clean **whole** review of the
current head closes a review finding whoever resolved its thread, and a HIGH security finding also
needs the security review lane's own clean whole review of that head. The gate applies it per lane
(`_open_findings` in `babysit_review_evidence.py`): a resolved thread closes when it was opened
before that review's job completed and the review chain covering the head, here the whole review
alone, reports no finding. A finding any review of a head reported, whole or incremental, clears
only by a new head (a fix) or a human resolution (owner decision, #8554): a later clean review of
the same head never clears it. So for each head on the covering chain the gate counts the most
summary findings, and the most inline findings left without a thread, that any review of that head
reported, closes a resolved thread only when no completed review of such a head reported a finding,
and re-running a review until it comes back clean closes nothing. An incremental review reads only what changed since the last review, so it never closes an
unchanged thread: a lane that resolved an unfixed finding and pushed an unrelated commit leaves it
open. A resolved thread also closes when a human resolved it, or when it is
outdated with none of its flagged lines left at the head; an unresolved thread stays open.
