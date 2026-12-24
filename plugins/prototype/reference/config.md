# prototype: settings

The key contract for the `prototype` plugin. Every key is optional: with nothing set, each skill
runs on the defaults below. Each key is defined in
[`schemas/prototype.schema.json`](../schemas/prototype.schema.json) and described here; no other
file restates them.

## Layers

Keys resolve through the four layers of
[ADR 0075](https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/docs/adr/0075-resolve-plugin-settings-through-one-four-layer-cascade-and-a-bound-convention-home.md),
lowest first; a later layer wins key by key:

| Order | Layer | Where |
|---|---|---|
| 0 | default | the Default column below |
| 1 | userConfig | the plugin's `userConfig` option of the same name (`level` and `native_suggestions`) |
| 2 | team | `<home>/prototype.yaml`, tracked |
| 3 | personal | `<home>/prototype.local.yaml`, gitignored |

`<home>` is the convention home the repository's pointer line binds, `docs/conventions` when it
binds none. Both file layers are skipped when the repository declined a home, when the project is
not a git working tree or is the user's home or above it, or when the home cannot be resolved; the
resolver says which. Above the four layers, for one run, a level the request names wins, and the
`--level` argument wins over that.

[`lib/prototype-settings.mjs`](../lib/prototype-settings.mjs) resolves the keys through the
plugin's copy of the shared cascade and prints one JSON line, the report line
`level: <name> (<layer>)`, where `<layer>` is `argument`, `prompt`, `personal`, `team`, `userConfig`
or `default`, then one `notice:` line per value it ignored.

**Invalid values.** A value the schema refuses, or a `level` that names no level, is named with its
file (or `userConfig`), key and value, and its layer is dropped for that key: a valid higher layer
still wins, otherwise the default; a lower layer's value is never used. An invalid personal value
leaves the team value standing. An invalid value never stops the run.

## Keys

| Key | Values | Default | Reader |
|---|---|---|---|
| `level` | the name of a level in the resolved `levels` map | `standard` | `/prototype:explore-directions` step 1, by the skill's `reference/levels.md` |
| `levels` | a map of level name to its definition, below | the shipped levels in [`levels.default.yaml`](levels.default.yaml) | same |
| `native_suggestions` | `on`, `off` | `off`, or before Claude Code 2.1.334 `on` | `/prototype:explore-directions`' Boundary section, which suggests `/design`, a Claude Code command only the person can run. Beats the `native_suggestions` option; the personal override beats it. A run called with `--unattended` never suggests it and with the value `on` writes `Withheld suggestion (unattended): /design` instead. With `off` it writes neither. |
| `lab.batch_size` | integer 2 to 100 | `20` | `/prototype:build-generator lab`: how many numbered pieces one round shows |
| `lab.max_rounds` | integer 1 to 50 | `10` | same: how many rounds it shows before it stops |
| `research.min_rules` | integer 1 to 50 | `5` | `/prototype:build-generator`'s visual research: the fewest rules it returns |
| `research.max_rules` | integer 1 to 50 | `10` | same: the most rules it returns |

`native_suggestions` is a scalar, nearest-wins over the option, the team file and the personal
override; the skill reads it from the layers by the rule in its own body, not through
`prototype-settings.mjs`. A value other than `on` or `off` is named with its file, key and value, and
that layer is dropped: a valid higher layer still wins, otherwise `on`, never a lower layer's value.

The `lab` and `research` keys have no `userConfig` option. `/prototype:build-generator` reads each
one itself, nearest-wins over the personal override, the team file and the default, and treats an
invalid value as the paragraph above says. When `research.min_rules` resolves above
`research.max_rules`, it names both and uses both defaults.

`level` is checked against the names `levels` resolves to, not a fixed list, so a team file can add
a level. `/prototype:pressure-test` does not read any key.

`levels` merges per dimension: a file that sets `levels.full.variants` changes that one value and
keeps the rest of `full`, and a new name adds a level beside the shipped ones. Both file layers may
set it. A level name is lowercase letters, digits and hyphens, at most 32 characters. A level counts
only when it sets every dimension marked required below, from any layer; one that does not is named
in a notice and is not a level, so a `level` naming it is invalid.

| Dimension | Required | Values | Meaning |
|---|---|---|---|
| `variants` | yes | integer 1 to 5 | variants planned for one screen |
| `screens` | yes | `one`, `flow` | `one` narrows the run to one screen; `flow` lets a small set of screens in one flow be one run |
| `states` | yes | `core`, `planned` | `core` builds populated and empty; `planned` builds every state the screen has |
| `extra_states` | no (`[]`) | list of `narrow-viewport`, `dark-scheme`, `reduced-motion` | states each variant also builds, each the populated state under that condition |
| `evidence` | yes | `per-variant`, `per-state` | handover screenshots: one per variant, or also one per state |
| `controls` | no (`brief`) | `brief`, `everything` | `brief` puts on the control panel only the numbers the brief names; `everything` adds controls for everything that can vary ([control panel](../context/control-panel.md)) |
| `offers` | no (`[]`) | list of `review-mode`, `real-stack` | which offers the run may make when their condition holds |
| `phrases` | no (`[]`) | list of strings | phrases a request uses to ask for this level's size of run, besides naming the level; never a word a screen's content would use, such as `full` or `quick` |

A team file that adds a level:

```yaml
level: design-system
levels:
  design-system:
    variants: 4
    screens: one
    states: planned
    evidence: per-state
    phrases: [the design-system pass]
```
