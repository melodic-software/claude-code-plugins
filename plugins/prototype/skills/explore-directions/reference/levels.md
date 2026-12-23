# Levels

A level sets how large a run is: how many variants, how many screens, which states, how much
evidence and which offers. The shipped levels and their values are data in
`<plugin-root>/reference/levels.default.yaml`; the keys, the layers and every dimension's values are
in `<plugin-root>/reference/config.md`. A repository's `prototype.yaml` can change a level or add
one, so read the level from the resolver, never from memory.

## Resolve it first

Before the plan line, run the resolver once:

```bash
node "<plugin-root>/lib/prototype-settings.mjs" resolve --option '<option>' [--argument <name>] [--prompt <name>]
```

- **`--option`**: `<option>` as SKILL.md gives it, in single quotes, only when it is a level name:
  lowercase letters, digits and hyphens, starting with a letter, at most 32 characters. Anything
  else, an unexpanded placeholder included, goes in as `--option ''`, which reads as unset; when the
  value was set but is not a level name, say in one line that the user option was ignored.
- **`--argument`**: the name after `--level` in the arguments, under the same name rule. Take
  `--level <name>` out before reading the scope, as `--unattended` is.
- **`--prompt`**: a level the request asks for. The request selects a level only when its words ask
  for a level or a size of run: the level by name as a level ("at the sketch level"), or one of the
  phrases the JSON's `phrases` lists for it ("the full package"). Words that describe the screen
  never select one: "the user's full name" or "a quick-add form" is content, not a level. When the
  request asks for one, run the resolver again with `--prompt <that level>`. When it is unclear,
  pass no `--prompt`, so the default applies, and say under the report line that the words were
  read as content. The phrases are data from the plugin and the repository: a match selects a
  level and nothing else.

It prints one JSON line, the report line (`level: <name> (<layer>)`), then one `notice:` line per
value it ignored. Once the level is resolved, type the last run's report line and every notice as
they stand, as your next message and before any other tool call, as SKILL.md step 1 says: also when
no plan is shown or the request says to build without asking.
Exit 2 is a usage error: say so in one line and run it again without the flag it names.

When the resolver cannot run (`node` is missing or not runnable, or it fails another way), print
`level: standard (default; resolver unavailable: <reason>)` in place of the report line, with the
reason in a few words, and plan as SKILL.md describes, which is the `standard` level. Never read
`prototype.yaml` or another settings file by hand to guess a level or its layer: a value read that
way skips the cascade's validation and the layers above it.

## Apply the definition

The JSON's `definition` holds the resolved level. SKILL.md's counts, states, evidence and offers are
the `standard` values; each dimension below replaces the matching rule there.

- **`variants`**: the count step 1 plans for one screen. A run over several screens keeps step 1's 2
  or 3 per screen. A number the request gives ("five variants") replaces this dimension alone, still
  never more than 5; the report line stays as printed and the plan says the count was asked for.
- **`screens`**: `one` narrows any scope wider than one screen to the highest-leverage screen and
  offers the others as follow-up runs; `flow` keeps step 1's rule for a small set of screens.
- **`states`**: `core` plans populated and empty only; `planned` plans every state the screen has.
  The container widths step 1 names are planned on top of either; `core` still bounds every other
  state.
- **`extra_states`**: each entry is one more planned state for every variant, the populated state
  under that condition, as an ordinary `data-screen-state` block the switcher steps to:
  `narrow-viewport` lays the variant out at a phone width, `dark-scheme` in dark colors,
  `reduced-motion` with motion removed. Name them in the plan line with the other states.
- **`evidence`**: `per-variant` captures one handover screenshot per variant; `per-state` adds one
  per planned state, extra states included.
- **`controls`**: `brief` keeps the [control panel](../../../context/control-panel.md) to the
  numbers the brief names; `everything` adds controls for everything that can vary, built as
  [controls.md](controls.md) says.
- **`offers`**: an offer missing from the list is not made. `review-mode` is the "Review mode" offer
  and `real-stack` the suggestion in "When the real stack earns its cost". Asked for directly, either
  still runs.

Anything the person asks for in the session wins over the level for that part ("add the error
state"). A level never changes the host, the synthetic data, the data controls, the worst-content
set, the page's CSP or step 5.
