# Independent sources for user-interface defaults

The `user-interface` plugin's defaults in
[`reference/defaults.yaml`](../../plugins/user-interface/reference/defaults.yaml) take their
number, in order, from the course records ([`aiforui-course.md`](aiforui-course.md), then
[`animationsdev-course.md`](animationsdev-course.md)), then Emil Kowalski's latest source
([`emilkowalski-skills.md`](emilkowalski-skills.md)), then the independent sources below. A key with none of these is a heuristic, listed under
[Heuristic keys](#heuristic-keys). This page names, per key, the independent sources its
default rests on; each source is read live, and the value lives only in `defaults.yaml`. A team
changes any of these keys through its config, and a project's own tokens beat them.

| Key | Sources |
|---|---|
| `animation.easing.in` | [Material Components Android motion](https://github.com/material-components/material-components-android/blob/master/docs/theming/Motion.md) (the standard accelerate curve, the same four numbers), [Carbon motion tokens](https://github.com/carbon-design-system/carbon/blob/main/packages/motion/src/tokens.ts) (the exit curves, the same accelerating shape) |
| `animation.easing.in_out` | [Tailwind CSS v4.3.5 theme](https://github.com/tailwindlabs/tailwindcss/blob/v4.3.5/packages/tailwindcss/theme.css), [Material UI transitions](https://github.com/mui/material-ui/blob/master/packages/mui-material/src/styles/createTransitions.js) |
| `animation.gesture.velocity_threshold_large` | [Base UI drawer viewport](https://github.com/mui/base-ui/blob/master/packages/react/src/drawer/viewport/DrawerViewport.tsx) |
| `animation.gesture.slop_px_fine` | [Compose drag gesture detector](https://github.com/androidx/androidx/blob/androidx-main/compose/foundation/foundation/src/commonMain/kotlin/androidx/compose/foundation/gestures/DragGestureDetector.kt) (a mouse slop far below the touch slop), [Win32 `SM_CXDRAG`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getsystemmetrics) (a drag rectangle for the mouse only). The sources settle the split; the number `2` is ours |
| `css.border_px.strong` | [Radix Themes tab list](https://github.com/radix-ui/themes/blob/main/packages/radix-ui-themes/src/components/_internal/base-tab-list.css), [Material Web navigation tab tokens](https://github.com/material-components/material-web/blob/main/tokens/versions/v0_192/_md-comp-primary-navigation-tab.scss), [Primer border size tokens](https://github.com/primer/primitives/blob/main/src/tokens/functional/size/border.json5) |
| `css.elevation`, its composite form (the opacities are in the course record) | [Fluent 2 elevation](https://fluent2.microsoft.design/elevation), [Primer primitives](https://github.com/primer/primitives) |
| `css.edge_fade.length`, `css.edge_fade.stops_percent` | [good-css `PRACTICES.md` at its audited pin](https://github.com/vojtaholik/good-css/blob/92d436ba1937d1b1407c47e35abb3e199eaace2e/PRACTICES.md) (record: [`good-css.md`](good-css.md)) |
| `css.focus_ring.width`, its text-relative term (the px term is in the course record) | [good-css `PRACTICES.md` at its audited pin](https://github.com/vojtaholik/good-css/blob/92d436ba1937d1b1407c47e35abb3e199eaace2e/PRACTICES.md), [Modern CSS: practical uses of CSS math functions](https://moderncss.dev/practical-uses-of-css-math-functions-calc-clamp-min-max/) |
| `icon.size_em` | [Phosphor icon context](https://github.com/phosphor-icons/react/blob/master/src/lib/context.ts), [react-icons icon base](https://github.com/react-icons/react-icons/blob/master/packages/react-icons/src/iconBase.tsx) |
| `spacing.s`, `spacing.m` | [Tailwind CSS v4.3.5 theme](https://github.com/tailwindlabs/tailwindcss/blob/v4.3.5/packages/tailwindcss/theme.css), [Radix Themes 3.3.0 space tokens](https://github.com/radix-ui/themes/blob/3.3.0/packages/radix-ui-themes/src/styles/tokens/space.css), [Bootstrap v5.3.8 variables](https://github.com/twbs/bootstrap/blob/v5.3.8/scss/_variables.scss) |
| `spacing.l` | the Tailwind and Radix files above, [Polaris size tokens](https://github.com/Shopify/polaris/blob/main/polaris-tokens/src/size.ts) |
| `performance.cold_check` | [Lighthouse throttling](https://github.com/GoogleChrome/lighthouse/blob/main/docs/throttling.md), [Lighthouse config constants](https://github.com/GoogleChrome/lighthouse/blob/main/core/config/constants.js) |
| `states.toast_min_ms` | [Material 3 snackbar guidelines](https://m3.material.io/components/snackbar/guidelines), [Flutter `SnackBar.duration`](https://api.flutter.dev/flutter/material/SnackBar/duration.html) |
| `states.toast_visible_max` | [Sonner](https://github.com/emilkowalski/sonner/blob/main/src/index.tsx) |
| `touch.check_height_px` | [Playwright device descriptors](https://github.com/microsoft/playwright/blob/main/packages/isomorphic/deviceDescriptorsSource.json) (the visible height of the 375px-wide iPhone Mini profiles) |
| `typography.line_height.heading` | [Material Web type scale](https://github.com/material-components/material-web/blob/main/tokens/versions/v0_192/_md-sys-typescale.scss), [Carbon type styles](https://github.com/carbon-design-system/carbon/blob/main/packages/type/src/styles.ts), [Fluent 2 typography](https://fluent2.microsoft.design/typography), the Tailwind file above |
| `typography.measure_ch_range`, its upper end (the lower end is in the course record) | [GOV.UK layout](https://design-system.service.gov.uk/styles/layout/), [WCAG 2.2 Understanding 1.4.8](https://www.w3.org/WAI/WCAG22/Understanding/visual-presentation.html), [webtypography.net 2.1.2](http://webtypography.net/2.1.2) |
| `layout.terminal_min_columns` | [Python `shutil.get_terminal_size`](https://docs.python.org/3/library/shutil.html#shutil.get_terminal_size), [GNU Coreutils general output formatting](https://www.gnu.org/software/coreutils/manual/html_node/General-output-formatting.html) |

- **Pointer**: when re-checking a key's default, fetch the sources in its row live and compare
  them with the key's value in `defaults.yaml`.
- **As of**: 2026-12-13 for the `animation.*`, `css.elevation`, `performance.cold_check`,
  `states.*`, `touch.*` and `typography.*` rows; 2026-11-09 for the others
- **Recheck trigger**: a new release tag of Tailwind CSS, Radix Themes or Bootstrap past the one
  linked, a commit to a linked file on its default branch (for Lighthouse, a release that changes
  either linked file), a revision of a linked article or guideline page, or a new Python or GNU
  Coreutils release that changes the linked section. A changed source moves the
  key's default, its copies and this row together, and the change is listed for the owner.

## Heuristic keys

These defaults have no upstream source. `animation.scroll_reveal` and
`animation.scroll_reveal_min_width_px` are project policy; row `S28-r2` of the course
record's [Rejected table](aiforui-course-rejected.md#rejected) holds the rule they set and the
research behind its conditions.

- `animation.ambient.period_ms`; the band it stays out of has sources, listed below
- `color.subtle_mix_percent`
- `icon.size_px` (the size ladder), `icon.label_gap_em`
- `layout.breakout_width`, `layout.grid_track_min_width`, `layout.media_aspect_ratio`,
  `layout.media_small`, `layout.panel_max_height`, `layout.sidebar_width`
- `radius.l`
- `spacing.control_padding`, `spacing.section`, the heading parts of `spacing.flow`
- `typography.fluid_body`, `typography.fluid_scale`, `typography.fluid_max_ratio`

The band `animation.ambient.period_ms` stays out of, oscillation at 0.2 to 0.4 Hz:

- **Pointer**: Diels and Howarth, "Frequency Characteristics of Visually Induced Motion Sickness",
  Human Factors 55(3):595-604, <https://doi.org/10.1177/0018720812469046>; Apple Human Interface
  Guidelines, Motion, <https://developer.apple.com/design/human-interface-guidelines/motion>, which
  names a frequency of around 0.2 Hz.
- **As of**: 2026-12-14
- **Recheck trigger**: Apple's Motion page changes its frequency or amplitude guidance, or a later
  study moves the band.
