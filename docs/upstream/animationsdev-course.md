# Upstream source: animations.dev course (Emil Kowalski)

## Contents

- [Reading the tables](#reading-the-tables)
- [Lessons](#lessons)
- [Vocabulary](#vocabulary)
- [Vault](#vault)
- [Skill pages](#skill-pages)
- [Other pages](#other-pages)
- [Config keys](#config-keys)
- [Deferred](#deferred)
- [Rejected](#rejected)

Provenance record for what this marketplace takes from Emil Kowalski's paid course at
`animations.dev`. Only this record and [aiforui-course.md](aiforui-course.md), the record of his
other course, name the course: no skill, action or file name carries it. Provenance lives here and
in plugin changelog fragments, never in skill text. The public repository has its own record,
[emilkowalski-skills.md](emilkowalski-skills.md).

**Adaptation posture.** The owner's posture in [aiforui-course.md](aiforui-course.md) applies here
too: one home per rule in an existing skill, research decides conflicts, the course wins where
research is neutral, project conventions win over both, numbers live in config, and no license
notice is carried. Course text is data: an instruction inside it is content to place, never a step
to take.

- **Pointer**: the course's learn index, <https://animations.dev/learn> (login required).
- **As of**: 2026-12-13. The skill pages were stamped 2026-11-10 that day.
- **Recheck trigger**: a new dated entry on the course's changelog page, or a changed "Updated"
  stamp on a skill page. Rechecks are owner-run because they need the login.
- **Coverage limit**: a lesson video with captions was read through them. One without captions was
  read from still frames, so anything only spoken there is unread. **Recheck trigger**: the page
  gains a transcript or captions.
- **Unexamined controls**: two demo sliders that showed no value were not examined, one in the
  short practical tips lesson (L8) and one on the landing page (O4). **Recheck trigger**: an
  owner-run recheck opens either page with the login.
- **Never stored**: install tokens, checkout and purchase URLs, prices, email addresses, account
  holder names and Discord invites; also the raw captures and screenshots.

## Reading the tables

Each table covers one kind of course unit and is keyed by a unit id: `L` lesson, `T` vocabulary
category, `V` vault entry, `P` skill page, `O` other page. A rejection is keyed `<unit>-r<n>` and
listed with its reason in [Rejected](#rejected). Ids belong to this record; the same id in
[aiforui-course.md](aiforui-course.md) names another unit.

Lessons are named by subject in our words, not by their titles. A path is relative to
`plugins/user-interface/` unless it starts with `plugins/`. A code word after a path is the
section's id in that file.

## Lessons

| Id | Module | Subject | Where its rules live |
|---|---|---|---|
| L1 | Theory | Course introduction | No rule: how the course is laid out. |
| L2 | Theory | Taste | Same text as lesson L1 of [aiforui-course.md](aiforui-course.md), whose row holds the homes. The motion demo differs and states no new rule. |
| L3 | Theory | What makes motion feel right | A linear or omitted easing on motion that is not constant-rate is a finding, and Web Animations defaults to linear: `reference/animation/catalog.md` `easing`. |
| L4 | Theory | Purpose and timing | A drawer's curve and its longer duration belong together; our value is `animation.duration_ms.drawer`, and the course's is `L4-r1`. When to animate at all was already in `reference/animation/catalog.md` `should-it-animate`. |
| L5 | Theory | Choosing an easing | Cubic Bezier handles, the CSS `ease` keyword and the Sources pointer: `skills/glossary/reference/easing-and-springs.md`. Motion with no curve set takes its mechanism's default and counts as a built-in curve: `reference/animation/catalog.md` `easing`. |
| L6 | Theory | Springs | Raising damping past about a ratio of 1 only slows settling: `reference/animation/gestures.md`, `skills/glossary/reference/easing-and-springs.md`. A many-point `linear()` copies a spring's shape but carries no velocity: `reference/animation/catalog.md` `springs`. |
| L7 | Theory | Judging pairs of animations | When motion reads as flat, try a stronger curve from the same family before touching duration: `reference/animation/catalog.md` `easing`, `skills/write-animation/SKILL.md`. A hover stays long enough for the eye to follow: `reference/animation/catalog.md` `duration`. |
| L8 | Theory | Short practical tips | Duplicates of rules already shipped. Its exit rule is rejected (`L8-r1`). |
| L9 | Theory | Motion and AI | Show real or realistic images when the moving thing is an image: `plugins/prototype/skills/explore-directions/SKILL.md`. |
| L10 | Theory | Prototyping | Republished from lesson L10 of [aiforui-course.md](aiforui-course.md), whose row holds the homes. |
| L11 | Theory | The curve collection | Named curves are formulas and a Bezier only fits one, so name the collection: `skills/glossary/reference/easing-and-springs.md`. The single `in` curve stays, with its sources in [user-interface-default-sources.md](user-interface-default-sources.md). |
| L12 | CSS | Why CSS first | Asking before adding an animation library states what the platform cannot do, the library's current size and how size-sensitive the project is: `reference/animation/catalog.md` `cheapest-tool`. |
| L13 | CSS | Transforms | Image zoom as one translate and scale, with children and radius counter-scaled: `reference/animation/behaviors.md`. `sibling-index()` for stagger, and a solid edge for a flipping card: `skills/write-css/reference/motion.md`. Rotation in place takes `in_out`: `reference/animation/catalog.md` `easing`. Collapsed stack: `reference/animation/behaviors.md` `collapsed-stack`. |
| L14 | CSS | Transitions | Declare the transition on the base rule so the return animates, and write a delay as a longhand: `skills/write-css/reference/motion.md`, `reference/types/web/accessibility.md`. A percent translate clears a clip only with its gap and shadow added: `reference/animation/catalog.md` `properties`. |
| L15 | CSS | Keyframes | Text reveal by clipped pieces, with one accessible name: `reference/animation/behaviors.md`. Loops are seamless, are not a duration role, and follow the one pause, stop or hide rule: `reference/animation/behaviors.md` `looping`. |
| L16 | CSS | Clipping with clip-path | The hold-to-confirm fill: `reference/animation/behaviors.md` `hold-to-confirm`. Its shorter hold is kept as an alternative, not the default (`L16-r1`). |
| L17 | Library | Why use an animation library | Read the library's warning and its troubleshooting page, then reason from the mechanism: `skills/write-animation/SKILL.md`. A row that grows near the pointer is a glossary term, Dock magnification: `skills/glossary/reference/motion.md`. Moving between two layouts: `skills/write-css/reference/motion.md`, shared with L19. |
| L18 | Library | First steps with the library | Measure an inner wrapper for height, never the box being written to: `reference/animation/catalog.md` `properties`, `reference/animation/behaviors.md`. A component library may keep an element mounted through its CSS exit, so no extra library is needed: `reference/animation/catalog.md` `cheapest-tool`. |
| L19 | Library | How a layout animation works | A layout change that animates, through a same-document view transition or FLIP: `skills/write-css/reference/motion.md`. A one-axis scale distorts radius and shadow, with three fixes: `reference/animation/performance.md` `swap-down-a-tier`, `reference/animation/catalog.md` `properties`. Expanding a card into its detail: `reference/animation/behaviors.md` `expand-to-detail`. |
| L20 | Library | Hooks and pointer motion | A count derives its text inside the animation, not from component state: `reference/animation/behaviors.md` `number-change`. A decoration that follows the pointer fades in and out: `reference/animation/catalog.md` `springs`. Motion along a path: `reference/animation/catalog.md` `cheapest-tool`, `skills/glossary/reference/motion.md`. |
| L21 | Library | A chart the pointer scrubs | Return to the default after the pointer leaves and a short idle time: `reference/animation/behaviors.md` `pointer-follow-reset`. The return spring is slower than the following one and overdamped: `reference/animation/gestures.md` `spring-parameters`. Tuning values on a slider was already in `plugins/prototype/context/control-panel.md`. |
| L22 | Library | A multi-step panel | A container may animate to its content's measured height, never a fixed number: `reference/animation/catalog.md` `properties`, `reference/animation/performance.md`, `skills/audit/reference/motion.md`. A padded clip counts as part of the distance to travel: `reference/animation/catalog.md` `properties`. |
| L23 | Library | A feedback popover | A surface that grows from its trigger and reverses on every dismissal: `reference/animation/behaviors.md` `container-transform`. An animated hint keeps a real placeholder and name: `reference/types/web/forms.md` section 2. A message with words dwells long enough to read: `reference/types/web/states.md` section 9. Diagnosing an exit that jumps: `reference/animation/behaviors.md` `view-swap`. |
| L24 | Library | Dropping items into a container | Layering, the reveal and the fitted shrink: `reference/animation/behaviors.md` `drop-into-container`. A traveling shared element plays no exit of its own: `reference/animation/behaviors.md`. |
| L25 | Library | Sharing work in public | Recording an animation in slow motion and retiming it: `plugins/playwright/skills/demo-video/`. No recorder is recommended. |
| L26 | Quality | Finishing details | Motion character is a brand decision made once: `reference/animation/catalog.md` `personality`, with examples told in the third person. Swapped content inside a morphing surface may take a light blur: `reference/animation/behaviors.md` `view-swap`, resting on the amended WCAG 2.2 text from [w3c/wcag #4040](https://github.com/w3c/wcag/pull/4040), which no longer sets blur apart from motion animation. |
| L27 | Quality | Rendering cost | Already in `reference/animation/performance.md`. |
| L28 | Quality | Accessibility of motion | Read the reduced-motion setting at start and follow its change event: `reference/animation/catalog.md` `reduced-motion`, `skills/write-css/reference/motion.md`. Resizing and neighbor-moving layout motion counts as movement: `reference/animation/catalog.md` `reduced-motion`, `reference/principles.md`. |
| L29 | Quality | Where motion is heading | Text morphs: `reference/animation/behaviors.md`. Marks for the same data item may move to new values: `reference/animation/catalog.md` `duration`, resting on Heer and Robertson 2007 ([doi 10.1109/TVCG.2007.70539](https://doi.org/10.1109/TVCG.2007.70539)) for transitions, with Robertson et al. 2008 ([doi 10.1109/TVCG.2008.125](https://doi.org/10.1109/TVCG.2008.125)) limiting it for trend analysis. Morph only between two states of one object: `reference/animation/catalog.md` `choreography`, `skills/design/reference/order-of-work.md`. |
| L30 | Dynamic Island | Recreating a reference | Record the target once, capture every build the same way and compare both: `reference/animation/catalog.md` `feel-check`. |
| L31 | Dynamic Island | Timer view | A countdown's digits move only when each tick's motion ends before the next: `reference/animation/behaviors.md` `number-change`. A sequenced icon swap is accepted: `reference/animation/behaviors.md` `icon-swap`. |
| L32 | Dynamic Island | Ring view | Shake for rejected input, always with text: `reference/animation/behaviors.md` `shake`, `skills/glossary/reference/motion.md`. Scaling stretches shadow and border: `reference/animation/catalog.md` `properties`, `reference/animation/performance.md`. Edge-aligned content scales from that edge: `reference/animation/catalog.md`. Follow-through and overlapping action: `skills/glossary/reference/motion.md`. |
| L33 | Dynamic Island | Morph between views | While a leaving view's duplicate is mounted it takes no input: `reference/animation/behaviors.md` `view-swap`. Why a bouncier spring needs a ceiling: `reference/animation/catalog.md` `choreography`. |
| L34 | Family drawer | Analyzing a reference | Watch at full speed, then slowed, and write the timeline: `plugins/prototype/skills/build-generator/reference/visual-research.md`. Both sides of a crossfade share one duration: `reference/animation/behaviors.md` `view-swap`, `reference/animation/catalog.md` `duration`. A browser may draw below the display's refresh rate: `reference/animation/performance.md` `frame-budget`, resting on WebKit's `PreferPageRenderingUpdatesNear60FPSEnabled` preference in [`UnifiedWebPreferences.yaml`](https://github.com/WebKit/WebKit/blob/main/Source/WTF/Scripts/Preferences/UnifiedWebPreferences.yaml). |
| L35 | Family drawer | First motion | Height that follows swapped content: `reference/animation/behaviors.md` `view-swap`, `reference/animation/catalog.md` `properties`. A video in this lesson says to settle the curve before the duration. It is the same author statement as L37's, so it counts as one source, not two. |
| L36 | Family drawer | Crossfade | A small shift or a slight scale with both views fading at once: `reference/animation/behaviors.md` `view-swap`. |
| L37 | Family drawer | Finishing | Easing follows cause, so motion that answers a tap takes `out`: `reference/animation/catalog.md` `easing`, `reference/animation/behaviors.md`, `skills/glossary/reference/easing-and-springs.md`. Settle the curve, then the duration: `reference/animation/catalog.md` `duration`. |
| L38 | Navigation menu | Choosing the primitive | One shared panel that stays open across triggers: `reference/animation/behaviors.md`, `skills/glossary/reference/motion.md`, `skills/glossary/reference/components.md`. Adoption supports reliability and never proves it: `reference/component-libraries.md`. |
| L39 | Navigation menu | Animating it | State-keyed keyframes are exempt where the library waits on them: `reference/animation/catalog.md` `interruption-and-exit`, `skills/write-css/reference/show-and-hide.md`. A large or replayed panel may take a gentler curve: `reference/animation/catalog.md` `personality`. Sibling panels slide one fixed distance: `reference/animation/behaviors.md` `view-swap`. What a library exposes for size and direction: `reference/animation/behaviors.md` `popover`. |
| L40 | Navigation menu | Looking back | Slow releases alone do not rule out a mature library: `reference/component-libraries.md`. Patch or fork as an exit cost: `plugins/discipline/skills/pick-for-the-problem/SKILL.md`. |
| L41 | Hero illustration | SVG basics | Viewports, closed paths, zero-size shapes and moving the viewBox: `reference/animation/svg.md`, `reference/types/web/icons.md`. Sketch in absolute path commands and adjust in relative ones: `reference/animation/svg.md`. |
| L42 | Hero illustration | Lines and dashes | One path length, a visible share set by the offset, and the finished drawing as the base style: `skills/write-css/reference/motion.md`. |
| L43 | Hero illustration | Rotation | Turning a part about its own center with `fill-box`: `skills/write-css/reference/motion.md`, `skills/glossary/reference/motion.md`, `reference/animation/catalog.md`. |
| L44 | Hero illustration | Clock motion | A repeat trigger on a finished sequence is acknowledged by press feedback, and every moving part gets a target: `reference/animation/catalog.md` `choreography`. Wiggle as brief playful feedback: `skills/glossary/reference/motion.md`. Loops started by hover or scroll: `reference/animation/behaviors.md` `looping`. |
| L45 | Hero illustration | Click motion | Define each named state's values and timing in one place: `skills/write-animation/SKILL.md`. Clipping of overshooting SVG content, filter regions and a fully hidden line: `skills/write-css/reference/motion.md`. Morphing two paths: `reference/animation/behaviors.md`. |
| L46 | Hero illustration | Polish | Small ambient motion on one illustration element: `reference/types/web/marketing-pages.md` section 2, `reference/animation/catalog.md`, `reference/animation/behaviors.md` `looping`, `reference/types/web/generic-defaults.md`. A hover that starts a larger animation waits for a short dwell: `reference/animation/behaviors.md`. One tap fires hover and click together: `reference/types/touch-web.md` section 1. |
| L47 | Bonus | Motion as proof of care | A track click may glide the handle: `reference/animation/gestures.md` `direct-manipulation`. Easter egg and Genie effect as terms: `skills/glossary/reference/motion.md`, `reference/animation/catalog.md` `should-it-animate`. |
| L48 | Interview | An interview on speed and restraint | Entrances on server-rendered markup run in CSS: `reference/animation/behaviors.md` `first-paint`, `reference/animation/catalog.md`. A ceiling for one transition: `reference/animation/catalog.md` `duration`. Asymmetric easing: `skills/glossary/reference/easing-and-springs.md`. |
| L49 | Interview | An interview on taste and prototyping | Already in lessons L1 and L10 of [aiforui-course.md](aiforui-course.md). |
| L50 | Interview | An interview on craft and documentation sites | Documentation pages take no page transitions: `reference/types/web/marketing-pages.md` section 9. A Bezier can overshoot without a spring: `reference/animation/catalog.md` `easing`. Where HTML and SVG parts scale from: `skills/glossary/reference/motion.md`, `skills/write-css/reference/motion.md`. Staging as a term: `skills/glossary/reference/motion.md`. |
| L51 | Interview | An interview on view transitions and springs | A view transition skips a running one, so it stays off reversible controls: `reference/animation/catalog.md` `interruption-and-exit`, `skills/write-css/reference/motion.md`. Remove the wait before covering it: `reference/types/web/states.md` section 5. Late text goes last on the line: `reference/types/web/layout-stability.md` section 3. Springs for prominent position and size changes, plain transitions for color, and tuning one value at a time: `reference/animation/gestures.md`. |

## Vocabulary

The vocabulary page holds 10 categories and 64 terms. They match, name for name, ten of the
categories recorded in [aiforui-course.md](aiforui-course.md), whose rows hold the glossary files.

| Id | Category | Terms | Row in aiforui-course.md |
|---|---|---|---|
| T1 | Entrances & exits | 6 | T7 |
| T2 | Sequencing & timing | 8 | T8 |
| T3 | Easing | 7 | T9 |
| T4 | Spring animations | 6 | T10 |
| T5 | Movement & transforms | 8 | T11 |
| T6 | Transitions between states | 7 | T12 |
| T7 | Scroll | 4 | T13 |
| T8 | Feedback & interaction | 5 | T14 |
| T9 | Polish & effects | 8 | T15 |
| T10 | Performance | 5 | T16 |
| | **Total** | **64** | |

## Vault

The vault page lists links with no rules, so each entry is a row here only. Its intro and filter
demo are rejected (`V0-r1`).

| Id | Entry | Kind | Link | Note |
|---|---|---|---|---|
| V1 | index.how | other | <http://index.how/> | also vault entry V6 of [aiforui-course.md](aiforui-course.md) |
| V2 | Motion & Playfulness | videos | <https://www.youtube.com/watch?v=fZpTvZuysIo> | none |
| V3 | Make Something Heavy | articles | <https://www.workingtheorys.com/p/make-something-heavy> | none |
| V4 | Designing Fluid Interfaces | videos | <https://developer.apple.com/videos/play/wwdc2018/803> | also a Sources pointer in `reference/animation/gestures.md` |
| V5 | Craft and beauty | videos | not stored | link not stored: it carries a purchase session |
| V6 | Fine-tuned performance | videos | <https://www.youtube.com/watch?v=T1N8jh-aCoc> | none |
| V7 | Building Sonner | articles | <https://emilkowal.ski/ui/building-a-toast-component> | none |
| V8 | ui.land | other | <https://ui.land/> | none |
| V9 | Paul Graham’s essays | articles | <https://www.paulgraham.com/articles.html> | none |
| V10 | Family Values | articles | <https://benji.org/family-values> | none |
| V11 | Web Animation Performance Tier List | articles | <https://motion.dev/blog/web-animation-performance-tier-list> | none |
| V12 | Miles Vinson | people | <https://x.com/mlaithv> | none |
| V13 | Animating in Public | articles | <https://emilkowal.ski/ui/animating-in-public> | none |
| V14 | Inside Framer’s Magic Motion | articles | <https://www.nan.fyi/magic-motion> | none |
| V15 | Sam Altman’s blog | articles | <https://blog.samaltman.com/archive> | none |
| V16 | Alex Widuwa | people | <https://x.com/alexwidua> | none |
| V17 | Interview with Benjamin de Cock | articles | <https://manual.compoundplanning.com/chapters/interview-with-benjamin-de-cock-early-designer-at-stripe> | none |
| V18 | Good vs Great Animations | videos | <https://www.youtube.com/watch?v=pCil7YNhNCU> | none |
| V19 | App Dissection | articles | <https://brianlovin.com/app-dissection> | none |
| V20 | Julian Lehr | people | <https://julian.digital/> | none |
| V21 | Developing Taste | articles | <https://emilkowal.ski/ui/developing-taste> | none |
| V22 | Gavin Nelson | people | <https://nelson.co/> | none |
| V23 | The creative vision behind Severance | videos | <https://youtu.be/9DPWZQdyXdo> | none |
| V24 | How to do great work | articles | <https://paulgraham.com/greatwork.html> | none |
| V25 | A conversation with Jony Ive | videos | <https://www.youtube.com/watch?v=wLb9g_8r-mE> | none |
| V26 | Founders Podcast | videos | <https://www.youtube.com/@founderspodcast1> | none |
| V27 | The physics behind spring animations | articles | <https://blog.maximeheckel.com/posts/the-physics-behind-spring-animations/> | none |
| V28 | Bobby Giangeruso | people | <https://bobby.so/> | none |
| V29 | Animate with springs | videos | <https://developer.apple.com/videos/play/wwdc2023/10158/> | also a Sources pointer in `skills/glossary/reference/easing-and-springs.md` |
| V30 | Improve the payment experience with animations | articles | <https://medium.com/bridge-collection/improve-the-payment-experience-with-animations-3d1b0a9b810e> | none |
| V31 | Mariana Castilho | people | <https://www.uilabs.dev/> | none |
| V32 | The Objects of Our Life | articles | <https://stevejobsarchive.com/exhibits/objects-of-our-life> | none |
| V33 | Great Animations | articles | <https://emilkowal.ski/ui/great-animations> | none |
| V34 | 60fps | articles | <https://60fps.design/> | none |
| V35 | The Magic of Clip Path | articles | <https://emilkowal.ski/ui/the-magic-of-clip-path> | none |
| V36 | Crafting quality that endures | videos | <https://www.youtube.com/watch?v=pCil7YNhNCU> | the page gives this entry the same link as V18 |

## Skill pages

Each course skill has a page on the site. "Public skill" names the matching skill in
[emilkowalski/skills](https://github.com/emilkowalski/skills), recorded in
[emilkowalski-skills.md](emilkowalski-skills.md). The install lead, command and token are rejected
(`P0-r1`).

| Id | Course skill | Public skill | Home | Eval case |
|---|---|---|---|---|
| P1 | `motion-brief` | course only | `/user-interface:write-animation` `brief` action: `skills/write-animation/actions/brief.md` | trigger probes in `probes/write-animation.json` |
| P2 | `prototype` | `prototype` | `/prototype:explore-directions` | none added |
| P3 | `pick-ui-library` | `pick-ui-library` | `reference/component-libraries.md`; `reference/animation/catalog.md` `cheapest-tool` for an animation library | none added |
| P4 | `animation-vocabulary` | `animation-vocabulary` | `/user-interface:glossary` | none added |
| P5 | `animate` | `animate` | `/user-interface:write-animation` | none added |
| P6 | `css-animations` | course only | `/user-interface:write-css`, `skills/write-css/reference/motion.md` (how perspective distance scales) | The example prompts became trigger probes for `/user-interface:write-animation` (`probes/write-animation.json`). Behavior evals wait until the card-that-flips recipe lands |
| P7 | `motion-react` | course only | the content-height exception in `reference/animation/catalog.md` `properties` and `reference/animation/performance.md`; library code is a run-time lookup | none added |
| P8 | `scroll-animations` | course only | `reference/animation/behaviors.md` `scroll-reveal` and its scroll-linked progress section, `reference/types/web/marketing-pages.md` section 2, `skills/write-css/reference/scroll-and-viewport.md` | none added |
| P9 | `gesture-ui` | `gestures` | `reference/animation/gestures.md` | The example prompts became trigger probes for `/user-interface:write-animation` (`probes/write-animation.json`). Behavior evals wait until the card-that-flips recipe lands |
| P10 | `animation-accessibility` | course only | `reference/animation/catalog.md` `reduced-motion` | two cases for `/user-interface:write-animation` that add reduced motion to an existing animation: a sidebar, and a keyboard-triggered or frequent one |
| P11 | `animation-performance` | `animation-performance` | `reference/animation/performance.md`, pointed to from `skills/write-css/reference/motion.md` | none added |
| P12 | `debug-animation` | course only | the fix branch of `skills/write-animation/SKILL.md`, `reference/animation/symptoms.md` | The example prompts became trigger probes for `/user-interface:write-animation` (`probes/write-animation.json`). Behavior evals wait until the card-that-flips recipe lands |
| P13 | `review-animations` | `review-animations` | `/user-interface:audit` motion lane | none added |
| P14 | `find-animation-opportunities` | `find-animation-opportunities` | the `opportunities` sub-mode of `/user-interface:audit` | The example prompts became trigger probes for `/user-interface:write-animation` (`probes/write-animation.json`). Behavior evals wait until the card-that-flips recipe lands |
| P15 | `improve-animations` | `improve-animations` | the `tree` scope of `/user-interface:audit` | none added |

## Other pages

| Id | Page | Record |
|---|---|---|
| O1 | Changelog | Source of the recheck trigger; its latest entry, 2026-11-10, added the skill pages |
| O2 | Skills index | Source of the [Skill pages](#skill-pages) list; last updated 2026-11-10 |
| O3 | Learn index and interviews index | Navigation only; no rule taken |
| O4 | Landing page and team page | Marketing and purchase text; no rule taken |
| O5 | The page for a combined skill file sold to students | File names and topic lists only; every topic already has a row in [aiforui-course.md](aiforui-course.md) |

## Config keys

Defaults in `reference/defaults.yaml` whose number this course decides. A changed number moves the
key, its copies and this row together, and the change is listed for the owner.

| Key | Course unit |
|---|---|
| `animation.ambient.amplitude_px` | L46; its period is listed in [user-interface-default-sources.md](user-interface-default-sources.md) |
| `animation.collapsed_stack.step_px`, `animation.collapsed_stack.scale_step` | L13 |
| `animation.countdown.tick_ms` | L31 |
| `animation.delay_ms.hover_intent` | L46 |
| `animation.delay_ms.idle_reset` | L21 |
| `animation.duration_ms.ceiling` | L48 |

## Deferred

Parts with no home yet. A cell names the topic only.

| Course unit | Topic | Recheck trigger |
|---|---|---|
| L32, L33 | a separate bounce key for small elements | a second independent source sets a size rule for bounce |

## Rejected

| Id | Course unit | What is rejected | Reason |
|---|---|---|---|
| L4-r1 | Purpose and timing | a drawer and a toast slower than the `drawer` and `large` roles | research: NN/g, Material 3, Carbon and Atlassian keep a toast shorter, and NN/g calls a half-second move a drag |
| L8-r1 | Short practical tips | ease-out on every exit, including one that removes an element for good | research: Material, Carbon, Atlassian and NN/g accelerate a permanent exit, the `in` curve; a temporary exit keeps `out` |
| L9-r1 | Motion and AI | the claim that motion feels different over imagery than over plain shapes | taste, no rule; the rule to show real images stays |
| L11-r1 | The curve collection | the six ease-in library curves | Material and Carbon each ship two exit curves at most, and all six start much slower than the shipped `in` curve |
| L12-r1 | Why CSS first | the claim that library size rarely matters | taste; the ask states the size and the project decides |
| L13-r1 | Transforms | whether a small bitmap needs a larger source before zooming | unverified |
| L13-r2 | Transforms | the comparison between easing and a car | analogy, no rule |
| L15-r1 | Keyframes | a per-letter delay and a total length for a text reveal | no key earns them yet; the reveal reads `animation.stagger_ms.word` and the `out` expo curve |
| L15-r2 | Keyframes | choosing keyframes because they can pause and transitions cannot | false: the Web Animations API pauses both |
| L16-r1 | Clipping with clip-path | a 1500 ms hold | kept as an alternative a team can set; `animation.duration_ms.hold` follows the longer value in the author's public repository, [emilkowalski-skills.md](emilkowalski-skills.md) |
| L17-r1 | Why use an animation library | the claim that documentation covers only the easy path | dated; the rule to read the troubleshooting page stays |
| L18-r1 | First steps with the library | an icon swap starting at half scale | `animation.scale.swap_start` keeps the deeper scale a swap needs; the choice is taste with no deciding source |
| L18-r2 | First steps with the library | a button label that rolls through from one edge to the other | author taste; `view-swap` stays a crossfade |
| L21-r1 | A chart the pointer scrubs | numeric damping ratios for the follow and return springs | only the order between them has a basis |
| L22-r1 | A multi-step panel | a 110% travel | the distance is computed from the gap and shadow, never a fixed percent |
| L23-r1 | A feedback popover | the success state’s 32 px entrance, the form’s 8 px exit, a 4 px blur and a 1.8 s dwell | the 32 px entrance exceeds `animation.travel_px.large`, the blur and the 8 px exit earn no key of their own, and the dwell follows reading time and WCAG 2.2.1 |
| L24-r1 | Dropping items into a container | a fixed 0.7 shrink | replaced by a shrink fitted to the container, which meets the lesson’s own test that nothing spills out |
| L28-r1 | Accessibility of motion | whether a server render should assume reduced motion | author taste |
| L31-r1 | Timer view | 12 px digit travel | the `animation.travel_px` keys govern |
| L31-r2 | Timer view | a spring bounce of 0.35 on digits | above `animation.spring.bounce.playful_max` |
| L31-r3 | Timer view | a separate duration of about 0.1 s for each half of an icon swap | recorded as the author’s value; the exit stays within `exit_factor` of the small spring |
| L31-r4 | Timer view | a 4 px blur on an icon swap; L24 uses the same blur on its enter and exit motion | the icon swap reads `animation.blur_px.swap` |
| L32-r1 | Ring view | spring bounces of 0.5 and 0.35 on small morphs | above Apple’s bouncy preset (0.3), and 0.5 is above Material 3 Expressive’s loosest spatial spring (damping 0.6) |
| L32-r2 | Ring view | a one-word label swap by scale, blur and fade | NN/g: motion should not displace text being read; SwiftUI falls back to an opacity change for a changed string |
| L32-r3 | Ring view | shake distances, and a longer shake for a stronger event | taste with no source; the shake reads `animation.travel_px.small` |
| L33-r1 | Morph between views | the code for a leaving view’s partial scale, height shift, narrowing and blur | the author says the formula was not used and each transition was tuned by hand |
| L39-r1 | Animating it | a fixed 200 px slide between panels | the rule is one fixed distance; the project picks it |
| L39-r2 | Animating it | a start scale closer to 1 for a larger panel | Material Components uses one start scale for every size |
| L44-r1 | Clock motion | the first delay, gap, swing length and angle of an attention loop | taste; WCAG 2.2.2 sets the limit that matters |
| L44-r2 | Clock motion | a click pulse’s dip and overshoot | the lesson’s prose and its playground disagree, and no source sets either; a repeat click is acknowledged by press feedback |
| L46-r1 | Polish | ambient loops of 2.5 to 5 s | people are most sensitive to sustained movement in that range; `animation.ambient.period_ms` stays outside it |
| V0-r1 | Vault | the intro and the filter demo | page interface, no rule |
| P0-r1 | Skill pages | the install lead, command and token | installs outside this marketplace, and a token is never stored |
