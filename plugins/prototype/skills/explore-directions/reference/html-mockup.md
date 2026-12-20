# explore-directions: HTML mockup substrate

When the intent selector picks this row, the variants live in one self-contained `file://` HTML
page with synthetic data and an in-page switcher. Assemble one per task:

1. **N variant containers**. One block per variant, all in the single page, each marked with
   `data-variant` (its key) and `data-variant-label` (its name). Inside each variant, one block
   per planned state, marked with `data-screen-state` (its key, the same in every variant) and
   `data-screen-state-label` (its name), never `data-state`, which component libraries set on
   their own parts. A run that covers several screens writes one page per screen
   into the same run directory, named for the route with slashes as hyphens (`holds-new.html`).
2. **The bundled switcher**. A `file://` page has no route, so there is no `?variant=` URL; the
   choice is kept in the fragment. Inline [assets/variant-switcher.html](../assets/variant-switcher.html) whole, just before
   `</body>`: it shows one variant at a time, switches on its arrows, number keys and left/right
   arrow keys with wraparound, steps through the current variant's states on its state button
   (labeled with the current state) and the up/down arrow keys, keeps the chosen state across a
   variant switch, replays a variant's entrance, ignores keys while a field has focus, and runs
   under the CSP below. It is chrome, not a contestant: leave its look alone, and move it to the
   top only when a variant occupies the bottom center.
3. **A copy-out terminator**, a small control that lifts the winning-variant key, notes and the
   proposed test ids back out as text you can paste into your durable answer. It lists the test
   ids per variant, read from the page's `data-testid` attributes rather than typed out, so the
   list matches the markup. Build its text as [reference/feedback.md](feedback.md#the-copy-out-function) says.

Constraints:

- **Synthetic data only.** A throwaway prototype binds synthetic data, never real or captured values. Invent every name and record; none is carried over from the app's pages or fixtures, even as a seed for a synthetic row.
- **Same data across variants.** All variants bind one identical data set; the data is the
  control variable, so the only thing that differs between variants is the design. On the real
  stack, sub-shape A's shared fetching above the switcher already enforces this; on the mockup
  substrate, define the synthetic set once and have every variant render it. States derive from
  that one set, never from copies of it: an empty state renders it filtered to nothing, an error
  state renders an error value in its place, so a search for any data literal finds one
  definition. The page opens on that seeded set with Seed, Clear and Reset controls, plus pagination, filter and sort toggles when a variant renders a list: [reference/data-controls.md](data-controls.md).
- **Proposed test ids.** Every interactive element, and every element a test would assert on (a
  row, a count, an error message), carries a proposed `data-testid` named `<screen>-<element>`
  (`shipments-parcel-row`). An element that recurs across variants or states keeps one id, so the
  tests written for the winner do not depend on which variant won.
- **No remote fetch by construction.** Vendor everything inline so the page opens straight from
  `file://`. No external scripts, fonts, or data fetches. Enforce this rather than trusting it:
  emit a restrictive CSP meta tag in the page `<head>` so the browser blocks any remote resource:
  `<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data:; font-src data:; form-action 'none'; base-uri 'none'">`.
  Inline `<style>` and inline `<script>` stay allowed (the in-page switcher needs inline script),
  and so do `data:` images and fonts (an existing app's inlined assets, below);
  only remote origins, CDNs, remote web fonts, `fetch`/XHR, are forbidden. `form-action 'none'`
  blocks a native submit, so a variant's form handles submit in script (`preventDefault`).
- **Ephemeral placement.** Write the mockup under `${CLAUDE_PLUGIN_DATA}/views/` (falling back to OS temp
  only when `${CLAUDE_PLUGIN_DATA}` is unset), never a tracked path and never inside the repo. On
  Unix/Linux/Git Bash, create a private run directory under `${CLAUDE_PLUGIN_DATA}/views` (or `${TMPDIR:-/tmp}`
  when unset) and echo it in the same call:
  `d=$(mktemp -d "${CLAUDE_PLUGIN_DATA:+${CLAUDE_PLUGIN_DATA}/views/}${CLAUDE_PLUGIN_DATA:-${TMPDIR:-/tmp}/}explore-directions-XXXXXX"); echo "$d"`,
  then write `<echoed dir>/explore-directions.html` (create `${CLAUDE_PLUGIN_DATA}/views` with `mkdir -p` first
  when plugin data is set). Echo it: whether a shell variable carries to the next Bash call is
  [Tools reference § What persists between commands](https://code.claude.com/docs/en/tools-reference#what-persists-between-commands).
  Carry the root in the positional template, keep the `XXXXXX` placeholders trailing, and
  give the page a fixed name inside the generated directory rather than an
  `explore-directions-XXXXXX.html` template: GNU and BSD (macOS) `mktemp` read that one shape the
  same way, and a bare relative template resolves against the current directory, the consumer's
  repository. Where the two dialects differ (the `-p`, `--tmpdir` and `-t` options, and Xs that
  are not trailing), read the [GNU](https://man7.org/linux/man-pages/man1/mktemp.1.html) and
  [BSD](https://man.freebsd.org/cgi/man.cgi?query=mktemp&sektion=1) manual pages. On Windows, a
  user-scoped temp under `%LOCALAPPDATA%\Temp` when plugin data is unset. Prune older view entries in
  `${CLAUDE_PLUGIN_DATA}/views/` to keep the newest 10, never deleting the current run's directory.
  Hand the path to the user to open from `file://`, and do not delete the current run's view before
  returning. A shared interview places its output elsewhere: [For a shared interview](../SKILL.md#for-a-shared-interview).
- **Markdown captures the answer.** Copy the winning-variant key, notes and test ids into your
  durable answer (per the shared discipline); the HTML is throwaway.
- **An existing app keeps its look.** When the variants change part of an app that exists, build
  every variant from the app's own styling and markup, found as
  [Find the app's design system](../SKILL.md#find-the-apps-design-system) says: inline its CSS in the page's `<style>`
  (never linked, per the rule above; fold its `@import`s in and turn its `url()` assets into
  `data:` URIs), reproduce its surrounding page markup once (header, navigation, the page around
  the feature) with synthetic values in place of every real value (records, user names, counts),
  and let the variant containers wrap only the subtree under test. Strip every `<script>` element
  and `on*` attribute, and every `javascript:` URL value (`href`, `src`, `action`, `formaction`),
  from markup you inline: the switcher and the variants' own script are the page's only script.
  Every variant shares that look
  and differs structurally. The per-variant direction below applies only when no app exists yet
  or the person asked to change the app's design.
- **Otherwise each variant declares its visual direction.** With no app look to keep, and no
  declared direction, every variant renders in one default house aesthetic. Before writing a
  variant, state its direction. Background hex, accent hex, typeface, one-line rationale, and
  make it differ from its siblings on that axis as well as structurally. Generic steering ("make
  it clean") only swaps one fixed palette for another; a concrete per-variant declaration is what
  produces variety. Also name the defaults no variant may fall back on: italic accent words in
  headings, numbered "01 / 02 / 03" section labels, monospace labels, and pill-shaped buttons,
  plus any the user names. When a `skip:` line in the handover rejects a visual choice, add it to
  that list before the next round.
