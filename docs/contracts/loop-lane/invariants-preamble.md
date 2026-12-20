# Loop-layer invariants: pipeline reminder and discipline pass

**Autonomous-pipeline reminder.** An autonomous lane carries standing clauses of its own against the
two stopping failures a pipeline cannot recover from: a turn ending on unexecuted intent, and a turn
stopping to ask permission nobody is there to give. In this repository those clauses are
hand-authored inline in each autonomous lane's launch prompt, **deliberately**, because a launch
prompt is pasted into a terminal that may have no plugin installed, so it stays self-contained.
**Pointer-not-copy does not reach them**, the one place in this doc where that holds, because
the rule governs a *mechanism* a plugin owns, and a self-contained paste block owns its own text.

The `autonomy` plugin's `reference/autonomous-pipeline-reminder.md` states the same clause set once,
with its provenance, as the artifact an adopting org drops into **its own** pipeline. The Worker and
Merge lane prompts ([`loop-lane-prompts.md`](../../../prompts/loops/loop-lane-prompts.md#1-worker-lane),
[Merge lane](../../../prompts/loops/loop-lane-prompts.md#2-merge-lane)) carry the first failure's clause
(never end a turn on a status summary or an offer to continue), "speak to me only when fully
blocked", and the reminder's recovery clause, its deliberate-block sentence included, each in the
lane's own voice. No lane
consumes that file, and a lane author changing these clauses should read it as the reference wording
rather than as a source the prompts import.

Two boundaries are lane-topology facts and so belong here rather than there: an **attended** lane
deliberately carries no such clauses, because "recommend, then wait for my direction" is the opposite
posture; and the `lane-stop-gate` hook mechanizes exactly one of them, so the clauses are not
redundant with a lane that has the gate armed.

**No standing discipline pass.** A lane runs no per-cycle discipline sweep, and its dispatch briefs
carry no discipline preamble. A lane's output rests on its deterministic gates: `CI Status` and the
merge gate for every lane, plus the admission gate for the Worker lane, the same premise that
leaves ordinary loop output with no routine independent review
([capability-aliases-windows.md](capability-aliases-windows.md)).
