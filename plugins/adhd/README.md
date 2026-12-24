# adhd

A Claude Code plugin that shapes and restructures the assistant's output for a
reader with ADHD, and anyone who wants action-first, low-friction, digestible
responses. Two skills, one concern: arrange output so an ADHD brain can act on
it. `shape` sets a standing house style; `clarify` rescues one specific artifact.

| Skill | What it does |
|---|---|
| `/adhd:shape` | Shape responses to lead with the next action, number multi-step work, restate state, cap and rank lists, size work concretely, make wins visible, and cut preamble, recap, and closers |
| `/adhd:clarify` | Faithfully restructure a dense, decision-heavy message already on screen. Chunk it one-decision-at-a-time, define the session's jargon, and surface what you must decide; renders an HTML decision table for big content |

## What it does

### `/adhd:shape`, set the house style

The skill re-anchors ten output rules grounded in five facts about how an ADHD
brain reads: working memory is small, knowing is not doing, starting is the
hardest step, time reads as uniform, and dopamine is scarce. It shapes output
to lead with a concrete next action, number multi-step work, restate state
across turns, cap and rank lists at five, size work as Small, Medium or Large
with what makes it that size, make finished work visible, keep an error tone
flat, and drop preamble, recap, and closing pleasantries.

It knows when **not** to compress: an "explain / walk me through" request runs
full-length, a destructive action gets a confirmation first (safety over
brevity), a debug spiral pauses to name the wrong assumption, and a genuinely
ambiguous request earns one clarifying question.

### `/adhd:clarify`, rescue one dense artifact

Where `shape` governs how the assistant writes going forward, `clarify` acts once
on something already on screen: a wall-of-text interview round, a jargon-thick
design memo, a recommendation you have to re-read three times. It restructures
that exact artifact. One decision per chunk, a glossary of the session's own
shorthand, and the actual choices pulled to the surface, **faithfully**. The
move is restructure, never simplify: precision and reading level stay fixed;
only the arrangement changes (lowering the altitude is `education:explain`'s job
and turning it into a visual explainer is `education:illustrate`'s, both deliberately
disjoint concerns). Four hard fidelity rules keep a clarification of
a decision document from corrupting the decisions: operative terms quoted verbatim,
original item numbers kept as back-links, omissions named explicitly, and a
closing line that the clarification is a lens. Final answers are validated against the
original text. For big or decision-dense content it renders an HTML decision
table (item, recommendation, alternative, and what you're deciding, with rows
numbered so a terminal answer maps back) as a local HTML file by default, publishing it
through the Artifact tool only when `medium` resolves to `artifact`, and degrading to structured
terminal markdown where no file surface is useful. The shared medium resolver, which every view producer
uses, decides where the table goes from a `--medium` argument, the plugin's `medium`
option, the repository's `docs/conventions/rendered-views.yaml` team file, and its
untracked `.local.yaml` personal override. A team file can keep the table local but
never publishes it. The skill prints the resolver's report line, which names the
medium and what decided it.

## Triggering: on-demand, session-standing once invoked

`shape` is on-demand by design. It does **not** auto-fire on every message.
It surfaces when you ask for it in plain language ("ADHD-friendly",
"action-first", "give me the structured version", "cut the preamble") or when
you invoke `/adhd:shape` directly.

Once invoked, `shape`'s rules persist as a **standing instruction for the rest of
the session**. Invoke it once at the start of a session and every following
response is shaped, no need to repeat it. Invoke it whenever you want that
output shape; skip it when you don't. Turn it off mid-session with **"stop
shaping"** or **"normal output"**.

One durability caveat: the standing posture is content-based persistence, so
context compaction/summarization in a long session can erode it. If responses
stop being shaped after a compaction, re-invoke `/adhd:shape`.

`clarify` is on-demand too, but **one-shot, not session-standing**: it surfaces on
a plain-language cue ("make this clear", "clarify this", "help me digest this",
"break this down", "I can't parse this", "what am I actually deciding") or a direct `/adhd:clarify`,
acts on one artifact, and changes nothing about how later responses are written.
Its triggers are kept disjoint from `education:explain`'s comprehension cues ("I
don't get it", "explain simply") and from `education:illustrate`'s picture cues ("ELI5",
"draw me this") so the auto-firing skills route on intent, restructure faithfully
vs drop the altitude vs change the medium, rather than colliding on their shared
"previous response" default target.

### Deferred: deterministic zero-invocation always-on

Arming the shaping at every session start with **no** invocation at all is a
deliberate non-goal for this version, recorded here so it is not re-litigated:

