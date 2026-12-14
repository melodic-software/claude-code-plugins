# user-interface

Front door for interface design. An agent building anything a person or agent interacts with (CLI
output, a TUI, a prompt theme, a Claude Code mod, web or app UI) gets guidance that keeps the
project's existing look, reuses the design tools already installed, and fills only the gaps.

| Skill | What it does |
|---|---|
| `/user-interface:design` | Detect the project's design system and the installed design tools, route each concern to the best present source, and supply the plugin's own guidance where nothing covers it; its "Order of work" says which skill or concern to run next for a screen, from deciding a direction to the check before launch |
| `/user-interface:write-css` | Write or review CSS in any stack: discover the project's tokens, browser targets, lint rules and conventions first, fill only the gaps with modern techniques, and name each default used; review mode lints and reports without editing |
| `/user-interface:write-animation` | Decide whether an element should animate at all, then write one interface animation in the project's stack from its motion tokens and the stack's current docs, with reduced motion included; CSS goes through write-css; an existing animation is fixed from one named cause; `brief` settles the motion with you one question at a time and writes it down with no code |
| `/user-interface:audit` | Review interface code read-only, one concern at a time: the diff (default), the whole tree, one path or component in full, or every concern before a launch (`launch <path>` sweeps one path); the motion concern also finds where animation would help or must not go, why one drops frames, and which ones survive being interrupted (`interruptions`, in the running app after a yes); each finding with severity and evidence, and `--fix` applies only the changes you name from one numbered list of diffs |
| `/user-interface:glossary` | Name the design or front-end term for an effect, detail or behavior someone describes, tell near-synonyms apart, and ask for a reference image when no term fits |
| `/user-interface:setup` | Show each setting's value and the layer it came from, or change one key in one layer (user-invoked) |

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install user-interface@melodic-software
```

## How it routes

For each concern the order is:

1. The project's own design system, conventions and MCP servers.
2. This repository's enabled plugins.
3. Official publishers.
4. Community tools, with adoption breaking ties.
5. This plugin's own guidance.

A route made for one stack, such as Expo's own skills, comes before this repository's general skill
in a project on that stack, and applies to no other project.

The routes live in [`reference/routing.json`](reference/routing.json), validated by
[`reference/routing.schema.json`](reference/routing.schema.json).
[`scripts/detect.mjs`](scripts/detect.mjs) reports what the project and machine have, and which
installed routes are reachable.

[`scripts/count-raw-values.mjs`](scripts/count-raw-values.mjs) counts the colors, lengths, durations,
easing curves and shadows a project writes as literals, each with the properties that use it, so a
token set can start from the values already in use. It prints JSON and changes nothing.

The interface concerns live in
[`reference/concerns.json`](reference/concerns.json), validated by
[`reference/concerns.schema.json`](reference/concerns.schema.json) and
[`scripts/lib/concerns-validate.mjs`](scripts/lib/concerns-validate.mjs). Each row names the
reference files (spokes) `/user-interface:design` loads for that concern and that
`/user-interface:audit` judges against as one concern.

## Working one screen

Run one or two skills or concerns at a time and look at the screen between runs: decide, build on
the foundation and one material concern, refine, then review, and sweep the whole app, or one path
of it, before a launch. The order, the overlaps that get confused and the complaint-to-skill table are in
`/user-interface:design`, section "Order of work".

## Guidance

- [`reference/principles.md`](reference/principles.md): the working order, the usability heuristics,
  and the accessibility floor every medium keeps.
- [`reference/types/`](reference/types/): one file per interface type. The skill reads the file
  that matches, so a new type is a new file.
  - [`terminal.md`](reference/types/terminal.md): CLI output, TUIs, prompt themes, PowerShell,
    banners; `NO_COLOR`, non-TTY output and plain-text fallbacks.
  - [`mods.md`](reference/types/mods.md): Claude Code mod displays, building on terminal.md.
  - [`web.md`](reference/types/web.md) and [`app.md`](reference/types/app.md): project-first rules
    and pointers to platform guidelines.

## Configuration

Settings resolve through four layers. A later layer wins per key:

| Order | Layer | Where | Committed |
|---|---|---|---|
| 1 | plugin defaults | [`reference/defaults.yaml`](reference/defaults.yaml) | shipped |
| 2 | userConfig | the `css_*` options below, scalars only | no |
| 3 | team | `<home>/user-interface.{yaml,md}`, where `<home>` is the repository's convention home (default `docs/conventions`) | yes |
| 4 | personal | `<home>/user-interface.local.{yaml,md}` | no, gitignored |

YAML files hold settings and Markdown files hold prose; prose from the team and personal layers is read in that
order. Keys and allowed values are in [`reference/team.schema.json`](reference/team.schema.json):

| Key | Default | Values |
|---|---|---|
| `css.browser_target` | `baseline widely available` | a browserslist query |
| `css.techniques.disable` | `[]` | technique names to skip |
| `css.rules.disable` | `[]` | `hover`, `logical`, `outline`, `ease-in`, `color`, `transition-all`, `motion`, `duration` |
| `css.important` | `avoid` | `avoid`, `utilities-only`, `allow` |
| `css.layer` | `null` (the project's own layer order) | a cascade layer name |
| `css.token_fallback` | `ask` | `ask`, `propose-token`, `literal` |
| `css.concentric_radius.max_gap_px` | `24` | px: the widest gap at which a nested radius is still derived from its parent's |
| `css.border_px.hairline`, `.standard`, `.strong` | `0.5`, `1`, `2` | px: a high-density hairline, a standard border, an emphasis line |
| `css.edge_fade.length` | `2rem` | a CSS length: the fade band on an overflowing scroller |
| `css.edge_fade.stops_percent` | `10`, `90` | two percents: where that fade is full, start then end |
| `css.focus_ring.offset_px` | `2` | px between an element and its focus ring |
| `css.focus_ring.width` | `max(2px, 0.08em)` | a CSS length: the focus ring's width |
| `css.image_outline.opacity` | `0.1` | 0 to 1: the outline around an image |
| `css.elevation.light.raised`, `.raised_hover`; `css.elevation.dark.raised`, `.raised_hover` | a whole `box-shadow` value each, in `defaults.yaml` | a CSS `box-shadow` value: a raised card or panel at rest and hovered, per theme |
| `animation.easing.out`, `.in`, `.in_out`, `.drawer`, `.spring_stand_in`; `animation.easing_library.out.*`, `.in_out.*` | four cubic Bezier control points each, in `defaults.yaml` | a list of four numbers |
| `animation.duration_ms.press`, `.hover`, `.small`, `.medium`, `.large`, `.drawer`, `.page` | `160`, `150`, `200`, `250`, `300`, `300`, `400` | milliseconds: the value a recipe writes for the role, and the longest the role allows |
| `animation.duration_ms.hold` | `2000` | milliseconds: how long a hold-to-confirm control is held, and so how long its fill runs |
| `animation.duration_ms.ceiling` | `1000` | milliseconds: the longest a single transition runs on any surface; sequences, loops, spring settles and the hold-to-confirm fill are exempt |
| `animation.duration_ms.exit_factor` | `0.8` | the longest an exit runs, as a fraction of its entrance |
| `animation.delay_ms.group_warm`, `.tooltip`, `.indicator` | `300`, `500`, `150` | milliseconds: a group staying warm after it closes, and the wait before a first tooltip or a loading indicator shows |
| `animation.delay_ms.hover_intent`, `.idle_reset` | `100`, `1000` | milliseconds: the dwell before a hover starts a larger animation, and the wait before a pointer-following element returns to rest |
| `animation.delay_ms.repeat_start`, `.touch_repeat_start`, `.repeat_interval` | `400`, `600`, `60` | milliseconds: how long a stepper button is held before it repeats, with a mouse and by touch, and the gap between repeats |
| `animation.scale.press`, `.press_min`, `.enter`, `.enter_small`, `.swap_start` | `0.97`, `0.95`, `0.95`, `0.97`, `0.3` | 0 to 1: a pressed element, the lower limit `/user-interface:audit` reports a press scale below, an entering surface, a small entering element, an icon swapping in |
| `animation.scale.hover_max` | `1.02` | at least 1: the largest scale a hovered element takes |
| `animation.stagger_ms.interval`, `.interval_max`, `.max_total`, `.section`, `.word` | `40`, `80`, `300`, `100`, `80` | milliseconds between items, the widest gap `/user-interface:audit` accepts, from the first item's start to the last item's, between a section's large pieces, and between a headline's words |
| `animation.travel_px.small`, `.medium`, `.large` | `4`, `8`, `16` | px a surface travels: a nudge, a short rise or exit, an arrival from its edge |
| `animation.blur_max_px` | `20` | px, the largest blur an animated element takes |
| `animation.blur_px.soften`, `.swap` | `2`, `3` | px: a small blur that softens a transition, and the blur an icon takes as it swaps |
| `animation.collapsed_stack.step_px`, `.scale_step` | `14`, `0.05` | px, and a fraction of full size: how far back and how much smaller each item sits behind the one in front |
| `animation.ambient.amplitude_px`, `.period_ms` | `2`, `10000` | px and milliseconds: how far one small decorative element drifts, and one full cycle; keep the cycle outside `2500` to `5000` |
| `animation.countdown.tick_ms` | `1000` | milliseconds: the shortest tick at which a countdown's digits animate; a faster value swaps at once |
| `animation.scroll_reveal` | `on-request` | `on-request`, `conditional`, `ask`, `off`: when a marketing surface gets a scroll-triggered reveal |
| `animation.scroll_reveal_min_width_px` | `null` (no width recorded) | px: the narrowest width a scroll reveal runs at, recorded from your answer when the project has no one-column breakpoint |
| `animation.spring.bounce.default`, `.playful_max` | `0`, `0.3` | 0 to 1: default motion, and the most a playful interaction takes |
| `animation.spring.duration_s.default`, `.small` | `0.5`, `0.35` | seconds: the default spring, and a small element's |
| `animation.spring.response_s` | `0.3`, `0.4` | two numbers in seconds, low then high, for stacks that take damping and response |
| `animation.gesture.velocity_threshold`, `.velocity_threshold_large` | `0.11`, `0.5` | px/ms: the average speed since the drag started at which a small element's swipe dismisses it, and the release velocity at which a drawer or sheet dismisses |
| `animation.gesture.distance_threshold` | `0.4` | Fraction of its own travel, 0 to 1, past which a dragged element dismisses on release |
| `animation.gesture.deceleration_rate`, `.rubberband_constant` | `0.998`, `0.55` | momentum projection after a flick, and resistance past an edge |
| `animation.gesture.slop_px`, `.slop_px_fine` | `10`, `2` | px of travel before a drag commits: by touch or pen, and with a mouse |
| `animation.inspect_playback_rate` | `0.25` | 0 to 1: the slowed playback for checking motion by eye |
| `animation.skip_frequency` | `100` | uses per day above which an action takes no animation |
| `animation.opportunities_max` | `7` | the most suggestions `/user-interface:audit opportunities` lists for a whole app |
| `animation.cleanup_order` | `removal`, `review`, `opportunities`, `performance` | a list of `removal`, `review`, `opportunities`, `performance`: the passes `/user-interface:audit cleanup` runs, in order |
| `color.border.dark_solid_l`, `.light_alpha` | `0.285`, `0.08` | 0 to 1: a solid border's OKLCH lightness in a dark theme, a translucent border's alpha in a light one |
| `color.dark_mode.brand_desaturation_percent` | `20`, `30` | two percents, low then high: how far a brand color is pulled back on a large fill in a dark theme |
| `color.gradient_max_per_screen` | `1` | a whole number, 0 or more: the most gradients one screen holds |
| `color.hover_mix_percent` | `15` | percent of black mixed into a base color for its hover shade |
| `color.illustration_max_colors` | `3` | the most colors an illustration uses |
| `color.overlay_alpha` | `0.2` | 0 to 1: a translucent fill on a small control |
| `color.ramp.chroma_percent` | `30`, `85` | two percents of the sRGB chroma ceiling: at the ramp's ends, at its peak |
| `color.ramp.endpoints_l` | `0.97`, `0.22` | two OKLCH lightnesses: the lightest step, the darkest step |
| `color.ramp.hue_spread_max_deg` | `10` | degrees: the largest hue spread across a ramp |
| `color.subtle_mix_percent` | `12` | percent of the base color mixed into the surface for a subtle tint |
| `color.triage.light_surface_min_l` | `0.6` | OKLCH lightness above which a surface reads as light |
| `color.triage.near_black_l` | `0.25`, `0.75`, `0.3` | three lightnesses: a near-black surface's highest, the lowest for text on it, the bottom of the mid-tone band |
| `color.triage.near_white_l` | `0.85`, `0.45` | two lightnesses: a near-white surface's lowest, the highest for text on it |
| `design_system.starting_set.color_roles`, `.type_sizes`, `.radii`, `.shadows`, `.durations` | `10`, `5`, `3`, `2`, `2` | how many of each token `/user-interface:design` proposes for a new design system |
| `icon.filled_below_px` | `12` | px under which an outline icon swaps to filled |
| `icon.label_gap_px` | `6`, `8` | two numbers in px, low then high: the gap between an icon and its label |
| `icon.label_gap_em` | `0.5` | em: the gap between an icon and its label when it scales with the text |
| `icon.size_em` | `1` | em: an icon sized by the text beside it |
| `icon.size_px` | `12`, `16`, `20`, `24`, `48` | five sizes in px an icon is drawn at, smallest first |
| `layout.breakout_width`, `.content_width`, `.grid_track_min_width` | `80rem`, `1200px`, `16rem` | CSS lengths: the content grid's wide track, the content cap, an intrinsic grid's smallest track |
| `layout.media_aspect_ratio`, `.media_small`, `.panel_max_height` | `16 / 9`, `3.5rem`, `80dvh` | CSS values: an image box's ratio, a small media box, a scrolling panel's height limit |
| `layout.sidebar_width` | `20rem`, `50%` | two CSS values: a sidebar's ideal width, and the container share at which it stacks |
| `layout.simple_page_columns`, `.terminal_min_columns`, `.z_index_stray_above` | `8`, `80`, `100` | a simple page's column count, the narrowest terminal in columns, the z-index above which a stray value is a finding |
| `performance.image_max_kb`, `.search_debounce_ms`, `.virtualize_min_items` | `300`, `300`, `200` | the photo weight an audit flags, a search request's debounce, the rows a bounded list can reach past which it is virtualized |
| `performance.cold_check.desktop_width_px` | `1350` | px: the desktop width a page's first load is checked at; the phone width is `touch.check_width_px` |
| `performance.cold_check.network.rtt_ms`, `.down_kbps`, `.up_kbps` | `562.5`, `1474.56`, `675` | milliseconds and kilobits per second: the slowed connection that load is checked on |
| `performance.cold_check.cpu_slowdown.phone`, `.desktop` | `4`, `1` | how many times slower the processor runs at each width |
| `radius.s`, `.l` | `4px`, `1.25rem` | CSS lengths: small and large corner radii |
| `spacing.xs`, `.s`, `.m`, `.l` | `0.5rem`, `1rem`, `1.5rem`, `2rem` | CSS lengths: the spacing steps |
| `spacing.control_padding` | `0.75rem`, `1.25rem` | two CSS lengths: a control's block and inline padding |
| `spacing.flow` | `1lh`, `2em`, `0.5em` | three CSS lengths: between paragraphs, before a heading, after a heading |
| `spacing.optical_icon_px` | `2` | px trimmed from a control's padding on its icon's side |
| `spacing.section` | `clamp(3rem, 1rem + 6vw, 8rem)`, `6rem` | two CSS lengths: a page section's fluid vertical padding, and its fallback |
| `states.copy_confirm_ms`, `.wait_indicator_ms` | `1500`, `400` | milliseconds: a copy confirmation's stay, and the wait past which an indicator must show |
| `states.toast_reading_wpm` | `200`, `250` | two reading speeds in words per minute, low then high, a toast's duration is computed from |
| `states.toast_min_ms`, `.toast_visible_max` | `4000`, `3` | the shortest a toast stays in milliseconds (a stricter team can set `5000`), and the most toasts shown at once, where `1` means one at a time |
| `typography.long_form_body_px` | `18` | px, at least `16`: long-form reading text, written in `rem` |
| `typography.fluid_body.min_rem`, `.preferred_rem`, `.preferred_vw`, `.max_rem` | `1`, `0.75`, `1`, `1.75` | a fluid body size's clamp parts; `min_rem` at least `1` |
| `typography.fluid_scale.narrow_rem`, `.wide_rem`, `.size_narrow_rem`, `.size_wide_rem`, `.ratio_narrow`, `.ratio_wide`, `.space_m_factor`, `.space_l_factor` | `20`, `77.5`, `1.125`, `1.25`, `1.2`, `1.25`, `1.5`, `2` | a fluid type and space scale's inputs; `size_narrow_rem` at least `1` |
| `typography.fluid_max_ratio` | `2.5` | the most a fluid font size's maximum may be as a multiple of its minimum |
| `typography.line_height.body` | `1.5`, `1.6` | two numbers, low then high: reading text's leading |
| `typography.line_height.heading` | `1.2`, `1.35` | two numbers, low then high: headings' leading, larger headings toward the low end |
| `typography.line_height.display` | `1.1` | display text's leading |
| `typography.measure_ch` | `65` | ch: the reading column's width |
| `typography.measure_ch_range` | `45`, `75` | two numbers in ch, low then high: how long a line of reading text runs; only a longer line is a finding |
| `typography.small_text_px.caption`, `.control`, `.min` | `13`, `14`, `12` | px: captions, controls, the lowest size without a stated reason |
| `touch.both_axes_activation` | `tap-to-activate` | `tap-to-activate`, `always-active`: whether a touch element that needs both axes waits for a tap before it takes gestures |
| `touch.check_width_px`, `.check_height_px`, `.fixed_width_hunt_px` | `375`, `629`, `340` | px: the narrow width and small viewport height a page is checked at (one phone, so change them together), and the width above which a fixed width is a finding |
| `touch.target_desktop_px` | `40` | px, at least `24`: the hit area on a fine-pointer desktop |
| `routing` | none | route rows, `disable` and `deny`, team layer; the personal file may set only `deny` |

The `css` keys are read by `/user-interface:write-css`; its
[`configuration.md`](skills/write-css/reference/configuration.md) says what each one changes. The
`animation` keys are taste defaults that apply only where the project has no motion tokens of its
own; `/user-interface:write-animation` reads them all, and write-css reads the curves and durations.
`animation.cleanup_order` and `animation.opportunities_max` are the exceptions: they set the pass
order of the motion concern's `cleanup` sub-mode in `/user-interface:audit` and the length of its
`opportunities` list, and no other skill reads them.
The `typography` key is read through the `typography` concern by `/user-interface:design` and
`/user-interface:audit`, and applies only where the project has no type tokens for long-form text;
the config check refuses a value under the `16px` body floor.
The `touch` key is read through the `touch` concern by `/user-interface:design` and
`/user-interface:audit`, and by `/user-interface:write-css`'s
`gesture-surface-that-claims-only-its-axis` recipe; it applies only where the project has no
pattern of its own for these elements.
The `spacing` key is read by `/user-interface:write-css` and applies only where the project has no
spacing tokens for controls. How a skill writes any key's value is in
[`reference/values.md`](reference/values.md).
`routing` is validated and shown by `/user-interface:setup check`, and `/user-interface:design`
routes from the bundled rows with it applied: a row with a bundled concern and id overrides that
row key by key, a new row adds a route, and `disable` and `deny` skip routes (a `deny` skip names
the file that denied it). A team file that cannot be read leaves the bundled routes, with a disclosure.
A personal `routing.deny` in `<home>/user-interface.local.yaml` skips routes for you alone, on top
of the team's: list a row id or a name its `detect` names, such as `Artifact` to keep pages as local
files instead of publishing them to claude.ai. It only removes routes; `rows` and `disable` there
are refused.

**Provenance.** `scripts/detect.mjs --config` prints every resolved value with the layer that
supplied it, and `/user-interface:setup check` shows them as a table. A `userConfig` provenance on
a `css_*` option does not prove you set it: a `default` declared in `plugin.json` can reach a skill
as if it were stored (probe record:
[`docs/extensibility-contract-smoke-tests.md`](../../docs/extensibility-contract-smoke-tests.md),
Test D).

**Changing a value.** `/user-interface:setup apply <key>=<value>` writes the team file;
`--local` writes the personal file, adding `<home>/*.local.*` to `.gitignore`. Set a `css_*` option through `/config` or the routes under Options below.

**What does not vary, and why:**

- The layer order and file locations: every skill reads settings through one resolver, so no skill
  names a path. [ADR 0075](../../docs/adr/0075-resolve-plugin-settings-through-one-four-layer-cascade-and-a-bound-convention-home.md)
  records the layers and paths.
- A design system the project already has outranks every configured value: the plugin's job is to
  keep the project's look.
- `routing` rows and `disable` are accepted only in the team file: a personal layer must not change
  which tool a whole team's agents use without review. A personal `routing.deny` only adds to the
  team's deny, so it removes routes for one user and never adds, re-ranks or re-enables one.
- `*.disable` lists add up across layers: a personal file cannot quietly re-enable what the team
  turned off.
- Block-style YAML only: the bundled parser rejects flow mappings (`{`), so a file using them is
  reported invalid.

`/user-interface:write-css` also holds these fixed, as its
[`configuration.md`](skills/write-css/reference/configuration.md) records:

- The topic split of its reference files: techniques are filed by topic, never by source, so a
  later CSS source merges into the same files.
- The review output sections (`## Findings`, `## Suppressed`, `## Judgment`) and the review
  script's exit code (0 clean, 1 findings, 2 usage error or crash): callers rely on them.
- The four-step process order (detect, identify and research the stack, answer the stack
  checklist, verify the compiled output): the checklist needs what the first two steps found.
- Project-first precedence: the project's design system, conventions, lint config and layer
  system outrank every configured value and every default.

## Options

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `account_tools_enabled` | boolean | `true` | Route to tools that need an account, login or API key (Claude Design, Figma, axe) when installed and reachable; false uses only account-free tools. Paid tools only when nothing free fits. Only Claude Design (interactive sessions) and Figma are tested; the rest stay deferred. |
| `css_browser_target` | string | *(none)* | Browserslist query for the browsers CSS must support when the project has no browserslist config, such as "baseline widely available". Empty uses the plugin default. A team or personal convention file overrides it. |
| `css_important` | string | `"avoid"` | When !important is acceptable: avoid (default), utilities-only, or allow. A team or personal convention file overrides it. |
| `css_layer` | string | *(none)* | The cascade layer new CSS goes in. Empty follows the project's own layer order. A team or personal convention file overrides it. |
| `css_token_fallback` | string | `"ask"` | When no design token matches a value: ask (default), propose-token, or literal. A team or personal convention file overrides it. |

### How to set these

Set the options above for `user-interface@<marketplace>`, replacing `<marketplace>` with the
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
