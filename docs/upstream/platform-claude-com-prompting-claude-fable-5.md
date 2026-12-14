# Upstream source: "Prompting Claude Fable 5"

This page records what this repository defers from two sections of Anthropic's
[Prompting Claude Fable 5](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5)
guide. Rows hold our decisions and our own descriptions of each idea, under the upstream-drift
convention's
[What a row may describe](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/upstream-drift/README.md#what-a-row-may-describe);
read upstream at each row's link for what it says.

The surfaces judged are the Fable doctrine in `plugins/playbooks/skills/fable-5/` and the prompts
and tools this repository writes. No model-adaptation chapter carries these rows, and none is made
for Fable 5.

## Sources

- **Pointer**: when a row needs the guide's wording, fetch the anchored section of
  [Prompting Claude Fable 5](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5)
  live.

Not read for this record: the guide's other sections. No row claims anything about their content.

## Row schema

**ID**: `G` rows come from the guide. **Model scope** is the scope the guide states. **Condition**
is when the row's disposition applies; a deferred row lands only once its condition holds.

## Attribution table

| ID | Idea (section link) | What it does | Model scope | Condition | Disposition |
|---|---|---|---|---|---|
| G1 | [Rare cases of context-budget concern](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5#rare-cases-of-context-budget-concern) | A prompt line reassuring the model about its remaining context, so it does not stop or hand off early | `fable-5` | Only where the model can see a remaining-token count and auto-compaction is on | **defer:** whether any surface shows the model such a count is tracked in [#21993](https://github.com/melodic-software/claude-code-plugins/issues/21993) |
| G2 | [Create a send-to-user tool](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5#create-a-send-to-user-tool) | A tool the model calls to send the user a message mid-turn | `fable-5` | Only once a custom interface of ours renders such a message | **defer:** recorded as a candidate; nothing is built |

## Decisions and follow-ups

Decided by the owner on 2026-12-14 (interview Q25 and Q29): both rows stay candidates until their
condition holds.

Open for the owner: none.

## License notice

The guide is Anthropic's documentation. This record copies no upstream text and takes ideas only;
it links every section it relies on.

- **Pointer**: when the guide's license is in question, fetch the page above live; no license
  statement was found on it.
