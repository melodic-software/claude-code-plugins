# The built-in `/output-style` command: verification record

Detail behind the `/output-style` Boundary section in [SKILL.md](../SKILL.md). Each row is a
four-part record: the claim, the basis it rests on, the date it was checked, and the event that
makes it worth checking again. "The extraction" below is the `/harness-ops:inventory` extraction of
the installed 2.1.333 binary, 2026-11-30.

| Claim | Basis | As of | Recheck when |
|---|---|---|---|
| `output-style` is a built-in command described as "List output styles or switch to one". User-invocable only (not model-invocable); the extraction marks it hidden and gated without naming the gate's condition | The extraction | 2026-11-30 | A release renames or removes it, or changes its invocability |

The documented basis is a pointer, not a row: the offer names `/output-style concise` for a
standing terse baseline only while the output-styles page lists a Concise style and says the choice
is saved in settings.

- **Pointer**: when deciding whether to offer `/output-style`, and which style to name, fetch
  [Change your output style](https://code.claude.com/docs/en/output-styles#change-your-output-style)
  and [Built-in output styles](https://code.claude.com/docs/en/output-styles#built-in-output-styles)
  live.

## Why the verdict is complementary

A built-in output style sets a terse tone for every session in a project and does nothing
ADHD-specific. This skill sets the ADHD rules for one session. The model offers `/output-style`
to the person because only the person runs it, and the two can run together.
