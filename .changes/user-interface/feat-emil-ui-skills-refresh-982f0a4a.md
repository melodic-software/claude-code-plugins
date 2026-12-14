---
bump: minor
---

### Added

- **`/user-interface:write-animation brief`** settles how one animation moves, one question at a time, and ends in a written brief with no code.
- **`/user-interface:write-animation` fixes an existing animation from one named cause.** It reproduces the defect, names the cause from the new symptom table (`reference/animation/symptoms.md`), changes only that, and compares a second capture. It retimes nothing before a cause is named.
- **`/user-interface:audit interruptions`** interrupts each animation in scope partway in the running app and reports which ones held. It drives the app, so it runs only after your yes.
- **`/user-interface:audit launch <path>`** sweeps one path before it ships, and its verdict names that path.
- **The `layout-stability` audit has a live check.** After your yes it records layout shifts with their sources while the app runs.
- **`/user-interface:design` sets up, reviews and shows a design system.** Setup counts the raw values the code writes, proposes one starting set and writes it only after you approve. The review grades the parts, plants the usual mistakes and builds one screen with a fresh agent. The specimen puts every token and component on one throwaway page.
- `scripts/count-raw-values.mjs` counts the color, length, duration, easing and shadow literals in a project's source and prints JSON. It changes nothing.
- **Expo projects route to Expo's own skills.** A routing row can name a `stack`, and detect reports `project.stack`. The official `expo` plugin counts as installed from Expo's own marketplace too, and the same name from any other marketplace is reported as uncertain.
- Detect reports `project.design_doc_tokens`: each `DESIGN.md` that carries its tokens as YAML, the keys it sets, and any key set twice.
- Animation references for animated SVG, text that reveals or morphs, changing numbers, shared containers, image zoom, card stacks, countdowns, looping and pointer-follow motion, with CSS recipes for a text reveal, a card flip, a spring curve written as `linear()` stops, a stagger from child position, an SVG part that turns about its center, a line that draws itself and a reading-progress line.
- The glossary names layered entry, scale from zero, container transform, image zoom, hover flicker, dock magnification, falloff, motion path, staging and more, and splits shake from wiggle.
- **More interface rules for the web**: surfaces that follow the contrast and transparency settings, nothing that flashes fast enough to cause a seizure, a switch that applies at once, toasts that dismiss themselves, few gradients and each one chosen, and stored client state that no longer flashes the wrong view first.
- **More motion rules**: the input decides the state and not the animation, when a drag must not start, dragging is never the only way, which haptic fits what happened, and how to judge two versions side by side. The catalog gains a comparison slider.
- **More CSS recipes**: a bottom bar that follows the on-screen keyboard, hold to confirm, a table with fixed columns, a label that swaps without moving its neighbors, and surfaces that follow the contrast and transparency settings.
- Config keys: `color.gradient_max_per_screen`, `animation.scroll_reveal`, `animation.scroll_reveal_min_width_px`, `animation.countdown`, `animation.collapsed_stack`, `animation.ambient`, `animation.opportunities_max`, `animation.duration_ms.drawer`, `.hold` and `.ceiling`, `animation.delay_ms.hover_intent`, `.idle_reset`, `.repeat_start`, `.repeat_interval` and `.touch_repeat_start`, `animation.stagger_ms.interval_max`, `animation.blur_px.swap`, `animation.gesture.velocity_threshold_large` and `.slop_px_fine`, `css.elevation`, `design_system.starting_set`, `performance.cold_check`, `states.toast_min_ms`, `states.toast_visible_max`, `touch.check_height_px`, `typography.line_height.heading` and `typography.measure_ch_range`.

### Changed

- **Defaults.** A project that sets none of these gets new values: `animation.delay_ms.tooltip` 500 (was 200), `animation.stagger_ms.max_total` 300 (was 400), `animation.inspect_playback_rate` 0.25 (was 0.1), `performance.virtualize_min_items` 200 (was 50), `animation.easing.in_out` `0.4, 0, 0.2, 1` (was `0.77, 0, 0.175, 1`), and `animation.cleanup_order` now also runs `opportunities`. Set the key in your config to keep the old value.
- **`/user-interface:audit --fix` shows every finding's diff in one numbered list and applies the ones you name** by number, by concern or `all`, instead of asking for a yes per finding. The wording of the request is never taken as that answer. `/docs-naming:realign-file-names` still takes one answer per file, because a rename rewrites references outside the file it names.
- **A path given to `/user-interface:audit` is reviewed in full**, not only its changed lines. A branch, commit or range is still the diff's base, and a name that is both is asked about.
- A subtle tint mixes into the surface it sits on instead of into transparency.
- An audit and a launch sweep take `forms` and `color` right after `accessibility`.
- A scroll reveal is built only when you ask for one, and then only for secondary content, once, on wide viewports, with the content visible without JavaScript.
- Motion that begins and ends on screen takes its curve from its cause: it eases out when it answers the user's action, and eases in and out when the user did not cause it or a part rotates in place.

### Fixed

- **The write-css tab indicator names color as its second cue.** A heavier weight is allowed only where the tab's width does not change with it.
- **`/user-interface:write-animation` writes the reduced-motion variant you ask for on an animation that already exists.** It used to decline, or remove the animation for everyone, when the animation opened from the keyboard or ran often. It now says so beside the variant.
- A closing backdrop stops catching the pointer as soon as it starts to leave.
- Detect no longer reads a .NET project's `bin` and `obj` output as source.
