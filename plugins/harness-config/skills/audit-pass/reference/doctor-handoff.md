# audit-pass: the `/doctor` handoff

`/doctor` owns the `CLAUDE.md` trim-and-migrate half of a configuration pass. This skill deliberately
builds no replacement for it. What follows is the prerequisite contract, the absence classification,
and why the handoff is an operator instruction rather than a dispatch.

## It is never dispatched

`/doctor` asks the operator before it changes anything. An unattended run cannot answer that prompt,
so driving it from this pass would either hang the run or push it toward answering a confirmation on
the operator's behalf.

- **Pointer**: when deciding whether `/doctor` can run unattended, fetch
  [skills: check your setup with /doctor](https://code.claude.com/docs/en/skills#check-your-setup-with-/doctor)
  live.

**The handoff is therefore an operator instruction.** The pass finishes its own phases, then tells
the operator to run `/doctor` themselves. Nothing in this pass invokes it, waits on it, or drives it.
`/doctor prompt-audit` is handed off the same way, as an operator-run instruction-file audit this
pass never dispatches, and only when the bundled `claude-api` skill also resolves
([gate](../../audit-instructions/reference/native-doctor.md)).

- **Pointer**: for its scope, write posture and version floor, see
  <https://code.claude.com/docs/en/memory#audit-your-instruction-files>.

**It is closed on the spot and asks for no `--resume`.** Append these two records with `guarded-append`,
so the report lists both handoffs in `skipped` and no lane stays open. Where `/doctor` does not
resolve, or the gate for `prompt-audit` does not, that entry's reason is instead
`absent: <the prerequisite that failed>`:

```json
{"record": "start", "attempt": {"lane": "doctor", "ordinal": <n>}}
{"record": "terminator", "attempt": {"lane": "doctor", "ordinal": <n>}, "state": "complete", "verification": "skipped", "skipped": [{"surface": "/doctor", "reason": "operator handoff: run /doctor in this project for the CLAUDE.md trim"}, {"surface": "/doctor prompt-audit", "reason": "operator handoff: run /doctor prompt-audit in this project"}]}
```

`/doctor` reports to the operator directly. A resume to file its output would re-run every lane whose
delegate reported no catalog version or prompt digest. If the operator pastes the output in before the
report is assembled, append it as findings of tier `delegated` with the same `attempt`. Those rows
follow the terminator, which only this lane allows: assembly selects rows by `attempt`, not by position.

## Presence, and what is actually verified

Checking a version number alone is not a presence check. The pass reports **which** prerequisite
failed rather than a bare "unavailable", and it distinguishes what official documentation confirms
from what it does not.

1. **Version floor.** We state no version floor for the `CLAUDE.md` trim check this pass hands off.
   Where the pointer states one, compare the installed version with it; where it states none, report
   the installed version without grading it.
   - **Pointer**: when checking the floor, fetch
     [memory: my CLAUDE.md is too large](https://code.claude.com/docs/en/memory#my-claude-md-is-too-large)
     live.
2. **`DISABLE_DOCTOR_COMMAND`: documented.** The variable's row is on the environment-variables
   page, so it is a documented suppression channel, and its scope is the row's: read which
   surface it hides, and which it leaves alone, from the row rather than from here.
   - **Pointer**: when naming it as a cause, fetch the `DISABLE_DOCTOR_COMMAND` row of
     [environment variables: variables](https://code.claude.com/docs/en/env-vars#variables) live.
   - **As of**: 2026-10-11
   - **Recheck trigger**: the row leaves the table, or changes which surface it hides.

**Suppression channels.** When the handoff is missing, we also check a `skillOverrides` entry for
`/doctor`, and name it as a suspected cause only when the pages below say an override reaches a
bundled skill.

- **Pointer**: before naming `skillOverrides` as a cause, fetch
  [skills: bundled skills](https://code.claude.com/docs/en/skills#bundled-skills) and
  [skills: override skill visibility from settings](https://code.claude.com/docs/en/skills#override-skill-visibility-from-settings)
  live.

So the pass **detects absence rather than predicting it**: it checks whether `/doctor` actually
resolves in this environment, and reports the outcome. If it does not resolve, the run says so and
names these channels as the suspected causes, `DISABLE_DOCTOR_COMMAND` and a `skillOverrides` entry
naming the skill, rather than asserting either as the reason. Detecting beats predicting either way: the variable's presence in the list says an operator
*could* have set it, never that they did.

Re-verify against current official documentation before treating a failed prerequisite as
authoritative. A stale *absence* claim reads exactly like a fresh
one.

## Absence classification: optional capability

Per the prerequisites-and-failure-behavior rules, absence here is **required for an optional
feature**, not required for correctness. So the pass:

- **warns visibly**, naming `/doctor` as the missing capability and which prerequisite failed;
- **states what goes unchecked**: the whole `CLAUDE.md` trim-and-migrate half, for which this work
  deliberately builds no replacement;
- **continues** with the documented reduced result, and completes normally.

It never degrades silently, and it never substitutes a local approximation of the trim. Reporting the
gap is the floor the design boundary sets; a silently skipped feature is a defect.

## What `/status` and `claude doctor` carry

This pass cannot observe three facts, and it does not grow a local approximation of them.
`/status` and `claude doctor` report them, each from a version the pointers state:

- whether organization policy loaded, from which source, and why it did not;
- a policy-helper refresh failure;
- which credential is in use when more than one is configured.

Hand the operator those commands. Do not infer the answers from the local managed files this pass
reads.

- **Pointer**: when handing the operator those commands, fetch
  [managed settings: read the source in /status](https://code.claude.com/docs/en/managed-settings#read-the-source-in-/status)
  and
  [managed settings: keys only a managed source can set](https://code.claude.com/docs/en/managed-settings#keys-only-a-managed-source-can-set)
  live. Those sections cover the policy line only; this file has found no docs section for the
  helper-failure or credential lines, so hand them to the operator as lines to look for, not as
  documented output.

## Its output is the delegated tier

Output the operator pastes in lands in the report's `delegated` section and **carries no idempotence
property at all**, neither the derived tier's exact equality nor the judged tier's stability tolerance.

The reason is structural rather than a matter of trust: a model-run delegate cannot contribute to
a determinism gate, and including it in either property would make the gate report a stability the
run does not have.

- **Pointer**: when deciding whether `/doctor` still runs as a model-driven skill, fetch
  [skills: check your setup with `/doctor`](https://code.claude.com/docs/en/skills#check-your-setup-with-/doctor)
  live.
