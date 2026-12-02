# The built-in `/output-style` command: records

Detail behind the `/output-style` Boundary section in [SKILL.md](../SKILL.md). "The extraction"
below is the `/harness-ops:inventory` extraction of the installed 2.1.333 binary, 2026-11-30.

| Decision | Pointer | As of | Recheck when |
|---|---|---|---|
| Offer `/output-style` to the person and never run it: the extraction lists it as a built-in command described as "List output styles or switch to one", user-invocable only (not model-invocable), hidden and gated | The extraction | 2026-11-30 | A release renames or removes it, un-hides it, changes its gating, or makes it model-invocable |
| Name no style: the person picks one when running the command; a terse built-in style exists | [Built-in output styles](https://code.claude.com/docs/en/output-styles#built-in-output-styles), the Concise row | 2026-11-30 | The page lists no terse built-in style |
| Call it a standing baseline | [Change your output style](https://code.claude.com/docs/en/output-styles#change-your-output-style), where the command saves the choice | 2026-11-30 | The page stops saving the choice to a settings file |

- **Pointer**: when maintaining the offer, read
  [Built-in output styles](https://code.claude.com/docs/en/output-styles#built-in-output-styles)
  for the terse style and
  [Change your output style](https://code.claude.com/docs/en/output-styles#change-your-output-style)
  for whether the choice lasts beyond the session and which settings file it writes.

## Why the verdict is complementary

The Concise style shapes every reply in later sessions too, but only replies. This skill's bare
posture lasts one session and also covers the prose a reader scans outside the chat (tickets,
pull-request bodies, changelogs), and a target run reshapes one text with a meaning guard and word
counts. The offer goes to the person because only the person runs the command.
