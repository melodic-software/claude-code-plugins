# Touch web: web interfaces used by finger

Scope: web pages and web apps reached on touch screens or other coarse, non-hovering pointers.
`principles.md` applies first and `web.md` is the base; this file adds only what touch changes.
The project's own conventions and its stack's documentation override it. Native and cross-platform
app stacks are `app.md`'s.

Read this when a web app is built for or reviewed on a phone, when something works in a desktop
browser but feels wrong on a phone, or when building a PWA, a bottom sheet, a carousel, a
full-screen layout or any touch interaction. The rules are about the platform layer (viewport,
touch, scroll, safe areas, the keyboard, the browser chrome), where a handful of lines decide
whether the app feels installed or embedded.

The CSS that implements these rules is in `/user-interface:write-css`: its `interaction.md`,
`scroll-and-viewport.md` and `foundations.md` recipes, named by id beside the rule that uses them.
The viewport meta tag is in `web.md`, "Document head".

A rule that ends in **Audit:** gives the severity `/user-interface:audit` uses for a finding against
it, and what that finding looks like.

Other concerns own their lines, one home each: a button's missing `:active` state, autofocus on
touch, the input `type` and `autocomplete` tokens and dead zones between a checkbox and its label
are the `forms` concern; press scale and press timing are the `motion` concern; control labels that
select on a double click are the `typography` concern; a sticky header's height cap is the
`web-layout` concern; `theme-color` per scheme is the `theming` concern; inline autoplaying video is
the `web-performance` concern; keyboard access, focus and screen readers are the `accessibility`
concern.

## Contents

