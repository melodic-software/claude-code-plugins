# Step 4: Frontier-rounds Q&A

Read this before asking round 1 (skipped when `synthesize` was invoked; go directly to `../SKILL.md` "Step 5. Persist the PRD"). `<plugin-root>` and `use_ask_user_question` are resolved in `../SKILL.md` "Variables".

## Delivering frontier rounds

Ask in frontier rounds: each round surfaces every open question whose prerequisites are settled as one numbered set (grouped by PRD section), each with a recommendation; a question waiting on another open one joins the round after its prerequisite resolves. Render a round via `AskUserQuestion` only when the plugin's `use_ask_user_question` user config (resolved in `../SKILL.md` "Variables"; unexpanded or empty means off) is on and the round is independent questions that fit one `AskUserQuestion` call (the per-call question limit: <https://code.claude.com/docs/en/agent-sdk/user-input#limitations>). Inline prose otherwise.

Each recommendation carries a `Basis:` line: `verified` with the `file:line`, tool output, or URL it rests on, or `judgment` (non-consequential only). A consequential one (cross-repo, shared infrastructure, irreversible, or security) is grounded before it is presented, in the affected code plus its consumers and in external research that reads official docs first; route that work to the exploration or research capability, not here. One research cannot settle is withheld: ask the question open and name the evidence that would settle it, or record it under **Open questions**. A changed recommendation is restated as old → new → why. Contract: [`<plugin-root>/context/recommendation-basis.md`](../../../context/recommendation-basis.md).

Each candidate question first passes the self-answer step, [`<plugin-root>/context/self-answer.md`](../../../context/self-answer.md): a fact it settles is stated with its basis and source tag, not asked.

## Priority question shapes

Question shapes that recur, in priority order:

| Section | Highest-value surfacing question |
|---------|----------------------------------|
| Problem | "Whose problem is this, and what do they currently do instead?" |
| Goals | "If we ignore implementation, what changes for the user when this ships?" Then, once for the feature: "Which shortcut in building this would cost users something, and do we take it or not?" And for the Vision line: "Past this release, where do you want this to head?" |
| Non-goals | "What is explicitly out of scope so we don't drift?" Then: "For every new option, control or setting: what is it for?" Any that no one can explain lands in this section. |
| Users | "Who is the primary user. One persona or many? Walk me through their day before and after." |
| User stories | "Pick the one most-important journey: as a `<role>` I want to `<action>` so that `<outcome>`." |
| Success metrics | "How will we know it worked? Name the metric and the threshold. Adoption %, conversion %, time saved, error rate." Then: "Which repeated task that brings users back does this improve, and does the metric measure that task?" And: "What result would make us stop or kill this feature?" |
| Quality requirements | "Which of these does the feature touch, and where would a wrong guess change the design or a check grade it?", over Step 5's prompt list ([`persist.md`](persist.md) and [`<plugin-root>/skills/interview/context/nfr-prompts.md`](../../interview/context/nfr-prompts.md)) at the tier's depth. Ask for a measurable target only there. |
| Acceptance-criteria coverage | Asked once, per [`acceptance-criteria.md`](acceptance-criteria.md). Never one question per criterion. |
| Dependencies / risks | "What outside this team must exist or change for this to ship? What's the biggest risk?" |
| Assumptions | "What are we taking as true without proof, and what would show it false?" |
| Open questions | "What is genuinely undecided that `/planning:plan` needs an answer to?" |

## Stop condition

Stop asking once every required section has a resolved answer or an explicit "open question with recheck trigger".
