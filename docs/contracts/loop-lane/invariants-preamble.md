# Loop-layer invariants: pipeline reminder and subagent preamble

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

**Subagent discipline preamble.** Every subagent a lane dispatches carries a standing discipline
preamble, so that it sets its own posture rather than relying on the cycle root's sweep. Pointer:
for what a subagent and a fork inherit, see
[subagents: how forks differ from other subagents](https://code.claude.com/docs/en/sub-agents#how-forks-differ-from-other-subagents).
When the `discipline` plugin is enabled, the dispatch prompt invokes its sweep skill, which resolves its own membership. The
preamble never enumerates the individual disciplines, per this doc's own **Pointer-not-copy** rule:
a hand-copied list drifts from the plugin that owns it. Invoked at the subagent's conversation
start, that skill reports its cheap posture digest rather than running its audit fan-out, so the
preamble costs one skill read per dispatch and does not
recurse; the fan-out belongs to the cycle root's once-per-cycle pass, and the skill's own audit forks
never re-invoke it. When the plugin is not enabled, the dispatch prompt inlines the equivalent standing
instructions (verify claims against authoritative sources before acting, prefer installed skills
over ad-hoc approaches, and re-check work against the active conventions). The reference is
presence-gated with this inline fallback per the
[seam-phrasing convention](../seam-phrasing/README.md): `discipline` is never a hard dependency.
