# The style lab

Read this for `/prototype:build-generator lab`: the person has no target and will know the look when
they see it. The lab shows many pieces at once, the person picks, and each round grows from the
picks. It ends in a style note that a later build can follow without the lab.

## Before the first round

Run the route and the research in [visual-research.md](visual-research.md) when the subject is a vibe,
and settle the rules with the person. Sort them into rules, modes and knobs as that file says: the
modes and knobs are what the lab varies. The pieces follow its render contract, so each one is a
config with a seed.

Build the lab as SKILL.md's "Build it" says for route, save endpoint and disposability, under a
route such as `/lab/<slug>`.

## A round

1. **Show `lab.batch_size` pieces.** In the first round, spread them across the modes and the full
   range of each knob. In a later round, seed them from the picks: vary each pick's config, and
   combine two picks in some. Keep the picks themselves on the page for comparison.
2. **Number every piece** beside it, never inside it: a number in the artwork reads as part of the
   design. Numbers run on across rounds, so one number always means one piece.
3. **Open any piece at full size.** A click shows it alone at the size it will ship at. The grid is
   for choosing what to open, and the pick is made at full size.
4. **Save the picks.** The person marks the pieces they like, or names the numbers in the
   conversation. The lab keeps `picks.json` in its own folder: the number of rounds shown and the
   config of every pick.

```json
{ "rounds_shown": 3, "picks": [{ "round": 2, "number": 27, "config": { "seed": 4127, "weight": 0.6 } }] }
```

## When the rounds stop

Judging tires people, and late picks in a long session are worse ones. Before building a round, read
`rounds_shown` in `picks.json` (a missing file is 0 rounds and no picks):

- **The person names a keeper**: stop and write the style note.
- **`rounds_shown` has reached `lab.max_rounds`**: build no further round, also when asked for one.
  Say the limit is reached, name the setting, and write the style note from the picks so far. When
  nothing was ever picked, say that no direction came out of the lab and go back to the research.
- **Otherwise** build the next round and add one to `rounds_shown`.

## The style note

One markdown file where the project keeps design decisions. It stands alone: whoever reads it has
never seen the lab.

```markdown
# <name of the style>

## Values
- <what>: <the real value>. <why it is this value>

## Does not belong
- <what to leave out>. Instead: <what belongs there>

## Exemplars
<each one embedded whole: its config, or its markup>
```

- **Values** come from the picks' configs, never from memory, and every one has its reason.
- **Does not belong** comes from what the person passed over. Every entry names what belongs instead.
- **Exemplars** are a few picks that differ from each other. How many:
  [Use examples effectively](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices#use-examples-effectively).

**Have a fresh agent check it.** Give a subagent the note alone and have it make one new piece. Show
that piece to the person beside the picks. Where it misses, the note is missing a value or a reason:
fix the note and check again.

Then close the lab as SKILL.md's "Harvest and delete" closes a tool. The style note is the output;
the route, the pieces and `picks.json` go.