- **Why it is not a `userConfig` switch.** A saved option reaches a skill only
  once that skill is already running; it cannot flip frontmatter or cause a
  skill to auto-invoke. So no config toggle can, by itself, turn on always-on.
  A switch that cannot act would be a dead knob. When re-deriving where a saved
  value can reach, fetch
  [Reference a saved value](https://code.claude.com/docs/en/plugins/manifest-reference#reference-a-saved-value)
  live.
- **A hook is the mechanism it would take.** When re-deriving which hook event
  can arm the rules at every session start, fetch
  [SessionStart](https://code.claude.com/docs/en/hooks#sessionstart) live.
  A hook is a code-execution trust surface, adopted only on demonstrated need,
  and the session-standing behavior above already covers the common case
  (invoke once, shaped for the rest of the session).
- **Trigger to build it.** Demonstrated demand for zero-invocation auto-arm.
  When that lands, the hook ships **off by default** (opt-in), so enabling the
  plugin never silently rewrites every response.

## Mutual exclusion with terse-for-tokens output shapers

Do **not** run this alongside a token-minimizing output shaper such as
[caveman](https://github.com/JuliusBrussee/caveman) at the same time. They pull
in opposite directions on the same axis, the shape of the assistant's output:

| | `adhd:shape` | caveman |
|---|---|---|
| Objective | Add structure and cues for reader accessibility | Strip words to save tokens |
| For | The human reading the output | The token budget |

Two output-shape disciplines active at once produce a contradictory,
unpredictable mix. Pick one for a given session. (There is no runtime coupling
between the plugins to enforce this. It is a usage guideline.)

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install adhd@melodic-software
```

## Configuration

Four optional settings and no setup skill or external tools. Enable the plugin
and invoke `/adhd:shape` or `/adhd:clarify`.

**`time_units`** (default off). Off, `/adhd:shape` sizes work relatively and
states no minutes, hours, days or weeks in an estimate. On, it may estimate in
time units. A time budget you state is kept in your words either way. Set it
per user with the `userConfig` option, or for a repository with a `time_units`
key in `docs/conventions/adhd.yaml` (schema: `schemas/adhd.schema.json`), which
wins over the option.

**`medium`** (default `auto`). Where `/adhd:clarify` sends its decision table.
The shared medium resolver reads it alongside the `rendered-views` convention
files; see `/adhd:clarify` above. Picking a value from a list needs Claude Code
v2.1.271 or later.

**`native_suggestions`** (`off` or `on`, default `off`, or `on` before Claude Code 2.1.334). Whether `/adhd:shape`
suggests a Claude Code command only you can run, such as `/output-style` for a
standing terse baseline. Set it per user with the option, or for a repository
with a `native_suggestions` key in `docs/conventions/adhd.yaml`, which beats the
option; a personal `docs/conventions/adhd.local.yaml` beats both. An invalid
value is named and that layer dropped. A run called with `--unattended` never
suggests one and, with the value `on`, writes `Withheld suggestion (unattended): /<name>`
instead; with `off` it writes neither.

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `time_units` | boolean | `false` | When on, /adhd:shape may state an estimate of work in minutes, hours, days or weeks; when off it gives a relative size (Small, Medium, Large) instead. A time budget you state is kept in your words either way. Default: off. |
| `medium` | string | `"auto"` | Where /adhd:clarify sends its decision table. auto (default): a local file, else the terminal, by content size, never published; terminal: no page; file: a local file, never published; artifact or hosted: a private Artifact. A table of 1-2 decisions stays in the terminal. |
| `branding` | string | *(none)* | Palette, type and logo overrides for rendered HTML pages as one JSON object matching branding in docs/conventions/rendered-views.yaml. Empty (default): shipped look. Repository team and personal override files win; invalid values are reported and ignored. |
| `native_suggestions` | string | `"off"` | Whether /adhd:shape suggests Claude Code commands only you can run, such as /output-style. off (default) hides them; on shows them in attended runs. A repository's native_suggestions in adhd.yaml beats this option. |

### How to set these

Set the options above for `adhd@<marketplace>`, replacing `<marketplace>` with the
marketplace you installed this plugin from:

- **In a session or headless:** [`/plugin` in a session](https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session) or
  [`claude plugin configure`](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure). The configure command is the preferred
  headless route in the [plugin-reconfiguration convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/plugin-reconfiguration/README.md), which records its limits.
- **By hand:** under [`pluginConfigs`](https://code.claude.com/docs/en/settings-reference#pluginconfigs) in your **user** settings.

Do **not** uninstall the plugin to reconfigure it: see [What an uninstall deletes and keeps](https://code.claude.com/docs/en/plugins/cli-reference#what-an-uninstall-deletes-and-keeps).
For a Claude Code release without `plugin configure`, see [Plugin install](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install).

### Upstream documentation

- [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration)
- [Plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
- [Plugin install options](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install)
- [Plugins and skills settings](https://code.claude.com/docs/en/settings-reference#plugins-and-skills)
- [Settings files and who they affect](https://code.claude.com/docs/en/settings#settings-files-and-who-they-affect)
- [Manage installed plugins](https://code.claude.com/docs/en/plugins/install#manage-installed-plugins)

<!-- END GENERATED: plugin options -->

## Attribution

`/adhd:shape` is reauthored, not forked, from
[ayghri/i-have-adhd](https://github.com/ayghri/i-have-adhd) (MIT): the ten
rules' substance is preserved, the wrapper is adapted to this marketplace's
discovery discipline (no auto-fire-on-any-message), and the prose is
rewritten. The underlying communication strategies adapt *The Adult ADHD Tool
Kit* by J. Russell Ramsay and Anthony L. Rostain from personal organization to
how an assistant shapes its output. `/adhd:clarify` is original to this plugin.

## License

MIT. Because this is a derivative reauthor, the plugin ships its own
[`LICENSE`](LICENSE) retaining the upstream copyright notice (Ayoub Ghriss)
alongside Melodic Software's, per the MIT requirement that the original
copyright and permission notice travel with substantial portions of the work.
