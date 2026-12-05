# The built-in `/goal` command: verification record

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md). Each row is a four-part
record: the claim, the basis it rests on, the date it was checked, and the event that makes it
worth checking again. The condition shape and character limit are not recorded here: Step 1 reads
them live on every run.

| Claim | Basis | As of | Recheck when |
|---|---|---|---|
| `goal` is a built-in command described as "Set a goal Claude checks before stopping", argument `[<condition> \| clear]`, no alias | The `/harness-ops:inventory` extraction of the installed 2.1.284 binary (`builtin_commands.goal`) | 2026-09-29 | A release renames or removes `goal`, or changes its description or argument |
| It is user-invocable and not model-invocable | Same extraction: `user_invocable: true`, `model_invocable: false` | 2026-09-29 | A release changes its invocability |
| `/goal` is not always available, so this skill offers it only conditionally; when it is unavailable is read live | [goal: requirements](https://code.claude.com/docs/en/goal#requirements) |  |  |
| `/goal` keeps Claude working across turns until a condition holds, and can be cleared; what a bare `/goal` shows and which words clear a goal are read live | [goal: set a goal](https://code.claude.com/docs/en/goal#set-a-goal), [goal: check status](https://code.claude.com/docs/en/goal#check-status) and [goal: clear a goal](https://code.claude.com/docs/en/goal#clear-a-goal) |  |  |
| A goal's fate across a session resume and a `/clear` is read live for the Step 4 user note | [goal: resume with an active goal](https://code.claude.com/docs/en/goal#resume-with-an-active-goal) and [goal: clear a goal](https://code.claude.com/docs/en/goal#clear-a-goal) |  |  |
| `/goal` also runs outside an interactive session; which session kinds it runs in is read live | [goal: run non-interactively](https://code.claude.com/docs/en/goal#run-non-interactively) |  |  |
| `SetGoal` (renamed from `ProposeGoal`, which stays its alias) is a built-in tool described as "Set a session goal, a stop check that keeps Claude working until a separate evaluator confirms it is met, asking the user first unless their own words stated it"; model-invocable, not user-invocable, gated, deferred; not on the tools reference. Its siblings `GetGoal` (reads the active condition) and `PauseGoal` (pauses it until the person's next message) act on a goal already set, so this skill does not use them | The `/harness-ops:inventory` extraction of the installed 2.1.333 binary (`builtin_tools.SetGoal`, `aliases: ["ProposeGoal"]`); <https://code.claude.com/docs/en/tools-reference> has no row | 2026-12-01 | A release renames or removes the tool or its alias, changes its invocability or gate, or the tools reference documents it |
| A `SetGoal` condition is at most 500 columns, measured after canonicalizing for display (tabs expand to spaces and double-width characters count twice); a longer one is refused. The `/goal` command's own limit is read live in Step 1 and is not this one | The tool's input schema (`max(500)`) and its refusal string in the same 2.1.333 binary, read by string search. No upstream page documents the tool: <https://code.claude.com/docs/en/tools-reference> has no row and <https://github.com/anthropics/claude-code/blob/main/CHANGELOG.md> has no entry for it | 2026-12-01 | A release changes the cap or how the condition is canonicalized, or either upstream page starts documenting the tool |
| `ask_user` defaults to true (approval dialog), and the dialog shows whatever it says while a goal is already active; false sets the goal with no dialog and is meant only when the person's own words stated the outcome; the tool cannot clear a goal; it is refused in agent contexts, outside interactive local sessions, while plan mode is active, and when the person's settings disable model-proposed goals | The tool's schema and refusal strings in the same 2.1.333 binary, read by string search; undocumented upstream on the same two pages | 2026-12-01 | A release changes the `ask_user` default or any of these restrictions, or either upstream page starts documenting the tool |

## Why the verdict is complementary

`/goal` runs a condition; it does not write one. This skill writes the condition: it checks the
lever fits, drafts against the live shape, and proves the length with a counter. The person then
runs the native command with the drafted text. The model never arms a goal, so the two compose in
sequence and neither replaces the other. `SetGoal` only changes how the drafted text reaches
the person: a one-keypress approval instead of a paste. The person still decides. Because the
tool's cap and restrictions are known only from the binary, a wrong reading costs one refused
proposal and nothing more: the paste-ready `/goal` line is emitted whether or not the tool is
used.
