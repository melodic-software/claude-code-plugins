# 3b. Parked-decision burn-down: setup

The attended queue's attention view is deliberately narrow: a human-gated
label **without** a machine escalation-marker comment is a parked item, not
an escalation, and never lists. That protects real worker questions from
being buried, and it means parked decisions, decision-pending items, and
decisions deferred with a named recheck trigger belong to no standing lane.
Left alone they rot; a fired trigger looks exactly like a dormant one. This
template is the deliberate act that owns them.

**When to run it:** after the attended queue drains (same session is fine,
since the queue's rows always take precedence), or as its own session. **One
burn-down terminal per repository.** There is no sharding here and none
would help: every row needs the operator's judgment, and the operator is
the serial resource. A second terminal splits their attention without
adding decision bandwidth.

**Launch from a checkout of `{{REPO}}`.** Role labels and the tracker
binding resolve from the working directory, exactly as for the attended
queue. Running inside an already-open attended-queue session reuses that
session's worktree; running as its own session while any other lane is up
on the same machine needs its own worktree, per the
never-share-a-working-directory rule in [attended-queue-setup.md](attended-queue-setup.md) and [variables-and-injection.md](variables-and-injection.md).

**This block invokes no skill.** Unlike the three lane templates, nothing
in [parked-decisions-prompt.md](parked-decisions-prompt.md) loads the tracker seam, the label taxonomy, or the guard floor for
you, which is why the block inlines the role-resolution rule, the
disclaimer form, the work-class contract, and the rate-limit floor instead
of citing them.

**Verification is the step that catches a wrong recommendation.** Item text
goes stale: a direction can cite code since removed from HEAD, and line
citations drift when inherited from an adjacent issue's body. A
recommendation made from item text without live, fresh-context verification
carries those errors into what the operator ratifies.

> **=== COPY FROM HERE ===**
>
> Repository: `{{REPO}}`
> Runtime surfaces in this repo: `{{RUNTIME_SURFACES}}`
>

Continue to the paste block: [parked-decisions-prompt.md](parked-decisions-prompt.md).
