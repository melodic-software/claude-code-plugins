# Configuration

Every `css` and `animation` setting, the two `color` mix percentages, `spacing.control_padding` and `touch.both_axes_activation` resolves through the plugin's four config layers and reaches
this skill as `config.values`, with the layer behind each in `config.provenance`. The layer order,
locations and merge rules belong to the resolver and the plugin README's Configuration section;
keys and allowed values to `<plugin-root>/reference/team.schema.json`. Never name a layer path from
memory.

## Settings

| Key | What it changes in this skill | Where it can be set |
|---|---|---|
| `css.browser_target` | the target when there is no `--target` and no project browserslist | every layer; userConfig `css_browser_target` |
| `css.techniques.disable` | technique slugs (as marked in the topic references) never used; a slug no topic reference carries disables nothing | files only; lists add up across layers |
| `css.rules.disable` | always-on rule ids turned off; the review script suppresses their findings | files only; lists add up across layers |
| `css.important` | when `!important` may appear: `avoid`, `utilities-only`, `allow` | every layer; userConfig `css_important` |
| `css.layer` | the layer new CSS goes in when the project has no layer system | every layer; userConfig `css_layer` |
| `css.token_fallback` | what happens when no token matches: `ask`, `propose-token`, `literal` | every layer; userConfig `css_token_fallback` |
| `css.concentric_radius.max_gap_px` | the widest gap (border width plus padding) at which the `concentric-nested-radius` recipe still derives a nested radius from its parent's | files only; shared with the `shape-and-depth` concern and `scripts/nested-radius.mjs` |
| `css.border_px.hairline`, `.standard`, `.strong` | the line widths recipes write: a hairline, a separating border or media outline, an emphasis line such as a tab indicator | files only |
| `css.elevation.light.raised`, `.raised_hover`, `css.elevation.dark.raised`, `.raised_hover` | the whole `box-shadow` value of a raised card or panel at rest and hovered, per theme | files only |
| `css.focus_ring.width`, `css.focus_ring.offset_px` | the `one-focus-ring-with-focus-visible` ring's width (floored at 2px) and offset | files only |
| `css.edge_fade.length`, `css.edge_fade.stops_percent` | the fade band in `styles-that-apply-only-when-a-scroller-overflows` | files only |
| `css.image_outline.opacity` | the opacity of the outline around an image | files only |
| `animation.easing.*`, `animation.easing_library.*` | the `out`, `in`, `in_out`, `drawer` and `spring_stand_in` curves written when the project has no easing tokens, and the named curve library | files only; shared with `/user-interface:write-animation` |
| `animation.duration_ms.*`, `animation.stagger_ms.*`, `animation.blur_max_px` | the `press`, `hover`, `small`, `medium`, `large`, `drawer`, `page` and `hold` role limits and the exit factor the `duration` rule and the motion tokens use, with `large` the ceiling the review script checks; stagger interval and group total; the blur ceiling | files only; shared with `/user-interface:write-animation` |
| `animation.scale.press` | the scale the `press-feedback` recipe gives a pressed control | files only; shared with `/user-interface:write-animation` |
| `animation.travel_px.*` | how far a surface travels on hover, entrance or exit in the motion and show-and-hide recipes | files only; shared with `/user-interface:write-animation` |
| `animation.scale.enter`, `animation.scale.enter_small` | the scale a surface or a small element starts from when it scales in | files only; shared with `/user-interface:write-animation` |
| `color.hover_mix_percent`, `color.subtle_mix_percent` | how much of the second color the hover and subtle-tint mixes in `foundations.md` take | files only; shared with the `color` concern |
| `spacing.control_padding` | the block and inline padding of the `label-centered-on-its-letters-with-text-box` recipe's buttons | files only |
| `touch.both_axes_activation` | whether the `gesture-surface-that-claims-only-its-axis` recipe gives an element that needs both axes `touch-action: none` from the first render (`always-active`) or only once a tap activates it (`tap-to-activate`) | files only; shared with the `touch` concern |

Per run, the skill's arguments vary the rest: `--target` (browser target), `--no-lint` (whether the
bundled linter runs), `--show-suppressed` (whether config-suppressed findings are listed one by
one). `routing` belongs to `/user-interface:design`, not to this skill.

`/user-interface:setup check` shows each value and its layer; `/user-interface:setup apply` changes
one key in one layer.

## What does not vary, and why

- **The topic split of the reference files.** Techniques are filed by topic (foundations, layout,
  spacing and shape, text and media, interaction, motion, show and hide, scroll and viewport), never
  by source, so a later CSS source merges into the same files instead of adding a parallel set.
- **The review output sections and exit codes.** The three sections (`## Findings`,
  `## Suppressed`, `## Judgment`) and the script's exit code (0 clean, 1 findings, 2 usage error or
  crash) are a contract for whatever calls the script or reads the review.
- **The four-step process order.** Detect, identify and research, answer the checklist, verify the
  output: the checklist in step 3 can only be answered from what steps 1 and 2 found.
- **Project-first precedence.** The project's design system, conventions, lint config and layer
  system outrank every configured value and every default here. The skill exists to fit the
  project, so no setting can make it override the project.