- [Opening rules](#opening-rules)
- [Symptoms](#symptoms)
- [1. Hover and press](#1-hover-and-press)
- [2. Targets](#2-targets)
- [3. Long press](#3-long-press)
- [4. Inputs and the keyboard](#4-inputs-and-the-keyboard)
- [5. Viewport, safe areas and anchors](#5-viewport-safe-areas-and-anchors)
- [6. Scroll and gestures](#6-scroll-and-gestures)
- [7. Verify on hardware](#7-verify-on-hardware)

## Opening rules

1. **Every fix ships with the reason.** Each rule below has a why. Apply it where the why applies,
   not globally out of habit: `user-select: none` on body text is a defect, on a button it's
   correct.
2. **Media queries over device sniffing.** Hide a hover state with a media query, not a
   `useIsTouchDevice()` hook. `(hover: hover)`, `(pointer: fine)`, `env()`, `dvh`. The
   platform tells you what it can do. Never branch on user agent strings or screen width to guess at
   touch.
3. **Touch and mouse are not exclusive.** iPads with trackpads, laptops with touchscreens, phones
   with a mouse. Write for both at once and gate by capability, not by device.

Browser behavior on touch changes between releases, so each rule below states what we do and why,
and its pointer says where to read the browser behavior live.

**Audit: Important.** A touch, hover or device check that reads the user agent string or the
screen width.

## Symptoms

Start here. Match what the user is seeing, then read the matching section for the why and the
exact code.

| Problem | Solution | Section |
| --- | --- | --- |
| Hover state stuck after tap | Wrap in `@media (hover: hover) and (pointer: fine)` | 1 |
| Gray/blue flash on tap | Kill `-webkit-tap-highlight-color` | 1 |
| Bottom button hidden behind the browser toolbar until you scroll | `100dvh` (app) or `100svh` (hero), never `100vh` | 5 |
| Page zooms into input | Input text at the input floor | 4 |
| Tap feels laggy | Feedback on pointer-down + `touch-action: manipulation` | 1 |
| Taps miss small buttons | Hit area at the target floor through a pseudo-element | 2 |
| Pull-to-refresh hijacks scroll | `overscroll-behavior-y: none` on `html, body` | 6 |
| Content stops at the notch | `viewport-fit=cover` + `env(safe-area-inset-*)` | 5 |
| Bottom bar sits under the home indicator | Pad the bar with `env(safe-area-inset-bottom)` | 5 |
| Keyboard covers the input or the CTA | `interactive-widget=resizes-content` + `dvh`, plus the visual viewport where the tag is ignored | 4 |
| Keyboard opens by itself | No `autoFocus` on coarse pointers | the `forms` concern |
| Long-press selects button text | `user-select: none` on controls only | 3 |
| Carousel scrolls vertically | `touch-action: pan-y` on the gesture surface | 6 |
| Page won't scroll past a map or canvas | Tap to activate, with a visible way out | 6 |
| Video opens fullscreen or won't autoplay | `muted` + `playsinline` | the `web-performance` concern |
| Status bar color doesn't match | `theme-color` per color scheme | the `theming` concern |
| Anchor links land under the sticky header | `scroll-margin-top` | 5 |
| Right in Chrome, wrong on phone | Test on real hardware | 7 |

## 1. Hover and press

Touch has no hover, so browsers fake one: the first tap on an element applies `:hover` and leaves
it there until the user taps somewhere else. A button that scales up on hover stays scaled up after
being tapped. Gate every hover style behind a capability query.

Gate on both conditions, `(hover: hover) and (pointer: fine)`: hover styles are for an input that
both hovers and points precisely, and a device that reports only one of the two goes without them.
Which devices report which value is the pointer's to say. Recipe:
`hover-styles-only-where-hover-exists`, which also covers a framework's hover variant.

- **Pointer**: when deciding which devices a hover gate lets through, fetch Media Queries Level 4,
  `pointer` and `hover`, the examples for each value,
  <https://www.w3.org/TR/mediaqueries-4/#pointer> and <https://www.w3.org/TR/mediaqueries-4/#hover>;
  MDN, "hover" media feature, <https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/At-rules/@media/hover#syntax>

Hunt for: `:hover` rules outside `@media (hover: hover)`.

**Audit: Important.** An ungated `:hover` rule, so a tap leaves the element hovered until the next
tap elsewhere.

**Hover enhances, never enables.** A control that only appears on hover is unreachable on touch and
by keyboard. Feedback (errors, confirmations, status) is visible without hover. A row action that only appears on hover doesn't exist on a phone. Render it always at lower
emphasis, or reveal it on `:focus-within` too.

Hunt for: `opacity: 0` → `:hover { opacity: 1 }` and `group-hover:opacity-100` on containers
holding buttons; feedback shown only in a hover tooltip.

**Audit: Important.** An action, or feedback, reachable only through hover: a control that is not
rendered, or is invisible, until the pointer hovers its container.

**One tap fires hover and click together.** On touch, a single tap sends `mouseenter` and `click`
one after the other, so a hover animation and the click's own animation start at the same moment.
When the hover state carries content, make the first tap show it, the second tap act, and a tap
outside reset it. When it carries none, skip the hover animation on touch. Branch on the
`pointerType` of each event (`pointerenter`, `pointerdown`), never on the viewport's width or on a
media query for the primary pointer alone, because one device can send both kinds. Check the result
on a phone: a browser that already holds the first tap back for hover can turn two taps into three.

- **Pointer**: when reading which pointer sent an event, fetch W3C, Pointer Events, `pointerType`,
  <https://www.w3.org/TR/pointerevents3/#dom-pointerevent-pointertype>

Hunt for: `onMouseEnter` and `onClick` that both animate the same element, with no `pointerType`
branch.

**Tap highlight.** The browser's own tap highlight is the single loudest "this is a website"
signal, and it fights whatever press feedback you designed. Which browsers paint it is the
pointer's to say. Turn it off once, globally, with `-webkit-tap-highlight-color`. Then make sure
every tappable element has its own `:active` state, because you've just removed the only feedback
the browser was giving. Recipe: `the-reset`. With the tap highlight gone, a control without an
`:active` state gives no touch feedback at all; that missing state is graded under the `forms`
concern.

- **Pointer**: when checking which browsers paint the tap highlight, fetch MDN,
  `-webkit-tap-highlight-color`,
  <https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/-webkit-tap-highlight-color#browser_compatibility>

**Audit: Important.** The browser's tap highlight left on in an app that styles its own press
states.

**Taps feel instant.** Two separate causes stack here. First, the tap delay: every tappable element
gets `touch-action: manipulation`, so no control waits on a double-tap gesture it never uses.
Second, native buttons respond the instant your finger lands. A web button that only changes on `click` responds when your finger *leaves*,
which reads as lag even at 0ms. Style `:active`, and if you need JavaScript for the visual, listen
to `pointerdown`, not `click`. The *feedback* fires on press; the *action* still fires on `click`,
so the user can cancel by sliding their finger off. Recipes: `the-reset` (`touch-action`),
`press-feedback`.

Two things change between browser releases: what `manipulation` turns off, and which elements
still wait and for how long. The pointer is where to read both.

- **Pointer**: when a tap still feels delayed, fetch MDN, `touch-action`, the `manipulation` value,
  <https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/touch-action#manipulation>

Hunt for: tappable elements with no `touch-action`; a pressed look set from a `click` listener.

**Audit: Important.** Buttons, links and inputs with no `touch-action: manipulation`, or press
feedback driven by `click` instead of `:active` or `pointerdown`.

## 2. Targets

A 24px icon button with a 24px hit area gets mistapped, and the user blames themselves, then the
app. The visual can stay small; the hit area can't. This section is the home of the target floors:

- **44 by 44 CSS px** on touch or mobile, and everywhere for a project claiming AAA: WCAG 2.2
  success criterion 2.5.5 Target Size (Enhanced), level AAA.
- **24 by 24 CSS px** everywhere: success criterion 2.5.8 Target Size (Minimum), level AA, with
  the spacing and other exceptions its Understanding page lists.
- On a fine-pointer desktop, at least `touch.target_desktop_px` square, a taste key the schema keeps
  at or above the 24 floor.

Extend small controls with a pseudo-element, or give the control a minimum width and height.
Recipe: `hit-area-larger-than-the-visual`.

Two hit areas must never overlap. If an extended area collides with a neighbor, shrink both to the
largest non-colliding size, or add spacing.

- **Pointer**: when judging a target against a floor or an exception, fetch WCAG 2.2 Understanding
  2.5.8 Target Size (Minimum), "Intent",
  <https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html#intent>, and 2.5.5 Target
  Size (Enhanced), "Intent",
  <https://www.w3.org/WAI/WCAG22/Understanding/target-size-enhanced.html#intent>
- **As of**: 2026-11-09
- **Recheck trigger**: either Understanding page changes its size or its exceptions, or WCAG 2.x is
  superseded as the referenced standard.

Hunt for: icon buttons whose `width` / `height` sit under the touch floor (`size-6`, `h-8 w-8`) and
no padding or pseudo-element extending the hit area; toast dismiss buttons; table row actions;
pagination.

**Audit: Blocking.** A target under the AA floor that none of 2.5.8's exceptions covers.

**Audit: Important.** A touch target under the touch floor with nothing extending its hit area (a
24px icon with a 24px hit area), or two extended hit areas that overlap.

**Audit: Suggestion.** A fine-pointer target between the AA floor and `touch.target_desktop_px` with
nothing extending its hit area.

## 3. Long press

Hold a finger on a web button and iOS selects its label, or pops the copy/share callout on a link.
Native controls never do that. Text that is a *control* shouldn't be selectable; text that is
*content* must stay selectable. Turn off the long-press callout on links and images used as
controls. Never put `user-select: none` on `body`. Users copy addresses, error messages, and order
numbers; that is content. Recipe: `the-reset`.

Hunt for: `user-select: none` / `select-none` on `body`, `*`, or a layout wrapper.

**Audit: Important.** `user-select: none` on `body`, `*` or a layout wrapper, so content cannot be
selected or copied.

## 4. Inputs and the keyboard

**Inputs are 16px on touch.** This is the home of the input floor: iOS Safari zooms the page when
focus lands on an input whose font size is under 16px, and it does not zoom back out on blur. The user is left looking at a cropped,
drifted layout. This is the reason people reach for `maximum-scale=1`, which is the wrong fix
(section 5).

If the design calls for smaller text, keep the computed font-size at 16px on touch devices and
scale visually some other way, never below 16px. Scale it down only where a fine pointer is
primary, behind `@media (pointer: fine)` or the styling system's own form of that query. A small
size set unconditionally on an input is the bug. A width breakpoint is the screen-width guess
opening rule 2 rules out: a touch tablet wider than the breakpoint gets the small size and zooms.
Recipe: `the-reset`.

The threshold is the computed size: a `1rem` input still zooms when the root font size is set below
16px. The 16 is WebKit's standard font size, which its iOS focus zoom divides by the input's font
size. No first-party browser page documents it, and no device test here has confirmed it; confirm
it on a phone (section 7).

- **Pointer**: when the input floor is in question, fetch WebKit `WKWebViewIOS.mm`, the focus zoom
  scale,
  <https://github.com/WebKit/WebKit/blob/9958587d2512c2f53c722c8f2e2a25fb27e337ad/Source/WebKit/UIProcess/API/ios/WKWebViewIOS.mm#L1843>,
  and compare it with the same file on `main`
- **As of**: 2026-11-09
- **Recheck trigger**: the constant or its use changes on WebKit `main`, or a device test shows a
  different threshold.

Hunt for: `font-size` under 16px on `input`, `textarea`, `select`; a small-text utility class on
them or on a shared `Input` component, alone or behind a width breakpoint; a contenteditable editor
with small text.

**Audit: Important.** Text in an input, textarea, select or editable field under the input floor on
touch, so the page zooms in on focus.

**Ask for the right keyboard.** While you're in the inputs, set the keyboard: `inputmode="numeric"`
for codes, `inputmode="decimal"` for amounts, `type="email"` and `type="tel"` for their fields,
`autocapitalize="none"` and `autocorrect="off"` on usernames and codes,
`autocomplete="one-time-code"` on verification inputs so iOS offers the SMS code,
`enterkeyhint="send"` / `"search"` / `"done"` so the return key says what it does. The `type` and
`autocomplete` attributes are the `forms` concern's rule.

- **Pointer**: MDN, "inputmode", "Value",
  <https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Global_attributes/inputmode#value>;
  "enterkeyhint", "Value",
  <https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Global_attributes/enterkeyhint#value>
- **As of**: 2026-10-29
- **Recheck trigger**: either page adds, renames or drops a value.

**Audit: Suggestion.** A code, amount or search field with no `inputmode` or `enterkeyhint`, or a
username or code field that autocapitalizes or autocorrects.

**The keyboard doesn't cover the input.** The software keyboard takes roughly half the screen, and
browsers disagree about what happens to the layout. Where the keyboard shrinks only the *visual*
viewport, the browser scrolls the focused input into view. Where it overlays the page, a
bottom-pinned composer or a fixed CTA ends up underneath it. Which browser does which by default is
the pointer's to say. Two things keep a bottom-pinned sheet or composer above it.
`interactive-widget=resizes-content` in the viewport meta tag makes the keyboard shrink the layout
viewport, so `100dvh` and bottom-pinned inputs move above it with no JavaScript, in the browsers that
honor the tag. While the project's browser target includes one that does not, the element also
follows the visual viewport. Recipe: `bottom-bar-that-follows-the-keyboard`. The tag is in `web.md`,
"Document head".

- **Pointer**: MDN, viewport `<meta>`, "interactive-widget" and "The effect of interactive UI
  widgets",
  <https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Elements/meta/name/viewport#interactive-widget>
  and
  <https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Elements/meta/name/viewport#the_effect_of_interactive_ui_widgets>;
  which browsers honor the tag, "Browser compatibility", the `interactive-widget` row,
  <https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Elements/meta/name/viewport#browser_compatibility>
- **As of**: 2026-12-14
- **Recheck trigger**: the page changes the default value or what `resizes-content` resizes, or every
  browser in common targets honors the tag (then drop the visual-viewport half).

Hunt for: chat composers, comment boxes, and sticky form footers pinned with `position: fixed;
bottom: 0`; the viewport meta tag missing `interactive-widget`.

**Audit: Important.** A bottom-pinned composer, comment box or form footer in a page whose viewport
meta tag has no `interactive-widget=resizes-content`, or one that relies on the tag alone while the
project's browser target includes a browser that ignores it.

**Fixed bottom CTAs don't cover the last field.** A fixed bottom button sits over the final form
field and over the home indicator. Pad the scroll container by the CTA's height plus the safe area,
so the final input can scroll clear of it, and pad the CTA itself with
`env(safe-area-inset-bottom)` (section 5). The same goes for cookie banners and chat widgets: check
what they sit on top of at `touch.check_width_px` wide. Recipe: `content-clear-of-the-notch`.

**Audit: Important.** A fixed bottom CTA, cookie banner or chat widget that covers the last form
field or the home indicator at `touch.check_width_px` wide.

## 5. Viewport, safe areas and anchors

**Never disable zoom.** `user-scalable=no` and `maximum-scale=1` are accessibility failures:
wherever a browser obeys them, a low-vision user cannot zoom in. Which browsers obey them is the
pointer's to say, and the rule holds on every browser. Fix the input font size instead, which is
what was causing the zoom (section 4).

- **Pointer**: when a zoom lock is in question, fetch MDN, viewport `<meta>`, "user-scalable",
  <https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Elements/meta/name/viewport#user-scalable>;
  WCAG 2.2 Understanding 1.4.4 Resize Text, "Intent",
  <https://www.w3.org/WAI/WCAG22/Understanding/resize-text.html#intent>

Hunt for: `user-scalable`, `maximum-scale`, `maximumScale`, `userScalable` in the viewport meta tag
or the framework's own viewport setting.

**Audit: Blocking.** A viewport meta tag or framework viewport setting with `user-scalable=no` or
`maximum-scale=1`.

**Viewport height is `dvh` or `svh`, not `vh`.** An app shell uses `dvh`: it has to fit the screen
whatever the browser chrome is doing, so a bottom-pinned button stays in view. A hero uses `svh`:
marketing content must hold still while the chrome changes mid-scroll, so it never shifts under the
reader. Neither uses `vh`, and nothing here uses `lvh`. Desktop-only admin tools can keep `vh`;
note it and move on. What each unit measures, and which ones track the chrome, are the pointer's
to say. Recipe:
`full-height-that-browser-chrome-cannot-cover`.

- **Pointer**: when choosing a viewport unit, fetch MDN, `<length>`, "Relative length units based
  on viewport",
  <https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Values/length#relative_length_units_based_on_viewport>

Hunt for: `100vh`, `h-screen`, `min-h-screen`, `max-h-screen`, `calc(100vh - …)`.

**Audit: Important.** `100vh` (or `h-screen`) on an app shell or bottom-pinned UI, or `100dvh` on a
marketing hero, outside a desktop-only tool.

**A block the user must see whole fits the smallest phone.** Some blocks fail when part of them is
off screen, such as a dialog whose buttons sit below the edge. Such a block fits in `100svh` on the
smallest phone the project supports. It still scrolls when zoom or larger text makes it taller.

Take the phone's size from the project's stated device targets, otherwise `touch.check_width_px` by
`touch.check_height_px`. Never scale one of the two sizes from the other.

To check it, use `/playwright:playwright` (if enabled) or the project's own browser tool:

1. Set the viewport's width and height to that size yourself, never through a device preset, which
   replaces them with its own. Keep text at its default size and zoom at 100%. A headless browser
   draws no browser bars, so `svh`, `dvh`, `lvh` and `vh` all equal the height you set.
2. Read the height in px of an element set to `height: 100svh`. If it differs from the height you
   set, report `fit not checked: rendered <probe> px, stated <H> px` and give no verdict.
3. Measure the block in its shown state, rounding its height up. One exactly as tall as the viewport
   fits. One that is taller only under zoom or larger text is no finding, as long as it scrolls.

A finding reads `at <W>x<H>: block <N> px` and names where each of the two sizes came from. With no
browser tool, list the block as not checked.

- **Pointer**: when setting the viewport for a check, fetch Playwright, "Emulation", "Viewport",
  <https://playwright.dev/docs/emulation#viewport>

**Audit: Suggestion.** A block the user must see whole that is taller than the viewport at that
size.

**Safe areas are respected.** By default the browser letterboxes your page inside the safe area,
leaving the notch, Dynamic Island, and home-indicator zones the body's background color. A native
app paints edge to edge and pads its *content* away from those zones. `viewport-fit=cover` lets the
page under the notch; `env(safe-area-inset-*)` gives you the insets to pad back out. Without the
meta tag the `env()` values are all `0px`. Fixed headers, bottom tab bars, toasts, and sheets are
the elements that need this; normal page content usually gets it for free through the header's
padding. Landscape puts the notch on the side. Recipe: `content-clear-of-the-notch`.

- **Pointer**: MDN, `env()`, "Syntax" (the safe-area inset names),
  <https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Values/env#syntax>; viewport `<meta>`, "viewport-fit",
  <https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Elements/meta/name/viewport#viewport-fit>
- **As of**: 2026-10-29
- **Recheck trigger**: either page renames an inset or changes what `cover` does.

Hunt for: `position: fixed` / `sticky` elements at `top: 0` or `bottom: 0` with no
`env(safe-area-inset-*)`; the toaster's offset; `env()` used without the meta tag.

**Audit: Important.** A fixed header, bottom bar, toast or sheet with no safe-area padding, or
`env(safe-area-inset-*)` in a page without `viewport-fit=cover`.

**Anchor links land clear of the sticky header.** An in-page link scrolls its target to the very
top of the viewport, which is exactly where the sticky header sits. On a phone the header is a
bigger share of the screen, so the heading the user asked for is fully hidden. Give anchored
elements `scroll-margin-top` so in-page links don't land under it; read the header's height from the
code. The recipe writes the margin as the logical `scroll-margin-block-start`. Recipe:
`anchor-targets-that-clear-a-sticky-header`.

**Audit: Important.** In-page links on a page with a sticky header and no scroll margin or scroll
padding, so the target lands under the header.

## 6. Scroll and gestures

**Scroll doesn't chain or pull-to-refresh in app UI.** In an app with its own scroll containers, a
drawer the user drags down, or a canvas, scrolling past an edge must not refresh the page or move
the page behind it; on a document it may. Set `overscroll-behavior-y: none` on the root and
`contain` on inner scrollers: an inner scroller may keep its own edge effect, and the page behind it
must stay put. What each value turns off, and which browsers refresh or bounce at the edge, are the
pointer's to say. Never reach for a `touchmove` + `preventDefault()` listener for this. It blocks
scrolling entirely and makes the listener non-passive, which costs frames. The one exception is a
sheet being dragged, in a browser that cannot hand over one pan direction: the listener cancels only
during that drag (recipe `gesture-surface-that-claims-only-its-axis`). Recipe:
`no-rubber-band-bounce-on-desktop`, whose app-shell rule keeps `none` on phones and sets only the
vertical longhand on the root, leaving the horizontal axis to the browser.

When a modal or sheet is open, the page behind it must not scroll. Use a dialog primitive that locks
scroll rather than `overflow: hidden` on `body`, which iOS Safari has a long history of ignoring for
touch scrolling. Which primitive, and where its documentation lives, is
`../component-libraries.md`'s choice; read its dialog page for how it locks scroll. When to use a
sheet, a full screen or a page, and how many sheets show at once, is that file's rule too.

- **Pointer**: when choosing an overscroll value, fetch MDN, `overscroll-behavior`, "Values",
  <https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/overscroll-behavior#values>

Hunt for: `preventDefault` inside `touchmove`, outside the dragged-sheet exception above; inner
scroll containers (`overflow-y: auto`) without `overscroll-behavior`; modals whose background
scrolls when the modal content hits its end; `overflow: hidden` on `body` as the only scroll lock.

**Audit: Important.** In app UI, a page that chains scroll or pulls to refresh from an inner
scroller, a `touchmove` listener that calls `preventDefault()` to stop it (the dragged-sheet
exception above is no finding), or a modal whose only scroll lock is `overflow: hidden` on `body`.

**Gesture surfaces declare their axis.** A horizontal swipe on a carousel is ambiguous to the
browser. It doesn't know whether you're scrolling the page or the track, so it guesses, and the
guess is often the page jittering up while the carousel moves. Tell it which axes the element owns.
A horizontal carousel gets `pan-y`: the carousel claims only the horizontal swipe, and the page
must keep its vertical scroll. `none` goes only on an element that handles every gesture itself,
or the user won't be able to scroll past it. What each value leaves to the browser is the
pointer's to say. For custom
components that implement their own pan/zoom gestures (canvases, sliders, drawing surfaces), disable
native gestures entirely so they don't fight yours; an element that needs both axes does that only
once active, under the next rule. Recipe:
`gesture-surface-that-claims-only-its-axis`.

If the carousel is native scroll rather than a JS gesture, prefer `scroll-snap-type: x mandatory` on
the track and `scroll-snap-align: start` on slides. The browser's own physics beat a hand-rolled
spring, and `touch-action` becomes unnecessary. Recipe: `carousel-on-native-scroll`. Drag, swipe
and spring behavior are the `motion` concern (`../animation/gestures.md`).

- **Pointer**: when choosing a `touch-action` value, fetch MDN, `touch-action`, "Values",
  <https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/touch-action#values>

Hunt for: carousels, sliders, drag-to-dismiss sheets, sortable lists, and canvases with no
`touch-action`.

**Audit: Important.** A carousel, slider, sheet, sortable list or canvas with no `touch-action`, or
`touch-action: none` on something the user needs to scroll past. An element that needs both axes is
graded under the next rule instead.

**Elements that need both axes tap to activate.** Some elements own both axes: a map, a canvas, a
2D picker, a pan-and-zoom diagram. On touch, the page can't scroll across such an element and let it
take gestures at the same time, because one finger can't say which it means. The approach is the
resolved `touch.both_axes_activation`. With the default, `tap-to-activate`, the element starts
inactive: it keeps the browser's panning, so a swipe across it scrolls the page. One tap activates
it, and only then does it claim the gestures (`touch-action: none`). Show that a tap activates it,
such as a "Tap to interact" hint, or a user who swipes only ever scrolls the page. An active element
always has a way out: a tap outside it, a visible control on it (a close or done button), and Esc
for keyboard users. Show the user how to leave while it is active, such as a hint beside the
control. A library that sets its own `touch-action` and touch listeners (a map library) needs its
handlers off while inactive too, or its own opt-in gesture mode, which counts as the project's
pattern. With `always-active` the element takes gestures from the first touch; leave the page a
strip beside it to scroll by. The project's own pattern for these elements beats the key.

The keyboard floor holds whatever the key says. If focus can enter the element, the keyboard alone
moves it out again, and while the element is active Esc deactivates it (the way out above). When
leaving takes anything beyond Tab, the arrow keys or Esc, the element tells the user which key, so
nobody is stuck inside it without a mouse.

- **Pointer**: when judging whether a way out meets the WCAG floor, fetch WCAG 2.2 Understanding
  2.1.2 No Keyboard Trap, "Intent",
  <https://www.w3.org/WAI/WCAG22/Understanding/no-keyboard-trap.html#intent>

Hunt for: maps, canvases, pan-and-zoom viewers and 2D pickers with `touch-action: none` from the
first render; an activated element with no close control, no outside-tap exit or no Esc handler.

**Audit: Important.** An element that needs both axes and gives the user no way out once active: no
tap outside, no visible control, no Esc, or a way out the user is never shown. Under the default
key, the same element claiming every gesture before a tap is also a finding; under `always-active`,
one that leaves the page no strip to scroll by is.

**Nothing scrolls sideways.** One element wider than the viewport makes the whole page pan
horizontally on a phone. The usual causes: a long URL or email in a
card, a `<pre>` block, a wide table, a fixed-width element, `100vw` on a page that has a vertical
scrollbar. Fix the element that overflows. `overflow-x: hidden` on `body` hides the symptom and
breaks `position: sticky`. Recipe: `nothing-wider-than-the-viewport`; long text in a card is the
`layout-stability` concern's recipe `long-text-that-wraps-truncates-or-clamps`.

Hunt for: `width: 100vw` / `w-screen`; fixed pixel widths over `touch.fixed_width_hunt_px`;
`<table>` and `<pre>` with no scrolling wrapper; user-generated strings with no `overflow-wrap`.

Reflow is also a WCAG 2.2 AA requirement: at the width success criterion 1.4.10 names, content
reads without scrolling in two dimensions, outside the exceptions it lists. `touch.check_width_px`
is a check width above it, not the floor.

- **Pointer**: when judging sideways scroll against the floor, fetch WCAG 2.2 Understanding 1.4.10
  Reflow, "Intent", <https://www.w3.org/WAI/WCAG22/Understanding/reflow.html#intent>

**Audit: Blocking.** Content that scrolls in two dimensions at the width 1.4.10 names, outside its
exceptions.

**Audit: Important.** A page that scrolls sideways at `touch.check_width_px` wide, or
`overflow-x: hidden` on `body` covering an element that overflows.

**Fades on scrollers.** A fade on content that scrolls is allowed only on the five terms of recipe
`styles-that-apply-only-when-a-scroller-overflows`, which holds the rule and its code.

Hunt for: `mask-image` or a gradient overlay on an element with `overflow: auto` or `scroll`.

**Audit: Important.** A fade over a scrolling list that breaks one of the recipe's five terms:
static, left on at an edge with nothing beyond it, the only sign the list scrolls, fading a focus
ring, or used where an edge shadow belongs, because the content must stay legible up to the edge or
fixed chrome bounds the scroller.

**The page scrollbar stays native.** Styled scrollbars belong only inside small scrollers, such as
a code block; recipe `scrollbars-styled-only-inside-small-scrollers` holds the rule and its code.

Hunt for: `::-webkit-scrollbar` with no element before it, or on `html` or `body`;
`scrollbar-width` (any value) or `scrollbar-color` on `html` or `body`.

**Audit: Suggestion.** A custom scrollbar on the page itself rather than inside a small scroller.

## 7. Verify on hardware

Nothing above reproduces in device emulation. Sticky hover, the tap highlight, the URL bar's effect
on `vh`, input zoom, the click delay, overscroll, safe areas, the software keyboard: every one is a
real-hardware behavior.

- Run the dev server on `0.0.0.0` and open it on the phone by the machine's LAN IP. To inspect
  the page from the desktop, connect the device the way the pointer below says.
- Test on a phone that's a few years old, not the newest one on your desk. Test with the keyboard
  open. Test in landscape once.
- Test as an installed PWA if that's a target; standalone mode changes viewport, safe areas, and
  status bar behavior.

The Xcode Simulator is a step up from emulation but still misses touch feel. Real hardware is the
bar. Say which fixes were verified from code and which need a real phone. Report this as a device
check, never as verified.

- **Pointer**: when connecting a phone for remote debugging, fetch Chrome DevTools, "Remote debug
  Android devices", "Debug content on your Android device from your development machine",
  <https://developer.chrome.com/docs/devtools/remote-debugging#debug>; Apple Developer
  Documentation, Safari developer tools, "Inspecting iOS and iPadOS" (a single-topic page with no
  section anchor found), <https://developer.apple.com/documentation/safari-developer-tools/inspecting-ios>
