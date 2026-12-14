# Upstream source: benjitaylor/skills (Stageshow)

Single source of truth for what this marketplace derives from
[benjitaylor/skills](https://github.com/benjitaylor/skills), MIT, whose one skill, Stageshow, draws
miniature product interfaces for marketing pages and documentation, still or animated. Its article is
<https://benji.org/stageshow>, and the course record [`aiforui-course.md`](aiforui-course.md) links
it as vault entry V21. Provenance lives here and in plugin changelog fragments, never in skill
files, where it is agent-facing noise.

**Last audited upstream state:** `benjitaylor/skills@299140fafd08df55a9c234e610c3f64af3f45531` under `stageshow/` (tag `stageshow-v1.1.1`, committed 2026-11-05T03:24:25Z).

**Adaptation posture.** Principles only, in our own words, for any stack. Upstream ships a React kit
to copy into a project; no kit code, asset or size from it ships here, so no plugin `LICENSE`
carries its notice. Upstream's own notice reads `Copyright (c) 2026 Benji Taylor`.

- **Pointer**: when re-auditing a row, fetch the compare view of upstream against the pin live:
  <https://github.com/benjitaylor/skills/compare/299140fafd08df55a9c234e610c3f64af3f45531...main>.
- **As of**: the 40-hex pin above stands in for the as-of date. The commit fixes exactly what
  was read, and this page's git history records when.
- **Recheck trigger**: a change, between the pinned commit and upstream HEAD, to a path a row we
  took or rejected something from links, a unit removed or added under the scope: re-audit the
  affected rows. `scripts/check-upstream-drift.sh` detects these, and the weekly drift issue for
  this upstream lists them
  ([upstream-drift convention, "Pinned git upstreams"](../contracts/upstream-drift/README.md#pinned-git-upstreams)).
- **Re-pin procedure**: re-auditing the affected rows moves the pin and records the outcome per row,
  as [When a trigger fires](../contracts/upstream-drift/README.md#when-a-trigger-fires) requires:
  diff each flagged path against the pin, update the rows below and the shipped text they name,
  move the pin on the marker line and in every upstream link, `## Map` included, and run
  `scripts/check-upstream-drift.sh --links` on this page.

## Attribution table

Each upstream link is at the pin. "Section 11" is "Code-built illustrations" in `user-interface`
`reference/types/web/marketing-pages.md`.

| Upstream path | Ours | Relation | Taken / rejected |
|---|---|---|---|
| [`stageshow/LICENSE`](https://github.com/benjitaylor/skills/blob/299140fafd08df55a9c234e610c3f64af3f45531/stageshow/LICENSE) | This record | Notice | **Taken:** the MIT terms and copyright line, recorded above. |
| [`stageshow/SKILL.md`](https://github.com/benjitaylor/skills/blob/299140fafd08df55a9c234e610c3f64af3f45531/stageshow/SKILL.md) | `user-interface` `reference/types/web/marketing-pages.md` section 11 | Partial | **Taken:** an illustrated interface is recognizable as the product it shows, carries fewer words than the product does, has one thing to look at, and moves only for a reason the viewer can see. **Changed:** stated as principles for any stack, with no tool named. **Rejected:** a standalone skill, the React kit it tells the agent to copy, the recording and gating scripts, and every size, word budget and loop length as a number, since no config key earns them yet. |
| [`stageshow/references/framing.md`](https://github.com/benjitaylor/skills/blob/299140fafd08df55a9c234e610c3f64af3f45531/stageshow/references/framing.md) | Section 11 | Partial | **Taken:** showing part of a real screen at a readable size instead of shrinking all of it into a box. **Rejected:** the layout catalog, its inset and bleed percentages, and the shadow tokens, which belong to the kit. |
| [`stageshow/references/craft.md`](https://github.com/benjitaylor/skills/blob/299140fafd08df55a9c234e610c3f64af3f45531/stageshow/references/craft.md) | Section 11 | Partial | **Taken:** placeholder shapes where the words do not carry the point. **Rejected:** the kit's parts and measurements. |
| [`stageshow/references/motion.md`](https://github.com/benjitaylor/skills/blob/299140fafd08df55a9c234e610c3f64af3f45531/stageshow/references/motion.md) | Section 11; `user-interface` `reference/animation/behaviors.md` `looping` | Partial | **Taken:** a still frame that tells the story alone, shown under reduced motion. **Changed:** that still never stands in for a pause, stop or hide control. [WCAG 2.2 SC 2.2.2](https://www.w3.org/WAI/WCAG22/Understanding/pause-stop-hide.html) counts a demo started by load, hover, focus or scrolling into view as automatic, and `looping` states that rule once. **Rejected:** upstream's beat counts, hold times and playback API. |

Added here, not from upstream: an illustration exposed with `role="img"` holds no focusable element,
and a decorative one is hidden from assistive technology.

## Map

Units we took nothing from; each counts only if removed upstream.

- [`stageshow/NOTICE.md`](https://github.com/benjitaylor/skills/blob/299140fafd08df55a9c234e610c3f64af3f45531/stageshow/NOTICE.md) and [`stageshow/README.md`](https://github.com/benjitaylor/skills/blob/299140fafd08df55a9c234e610c3f64af3f45531/stageshow/README.md): third-party notices and install steps.
- [`stageshow/assets`](https://github.com/benjitaylor/skills/tree/299140fafd08df55a9c234e610c3f64af3f45531/stageshow/assets), [`stageshow/examples`](https://github.com/benjitaylor/skills/tree/299140fafd08df55a9c234e610c3f64af3f45531/stageshow/examples), [`stageshow/kit`](https://github.com/benjitaylor/skills/tree/299140fafd08df55a9c234e610c3f64af3f45531/stageshow/kit) and [`stageshow/teaching`](https://github.com/benjitaylor/skills/tree/299140fafd08df55a9c234e610c3f64af3f45531/stageshow/teaching): React and CSS code and artwork for
  the kit.
- [`stageshow/playground`](https://github.com/benjitaylor/skills/tree/299140fafd08df55a9c234e610c3f64af3f45531/stageshow/playground), [`stageshow/scripts`](https://github.com/benjitaylor/skills/tree/299140fafd08df55a9c234e610c3f64af3f45531/stageshow/scripts), [`stageshow/package.json`](https://github.com/benjitaylor/skills/blob/299140fafd08df55a9c234e610c3f64af3f45531/stageshow/package.json) and [`stageshow/package-lock.json`](https://github.com/benjitaylor/skills/blob/299140fafd08df55a9c234e610c3f64af3f45531/stageshow/package-lock.json): the preview
  app and its recording tools.
- [`stageshow/references`](https://github.com/benjitaylor/skills/tree/299140fafd08df55a9c234e610c3f64af3f45531/stageshow/references): the files not linked above cover the kit's parts, brand artwork, backgrounds
  and upstream's own review steps.
