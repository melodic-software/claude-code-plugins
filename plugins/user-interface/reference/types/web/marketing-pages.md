# Marketing pages

Read this when the page is a marketing surface: a landing page, homepage, hero section, pricing
page, blog, documentation site or changelog. These are the pages a stranger sees first, the pages
that get shared, and the pages a crawler reads. The project's own pages, tokens and conventions win
over every rule here; suggest a change to them, never override them.

Marketing pages earn more animation budget than product UI (a visitor sees a landing page once, not
a hundred times a day), but the budget is still small, and most sites overspend it. The pages that
convert are fast, readable, and honest: content in the DOM, fonts that don't shift, motion that maps
to what the user is doing. Restraint is the house style here: skip the scroll theatrics, ship the
page pre-rendered, and spend your effort on the details visitors feel but never name. A page gets
one visit to make its case, so the failures here are different from product UI: the link preview
with no image, the page that performs at the visitor instead of answering them, the blog that's
fetched from the CMS on every request.

When implementing anything below, match the project's existing styling system (Tailwind, plain CSS,
CSS Modules, CSS-in-JS) rather than introducing a new one; and match its framework conventions (the
examples use Next.js/React, but the principles are framework-agnostic).

**Visual direction.** When the project has no look of its own for the page (no tokens, no brand, no
existing screens to match), the aesthetic direction (type pairing, palette, the hero's composition)
goes to `/frontend-design:frontend-design` when it is enabled; `/user-interface:design` routes it
there. Without it, the rules in this file and the sibling concerns still stand on their own. Making
a marketing or brand surface look designed rather than generated is the `generic-defaults` concern,
with the shared rule in `../../principles.md`; this file does not restate it.

A rule that ends in **Audit:** gives the severity `/user-interface:audit` uses for a finding against
it, and what that finding looks like.

## Contents

- [1. Next to this concern](#1-next-to-this-concern)
- [2. Motion follows the visitor](#2-motion-follows-the-visitor)
- [3. Every public page has a title, a description and a preview](#3-every-public-page-has-a-title-a-description-and-a-preview)
- [4. Crawlers find the real pages, and the icons are the product's](#4-crawlers-find-the-real-pages-and-the-icons-are-the-products)
- [5. Heroes don't shift or overflow](#5-heroes-dont-shift-or-overflow)
- [6. Header navigation](#6-header-navigation)
- [7. Calls to action](#7-calls-to-action)
- [8. The conversion path works end to end](#8-the-conversion-path-works-end-to-end)
- [9. Documentation sites](#9-documentation-sites)
- [10. Blogs and changelogs](#10-blogs-and-changelogs)
- [11. Code-built illustrations](#11-code-built-illustrations)
- [12. Analytics and consent are wired, once](#12-analytics-and-consent-are-wired-once)

## 1. Next to this concern

Other concerns own the neighbors, one home each, and a finding there is counted once, not again
here. Pre-rendering the blog, docs and changelog at build time with revalidation, and preloading
above-the-fold images, are the `web-performance` concern's. Preloading fonts is the
`layout-stability` concern's; where the project already has a font loading strategy, that strategy
wins, as it does in the `typography` concern. Fabricated proof on a marketing page (invented logos,
testimonials, user counts) is the `generic-defaults` concern's. What to animate, how long and with
which easing, and reduced motion are the `motion` concern's; whether a marketing page moves on
scroll at all is section 2.

## 2. Motion follows the visitor

Every section fading up as it scrolls into view, scroll hijacking, parallax that isn't 1:1 with
scroll, an auto-advancing carousel. All of these move without the user asking, and the page feels
like it's performing at the visitor. Scroll-triggered reveals also hide content from anyone who
scrolls fast, prints, or arrives with JavaScript still loading.

**Scroll reveals.** `animation.scroll_reveal` decides whether a page gets one:

| Value | What it means |
| --- | --- |
| `on-request` | build one only when the user asks for it |
| `ask` | ask the user before adding one |
| `conditional` | add one wherever every condition below holds |
| `off` | never build one |

A reveal that the setting allows still meets every one of these conditions:

- It plays once, within `animation.duration_ms.page`.
- It moves secondary content, never body text, and one type of element at a time.
- It does not run on mobile or on a narrow viewport.
- Its content is visible without JavaScript, under reduced motion and in print.
- It is never combined with scroll hijacking.

Asking for a reveal on every section does not lift these conditions. Build it on the secondary content,
such as the screenshots, leave the headings, the text and the pricing in place, and say in the reply
what you left still.

Narrow means below the project's own breakpoint where its layout goes to one column. In a project
with no such breakpoint, ask the user once for the width and record the answer as
`animation.scroll_reveal_min_width_px` in the project's config layer; never assume one. How to build
a reveal is `../../animation/behaviors.md` `scroll-reveal`.

- **Pointer**: Nielsen Norman Group, Scroll Fading 101,
  <https://www.nngroup.com/articles/scroll-fading-101/>, and Scroll-Triggered Text Animations Delay
  Users, <https://www.nngroup.com/articles/scroll-animations/>

**Pinned sections.** A section that stays in place while scrolling plays its animation is scroll
hijacking too, whether a library pins it or a sticky container follows the scroll progress. When the
user wants one, it sits below the fold, holds little text and no important content, does not run on
mobile, and stays short: never most of the page.

- **Pointer**: Nielsen Norman Group, Scrolljacking 101,
  <https://www.nngroup.com/articles/scrolljacking-101/>

**Parallax.** It moves 1:1 with scroll, and only on background or peripheral imagery, never on text
or content the visitor reads. An effect that reveals content leaves it in its final position and
does not replay on the way back up. Where visitors have a task (pricing, docs, sign-up), the content
comes first, and a long parallax page carries in-page navigation links.

- **Pointer**: Nielsen Norman Group, What Parallax Lacks,
  <https://www.nngroup.com/articles/parallax-usability/>

**Ambient decoration.** One small element inside an illustration may move on its own, as decoration.
Never a container, a background, a full-bleed layer or a large area. It follows the looping rule in
`../../animation/behaviors.md` `looping`, so it stops in time or offers a visible pause or stop. It
pauses while it is off-screen and is removed under reduced motion. It moves at most
`animation.ambient.amplitude_px` from rest, over a cycle of `animation.ambient.period_ms`.

Hunt for: `whileInView`, `useInView`, `IntersectionObserver` driving opacity or translate on content
sections; a reveal that waits for the whole element (`threshold: 1`, or a library's `"all"` amount),
which never fires on an element taller than the viewport; AOS / ScrollReveal / GSAP ScrollTrigger on
entrances; a pinned section (a ScrollTrigger `pin`, or a sticky container driven by scroll
progress); `wheel` listeners with `preventDefault`; `scroll-snap` on the page itself; carousels with
`autoplay` / `setInterval`; a video or a demo that starts by itself.

Removing these changes the design, so it's an ask, not a silent fix. Two exceptions are defects and
get fixed outright: content that stays at `opacity: 0` or fully clipped when the observer never fires
(no-JS, reduced motion, print, a trigger the element can never meet), and moving content that plays by itself with
no pause or stop control. When such content needs a control, and which starts count as automatic, is
the looping rule in `../../animation/behaviors.md` `looping`.

**Audit: Important.** A scroll-triggered reveal that `animation.scroll_reveal` does not allow or
that misses one of its conditions, scroll hijacking, a pinned section driven by scroll, parallax
that isn't 1:1 with scroll or that moves text or content, or an auto-advancing carousel on a
marketing page; raise it as an ask. A reveal the setting allows that meets every condition is no
finding.

**Audit: Blocking.** Content left at `opacity: 0` or fully clipped when the observer never fires, or
auto-playing moving content, a carousel included, with no pause or stop control where the looping rule asks for
one.

Intro animations (hero reveals, logo sequences) are fine, once. A hero entrance that replays on
every navigation back to the homepage is a tax. Gate it on `sessionStorage`, not `localStorage`, so
it plays again on a new visit but not on every internal navigation.

```jsx
useEffect(() => {
  if (sessionStorage.getItem("hasSeenIntro")) setSkipIntro(true);
  else sessionStorage.setItem("hasSeenIntro", "true");
}, []);
```

**Audit: Suggestion.** An intro animation that replays on every visit to the page in the same
session, or one gated on `localStorage` so a new visit never sees it.

## 3. Every public page has a title, a description and a preview

A page with no `<title>` shows its URL in the tab, in search results, and in every link preview. The
framework default ("Create Next App") is worse.

Hunt for: the root layout's `metadata` / `<head>`; public routes with no `metadata` export,
`generateMetadata`, or `<title>`; the same title on every route; dynamic routes (`/blog/[slug]`) with
static metadata.

```tsx
export const metadata: Metadata = {
  metadataBase: new URL("https://example.com"),
  title: { default: "Product", template: "%s · Product" },
  description: "…",
};
```

```tsx
// app/blog/[slug]/page.tsx
export async function generateMetadata({ params }) {
  const post = await getPost((await params).slug);
  return { title: post.title, description: post.excerpt };
}
```

The title template and per-route wiring are a fix. The words are content: take the title from the
page's `<h1>` and the description from existing copy (the hero subhead, the post excerpt). If
there's nothing to take them from, flag it; never invent the words. Set `metadataBase` in the root
layout so relative Open Graph image paths resolve to the production origin.

- **Pointer**: Next.js, `generateMetadata` and the `metadataBase` field,
  <https://nextjs.org/docs/app/api-reference/functions/generate-metadata#metadatabase>
- **As of**: 2026-10-29
- **Recheck trigger**: a Next.js release changes `metadataBase`, the title template, or the
  `Metadata` fields.

**Audit: Blocking.** A public route with no title and description, the framework's default title,
or one title shared by every route.

Launch day *is* people pasting the link into Slack, X, iMessage, and LinkedIn. With no Open Graph
image the link is a bare URL; with a broken one it's a gray box.

Hunt for: `openGraph` / `twitter` in metadata, or `og:image` / `twitter:card` meta tags; an
`opengraph-image` file in the app directory; an image path that doesn't exist in `public/`; an image
under the recommended link-share size (pointer below).

```tsx
// og.png's real width and height in pixels, at least the size the link-share pointer below recommends
const OG_WIDTH = …;
const OG_HEIGHT = …;

openGraph: { images: [{ url: "/og.png", width: OG_WIDTH, height: OG_HEIGHT }] },
twitter: { card: "summary_large_image" },
```

- **Pointer**: Meta for Developers, Images in link shares, "Requirements",
  <https://developers.facebook.com/documentation/sharing/webmasters/images#requirements>

If no OG image exists in the repo, report it for a person to supply: it can't be invented. Blog
posts and docs pages get per-page images when the project already has a generator; otherwise the
site-wide one is fine. Leave a check for a person to run: paste the production URL into Slack and
iMessage and look at the preview.

**Audit: Important.** No Open Graph image, a path that doesn't resolve, or an image under the
recommended size.

**Audit: Blocking.** The same, when the task or the repository names a launch or announcement for
the page (a launch date, a launch checklist, a press or social post that links it).

## 4. Crawlers find the real pages, and the icons are the product's

Hunt for: `robots.txt` / `robots.ts` (missing, or a leftover `Disallow: /` from staging, which
de-indexes the whole site); `sitemap.xml` / `sitemap.ts` (missing, or listing `/proto`, `/lab`, and
auth-gated routes); `<link rel="canonical">` on pages reachable at more than one URL; `noindex` left
on from a staging config.

Leftover scaffolding routes go in `disallow` as a second layer; finding and gating them out of the
production build is `/user-interface:audit launch`. A `disallow` line is public and only a request
to crawlers: it names the path to anyone who reads `robots.txt` and blocks no visitor, so it never
stands in for gating a route out of the build or behind auth.

- **Pointer**: RFC 9309, Robots Exclusion Protocol, Section 3 "Security Considerations",
  <https://www.rfc-editor.org/rfc/rfc9309.html#name-security-considerations>
- **As of**: 2026-10-29
- **Recheck trigger**: an RFC obsoletes or updates RFC 9309.

**Audit: Important.** A missing robots file or sitemap, a sitemap listing scaffolding or auth-gated
routes, or no canonical on a page reachable at more than one URL.

**Audit: Blocking.** A leftover `Disallow: /` or a site-wide `noindex`.

Hunt for: the framework's default `favicon.ico`; no `apple-touch-icon` (the home-screen icon on iOS;
pointer below); no SVG icon; a manifest with default `name` / `short_name`.

- **Pointer**: Apple, Safari Web Content Guide, Configuring Web Applications, "Specifying a Webpage
  Icon for Web Clip",
  <https://developer.apple.com/library/archive/documentation/AppleApplications/Reference/SafariWebContent/ConfiguringWebApplications/ConfiguringWebApplications.html#//apple_ref/doc/uid/TP40002051-CH3-SW4>
- **As of**: 2026-10-29
- **Recheck trigger**: Apple retires the archived guide or documents a new home-screen icon lookup.

How the icon reads on a dark tab bar is the `theming` concern's. A missing icon asset is reported for
a person to supply.

**Audit: Important.** The framework's default favicon, no `apple-touch-icon`, or a manifest with the
default `name` / `short_name`.

## 5. Heroes don't shift or overflow

The hero is the LCP element and the first thing that can go wrong. Check it at
`touch.check_width_px` wide, where a long word in a large size overflows the viewport. The rules
underneath belong to their own concerns, one home each: preloaded fonts to `layout-stability`, the
hero image's preload to `web-performance` and its dimensions to `layout-stability`, the hero's
`min-height` in small-viewport units to `touch`, and the balanced headline to `typography`.

**Audit: Important.** A hero that overflows the viewport at `touch.check_width_px` wide, or shifts
on load for a reason no other concern grades.

## 6. Header navigation

**Content lives in the DOM.** Hover-revealed nav submenus stay in the DOM, hidden while closed,
not conditionally rendered: crawlers and assistive tech need the real markup. A submenu that mounts
its content on hover is also unreachable on touch. Keep the closed submenu hidden with the `hidden`
attribute, as below; hover, focus or a click on the button removes `hidden` and sets
`aria-expanded="true"`. Not a screen-reader-only class: that leaves the closed menu's links in the
tab order, focusable but unseen.

```html
<nav>
  <button aria-expanded="false" aria-controls="products-menu">Products</button>
  <div id="products-menu" class="submenu" hidden>…full content…</div>
</nav>
```

The CSS that shows and hides it is `/user-interface:write-css` recipe
`enter-and-exit-transitions-from-display-none`.

- **Pointer**: when checking what `hidden` does to the closed submenu, or how CSS can override it,
  fetch MDN, HTML `hidden` global attribute, "Description",
  <https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Global_attributes/hidden#description>
  live.

Hunt for: `{isOpen && <Submenu />}` in the marketing header; submenus opened by `onMouseEnter` only,
with no click or focus path.

**Audit: Important.** A header submenu mounted only while open, or opened by hover with no click or
focus path.

## 7. Calls to action

**CTAs know who's looking.** Logged-out visitors get "Get Started"; logged-in users get "Go to
Dashboard". A logged-in user being told to "Sign Up" is a dead end, or worse, lands on a signup form
that errors.

| State | CTA |
| --- | --- |
| Logged out | "Get Started" or "Sign Up" |
| Logged in | "Go to Dashboard" or "Open App" |

```jsx
<Button href={isLoggedIn ? '/dashboard' : '/signup'}>
  {isLoggedIn ? 'Go to Dashboard' : 'Get Started'}
</Button>
```

Resolve this on the client so the marketing page stays static; reading cookies in the layout to
decide the CTA opts the whole page out of static rendering (the `web-performance` concern). On the
client, read a signal that is safe for scripts to see, such as a signed-in hint cookie set at sign-in
or a session-status endpoint, never the session token; the session cookie stays out of reach of
scripts (`HttpOnly`). The label swaps after hydration, so reserve the CTA's space: the
`layout-stability` concern.

Hunt for: hero and header CTAs with a hardcoded `/signup` href in an app that has auth; client code
that reads the session token or a session cookie to pick the CTA.

**Audit: Important.** A CTA that does not switch its copy and destination with auth state in an app
that has auth.

**Audit: Blocking.** Client code that reads the session token to pick the CTA, or a session cookie
made readable to scripts for it.

## 8. The conversion path works end to end

The one flow that pays for the launch: landing → CTA → signup or checkout → first screen. Every link
in it resolves, the pricing on the page matches the pricing in checkout, the plan the button names
is the plan the checkout opens, and the post-signup redirect lands somewhere that exists.

Hunt for: CTA hrefs pointing at routes that don't exist; price strings hardcoded on the pricing page
vs the values in the billing config; test-mode payment keys or links (`buy.stripe.com/test_`, sandbox
checkout URLs); `mailto:` and social links with placeholder handles; waitlist and newsletter forms
whose `action` or handler posts nowhere. For Stripe test-mode keys, also search for the tokens
`pk_test_`, `sk_test_` and `rk_test_` (the key pointer below).

- **Pointer**: Stripe, API keys, "Key types", <https://docs.stripe.com/keys#obtain-api-keys>
- **As of**: 2026-10-29
- **Recheck trigger**: Stripe changes its key types or key prefixes.

Mismatched prices and test-mode payment links are blockers and go at the top of the report. You can
find them from code; you can't confirm the fix without the user, so state both values and ask which
is right.

**Audit: Blocking.** A broken link anywhere in the conversion path, a price on the page that differs
from the billing config, a publishable test key or a test payment link, or a signup form that posts
nowhere. A secret or restricted key, test or live, is the key rule's below.

**Only publishable keys go in client code.** A payment provider's secret or restricted key anywhere
in source, a committed config file or a client bundle is a secret exposure, in test mode as much as
live. For Stripe, search for the tokens `sk_live_`, `sk_test_`, `rk_live_`, `rk_test_` and
`sk_org_`; `pk_` marks the publishable key that may ship to the browser. Never write a live
key into source, a fixture or an example: the code reads it from a server-only environment variable
or the platform's secrets store, one the build never inlines into client code. In every report,
redact a key to its prefix and last four characters (`sk_live_…wxyz`), never the full value; for a
key, "state both values" above means the redacted forms. Rotating an exposed key is the user's
call: report it at the top and ask.

- **Pointer**: Stripe, API keys, "Protect your keys", <https://docs.stripe.com/keys#protect-your-keys>
- **As of**: 2026-10-29
- **Recheck trigger**: Stripe changes which key types are safe to expose, or its key prefixes.

**Audit: Blocking.** A secret or restricted payment key in source, a committed config file or a
client bundle.

## 9. Documentation sites

- **Copy button on every code snippet.** No exceptions: docs code exists to be pasted. The copy
  button's confirmation is the `states` concern's.
- **Every page copyable as markdown:** a "Copy as Markdown" button, plus `.md` URLs (e.g.
  `/docs/getting-started.md` returns raw markdown). This serves both humans and the LLMs
  increasingly reading your docs.
- **Visual examples everywhere.** Code alone isn't enough: show what the code produces. Let people
  see and ideally touch the result before they commit to using it.
- **No page transitions.** People come back to docs many times a day to finish a task, so the
  navigation and the rest of the docs chrome follow the frequency tiers in
  `../../animation/catalog.md` `should-it-animate`, not the larger marketing budget this file opens
  with. An example in the content that explains how something works may still animate: that is the
  Explanation purpose in the same file.

**Audit: Suggestion.** A docs code snippet with no copy button, a docs page with no markdown export,
or a concept shown only as code.

## 10. Blogs and changelogs

**Blogs and changelogs are feeds.** Ship RSS, balance headings.

- **RSS feeds exist** at predictable paths, linked from the `<head>` with
  `<link rel="alternate" type="application/rss+xml">`:

  ```text
  /blog/rss.xml
  /changelog/rss.xml
  ```

- **Dates in `<time datetime>`.**
- **Balance headings** so multi-line titles don't leave a stranded word. The wrap property and when
  to use it are the `typography` concern's.

**Audit: Suggestion.** A blog or changelog with no RSS feed or none linked from the `<head>`, dates
not in `<time datetime>`, or article headings left to default wrapping.

## 11. Code-built illustrations

Illustrations built from DOM elements need three things: the right exposure to assistive tech, no
text selection, and no pointer interference. No selection and no pointer interference are the
`web-layout` concern's decorative-layer rule; skip `pointer-events: none` only if the illustration
is interactive. Exposure is this file's. An illustration that carries information gets `role="img"`
and an accessible name:

```jsx
<div
  role="img"
  aria-label="Illustration showing data flow"
  className="illustration"
/>
```

A decorative one, which adds nothing the surrounding text does not say, is hidden from assistive
tech instead, and holds no focusable element, so a keyboard user never lands on something a screen
reader does not announce:

```jsx
<div aria-hidden="true" className="illustration" />
```

- **Pointer**: when hiding an illustration that has children, fetch MDN, `aria-hidden`,
  "Description",
  <https://developer.mozilla.org/en-US/docs/Web/Accessibility/ARIA/Reference/Attributes/aria-hidden#description>
  live.

An illustration with `role="img"` holds no focusable element either: the role hides its children
from assistive tech, and a control inside it would still take focus.

**An illustrated product screen.** An interface drawn for the page instead of captured from the
product follows these:

- It is recognizable as the product it shows, and shows nothing the product does not do.
- It shows part of one real screen at a readable size instead of shrinking the whole screen.
- It has one thing to look at and fewer words than the product has. Plain shapes may stand in for
  words that do not carry the point; invented names and numbers are still the `generic-defaults`
  concern's finding.
- It moves only for a reason the viewer can see. One that starts by itself follows the looping rule
  in `../../animation/behaviors.md` `looping`.
- It has a still frame that tells the story alone, shown under reduced motion. The still never
  replaces the pause or stop control that rule asks for.

**Audit: Important.** A code-built illustration that carries information with no `role="img"` and
accessible name, or a decorative one left exposed to assistive tech.

## 12. Analytics and consent are wired, once

Launch day traffic is the traffic you most want measured, and it's the day people discover the
analytics snippet was only on the homepage, or is loaded twice, or is blocking render.

Hunt for: analytics / tag scripts in the root layout vs a single page; the same snippet included
twice; third-party `<script>` without `async` / `defer` or the framework's script strategy; a
third-party script loaded from an origin other than its vendor's documented one, or, when the
project has a Content Security Policy, from an origin that policy does not list. A cookie
banner that pushes content down when it mounts is the `layout-stability` concern's; one that covers
the mobile CTA is the `touch` concern's.

Whether the site needs a consent banner is a legal decision, not a ship-check one. Note what tracking
exists and leave the decision to a person.

**Audit: Important.** An analytics snippet on only some public pages, loaded twice, or blocking
render; a third-party script from an unexpected origin or one the project's Content Security Policy
does not cover.
