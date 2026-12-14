# Upstream source: "Prompting Claude Fable 5.1"

This page records what this repository takes from, already has, or defers in three sections of
Anthropic's
[Prompting Claude Fable 5.1](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1)
guide. Rows hold our decisions and our own descriptions of each idea, under the upstream-drift
convention's
[What a row may describe](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/upstream-drift/README.md#what-a-row-may-describe);
read upstream at each row's link for what it says.

The surfaces judged are the Fable 5.2 doctrine in `plugins/playbooks/skills/fable-5/` and the tools
this repository writes. No model-adaptation chapter carries these rows: Fable 5.1 has no chapter of
its own, and the doctrine's meta-rule 3 sends it to read none.

## Sources

- **Pointer**: when a row needs the guide's wording, fetch the anchored section of
  [Prompting Claude Fable 5.1](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1)
  live.

Not read for this record: the guide's other sections. No row claims anything about their content.

## Row schema

**ID**: `G` rows come from the guide. **Model scope** is the scope the guide states. **Condition**
is when the row's disposition applies; a deferred row lands only once its condition holds.

## Attribution table

| ID | Idea (section link) | What it does | Model scope | Condition | Disposition |
|---|---|---|---|---|---|
| G1 | [Search triggering at low effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1#search-triggering-at-low-effort) | A prompt line that nudges the model to search when its effort is low | `fable-5-1` | Only in an agent that runs at low effort | **already have:** [`calibration.md`](https://github.com/melodic-software/claude-code-plugins/blob/a50f1eac18b8ae0875ee7976e33388feff59534f/plugins/playbooks/skills/fable-5/context/calibration.md?plain=1#L18) binds the check rule harder at low effort and points at this section. No standing nudge is added |
| G2 | [Leave room for long outputs at xhigh and max effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1#leave-room-for-long-outputs-at-xhigh-and-max-effort) | A prompt note that leaves output room for a long deliverable at the top effort levels | `fable-5-1` | Only on a prompt that asks for a long deliverable at `xhigh` or `max`, taking the limit from `CLAUDE_CODE_MAX_OUTPUT_TOKENS` where it is set | **defer:** no standing instruction; added to such a prompt when one is written |
| G3 | [Reduce safeguard false positives](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1#reduce-safeguard-false-positives) | Keep base64-encoded data out of the model's context | `fable-5-1` | Tools this repository writes | **take:** the `mcp-tools` audit checklist's [tool-results record](https://github.com/melodic-software/claude-code-plugins/blob/19ca6fb40e21ed163ca699b7f9fce330588c98fd/plugins/mcp-tools/skills/audit/reference/checklist.md?plain=1#L200-L205). A search of the owned MCP and mod tools found none returning base64 |

## Decisions and follow-ups

Decided by the owner on 2026-12-14 (interview Q23 and Q24): each row applies only under its
condition, never as a standing instruction.

Open for the owner: none.

## License notice

The guide is Anthropic's documentation. This record copies no upstream text and takes ideas only;
it links every section it relies on.

- **Pointer**: when the guide's license is in question, fetch the page above live; no license
  statement was found on it.
