# Loop-layer invariants: cycle budget

**Cycle budget.** A per-session cycle budget bounds one session; a budget hit **always**
emits a restart-request into the durable-state block of the lane's telemetry comment
([invariants-telemetry-collision.md](invariants-telemetry-collision.md), "Durable loop state") and stops the loop cleanly, because a running loop
cannot `/clear` or relaunch itself, since a relaunch is the only context reset a lane gets (the
`harness-ops:lanes` skill owns the mechanism). What happens next is launcher-relative. Under a
launcher that acts on restart-requests, the lane is relaunched and the loop continues: the budget
restarts the **session**, never ends the **loop**. `harness-ops` `lanes` ships that launcher as
`consume-restarts`: each `run` relaunches, through `lanes restart`, every configured lane that is
stopped and whose telemetry carries a non-null `restart_request`. It runs only on an OS schedule the
operator registers from `consume-restarts print-schedule`; the skill never registers one. Until the
operator registers it, every budget hit, under `lanes` or a bare interactive `/loop` alike, is a
**terminal** manual-restart state: the stop is reported
in lane telemetry, and the operator owns the restart (`lanes` `restart` is the operator's
one-command path). The restart-request in that block is written so that the operator, or
`consume-restarts` once its OS schedule is registered, can act on the same request.
