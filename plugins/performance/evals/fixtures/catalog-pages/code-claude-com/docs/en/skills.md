# Fixture page for https://code.claude.com/docs/en/skills#troubleshooting, https://code.claude.com/docs/en/skills#control-who-invokes-a-skill, https://code.claude.com/docs/en/skills#skill-content-lifecycle, https://code.claude.com/docs/en/skills

- Put the key use case first in the description, prune skills, invoke directly by name
- Route trivial tasks direct; mark heavy side-effect workflows disable-model-invocation
- Put critical instructions at the top of the skill, re-invoke it after compaction, move must-hold rules into hooks
- Raise the budget (`skillListingBudgetFraction` or `SLASH_COMMAND_TOOL_CHAR_BUDGET`) or trim descriptions
