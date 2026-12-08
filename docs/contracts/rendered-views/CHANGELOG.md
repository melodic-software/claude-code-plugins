# Changelog for the Rendered Views Convention

Notable changes to the rendered-views contract. The contract is not
versioned; this log records each change to it.

## Visualize listed with its local-file default, 2026-12-08

- **`Shipped fallback chain and its reconciliation` drops the last publish-first chain.**
  `visualization:visualize` is listed with the default it ships, a local file or the terminal
  picked by content, publishing only when `medium` resolves to `artifact`, which matches the
  section's "never the default, except" sentence.

## Clarify defaults to a local file, 2026-12-08

- **`Shipped fallback chain and its reconciliation` drops `adhd:clarify` from the publish-first
  chain.** `adhd:clarify` defaults to a local file, then the terminal, and publishes through the
  Artifact tool only when `medium` resolves to `artifact`. `visualization:visualize` keeps the
  published artifact, then local file, then terminal chain.

## Branding option text points at its owner, 2026-12-05

- **`Per-user branding userConfig option shape` stops restating the title.** The branding title
  and description now come from `docs/contracts/plugin-option-naming/shared-options.json`.

## Opening a rendered file, 2026-12-05

- **New section `Opening a rendered file`.** Producers open a local file through the shared
  `lib/open-file.mjs` helper instead of naming platform commands: HTML opens automatically in the
  default browser, markdown and code open in the editor with `--editor`, and on WSL the helper
  goes through `wslpath -w` and `explorer.exe` and prints a `file://wsl.localhost/<distro>/...`
  link. An unattended session (loop, lane, CI, background or `dontAsk` run) opens nothing and
  only prints the path or link. The section points at the upstream WSL, Windows Terminal and VS
  Code sources.

## Planning's iframe pin helper stays under the UI-feedback harness exception, 2026-11-28

- **Recorded exception under `The rendered-views settings`.** `plugins/planning/shared/web/proto-pin.js`
  is a generated copy of `lib/ui-feedback/proto-pin.js` injected into framed prototype snapshots and
  stays on the cool-neutral `--uif-*` pin palette beside `plugins/prototype/notes-bridge/proto-pin.js`
  so overlay markers do not merge into the prototype under review.

## Self-styled page migrations and harness-chrome exceptions, 2026-11-27

- **Self-styled pages adopt `reference/html-tokens.css` and record apart-staying surfaces.**
  `playbooks`'s `/playbooks:repo-sweep` plan page (`reference/repo-sweep-plan-page.html`) and
  `formal-verification`'s chart theme (`skills/chart/reference/render-theme.css`) take their palette
  and type stacks from `lib/html-tokens.css` and resolved `branding` overrides; `formal-verification`
  and `playbooks` gain generated copies of `lib/view-settings.mjs`.
- **Recorded exceptions under `The rendered-views settings`.** `prototype`'s three UI-feedback
  harness-chrome assets (`notes-bridge/host.html`, `notes-bridge/proto-pin.js`,
  `skills/explore-directions/assets/variant-switcher.html`) stay on their neutral `--uif-*` palette
  so harness chrome never blends into the consumer's prototype under review, and `formal-verification`'s
  standalone SVG chart stylesheet stays free of HTML chrome bar, toggle, logo slot and comment markup.

## The `branding` setting, schema and resolver, 2026-11-27

- **`rendered-views` gains the `branding` key and schema.** `SCHEMA` and `BRANDING_SCHEMA` in
  `lib/view-registry.mjs` admit `branding` (`palette.light`, `palette.dark`, `type` stacks and
  embedded `fonts`, and `logo` inline SVG, embedded PNG/JPEG/SVG file and text `label`) beside
  `medium`, along with the canonical `BRANDING_USER_CONFIG_OPTION` manifest shape.
- **`lib/view-settings.mjs` resolves `branding` in plain ADR 0075 order.** Personal override, then
  team, then `userConfig`, then shipped defaults, reporting the supplying layer per key. Values are
  validated per layer (six-digit hex, closed font charset, builder SVG allowlist, magic-byte checks
  for PNG/JPEG and WOFF2/WOFF/TTF/OTF encoded as `data:` URLs, `--team-ref` reading committed blobs
  only), and the WCAG 2.1 contrast floor drops any failing override back to the shipped value with
  a notice naming the role, scheme, pair and ratio.

## A page may embed a logo and brand fonts, 2026-11-26

- **The builder's policy gains `img-src data:` and `font-src data:`.** Interactive rule 3 states the
  builder's exact policy string, which now carries both directives and no other new source.
- **The validator admits a `data:` URL in two positions.** The report profile, and with it the
  interactive profile, admits a base64 PNG or JPEG as the `.rv-logo` rule's one `background-image`
  (the logo slot, at the top level or inside `@media`, `@supports` or `@layer`) and a base64
  WOFF2, WOFF, TTF or OTF font inside `@font-face`, both judged with CSS comments removed. Every other
  `url(`, scheme and URL-bearing attribute stays refused. This is the policy change ADR 0133
  records.

## A consumer may brand rendered pages, 2026-11-25

- **Palette, type and logo become consumer overrides.** The shared chrome section drops "no team or
  user theme override": a consumer may set the palette, the type stacks and a logo through
  configuration. Layout, the accessibility floor, the theme toggle and the comment box stay fixed,
  and a page still offers no accent or palette picker. ADR 0133 records the setting's home, the
  shared token layer, the migration order and the drift checks; no plugin implements it yet.

## A CDN library carries an integrity hash, 2026-11-21

- **The pinned CDN library is checked, not only pinned.** Every CDN `<script>` and `<link>` tag
  carries `crossorigin="anonymous"` and an `integrity` hash of the exact file its pinned URL serves,
  so a changed or republished file at that URL does not load. The exact-version pin stays; a
  version range cannot carry a hash. The `/architecture:improve` deepening report, the one shipped
  template that loads a CDN library, carries the hashes.
- **The clause gains two qualifiers.** `rendered-views-security-baseline` holds each inline copy to
  the `integrity` hash and `crossorigin="anonymous"`; the `/adhd:clarify` and `/architecture:improve`
  copies carry both.

## The architecture plugin carries the chrome, 2026-11-16

- **A fourth adopter.** `plugins/architecture/reference/html-chrome.html` is generated from the
  canonical chrome, for the `/architecture:improve` deepening report. The chrome is unchanged.

## A view may load a pinned CDN library, 2026-11-15

- **The self-containment bullet of the Security baseline is lifted.** A view may load a popular,
  widely used library from a public CDN, pinned to an exact version, and makes no other external request.
  A page that loads one has a fallback for when the CDN is unreachable, so it still shows its
  content. A view destined for a published claude.ai Artifact stays self-contained, and a page the
  shared builder or the escape helper emits stays under its validator profile.
- **The K0 and K1 policy gains one addition.** A page that loads a CDN library names that
  library's pinned version path in `script-src` or `style-src`; the base policy string is unchanged.
- **The escaping bullets and the interactive validator profile are unchanged.** The
  `rendered-views-security-baseline` clause's qualifiers follow the new bullet, and the shared
  chrome's network panel states the new rule.

## The reply-affordance and export-button rules move here, 2026-11-08

- **Loop closure holds both rules.** The reply-affordance rule and the export-button rule, with who
  they bind and their conformance surfaces, move from `docs/finding-your-unknowns.md` to two
  subsections of Loop closure and the export obligation, and conformance dimension dim-22 names
  the reply-affordance rule as its owner.

## The plan view reads PLAN.md, 2026-11-05

- **`planning:plan`'s view is built from PLAN.md, not session JSON.** The builder's plan kind parses
  the record and the page links to its Brief, behaviors, criteria, decisions and phases; the
  emitters list names the brainstorm view as the planning view that still takes JSON.

## Form and fallback chain replace rung and default ladder, 2026-11-04

- **Choosing the rung becomes Choosing the form.** Text, diagram, page and video are forms; the
  section and the genre-rubric entries call each one a form, and an emitter that defers the
  medium choice leaves the medium to `visualization:visualize`.
- **Default ladder and its reconciliation becomes Shipped fallback chain and its
  reconciliation.** An existing publishing emitter starts at the published artifact only by
  default, and the Artifact disable switches make the local file the first reachable medium.
- **Loop closure's five payload shapes are no longer called rungs.** The genre rubric's size budget
  names the medium selection, not a ladder.
- **The convention page's headings follow.** Its two moved-section stubs carry the new headings
  and link the new anchors.

## One canonical chrome with a theme toggle, and the redraw binding, 2026-11-04

- **The chrome moves to `lib/html-chrome.html`.** `scripts/sync-shared-copies.sh` generates each
  plugin's `reference/html-chrome.html` from it, its header after the doctype. The planning plugin
  carries a copy beside visualization and adhd.
- **The chrome carries a system/light/dark toggle and a comment box.** System is the default; the
  toggle is the only theme choice a page offers. The planning plan, brainstorm and design views
  copy the toggle and comment markup and the `rv-chrome` style rules.
- **Two runtime bindings.** `data-rv-theme` drives the toggle, and `data-rv-shows` with
  `data-rv-example` redraws a choice's example in the browser, with no network call and no
  storage.

## One medium resolver on the ADR 0075 scopes and one fallback chain, 2026-11-02

- **`medium` is set in the ADR 0075 scopes.** The argument, the lane plugin's `medium` option, the
  team file `docs/conventions/rendered-views.yaml` and the personal override
  `docs/conventions/rendered-views.local.yaml`. `lib/view-settings.mjs` resolves them for every
  view lane by the publish trust walk, now written out under The `rendered-views` settings.
- **The retired files give a notice, never a value.** `~/.claude/rendered-views.md`,
  `.claude/rendered-views.md` and `.claude/rendered-views.local.md` are no longer read; each names
  where its value moves, once per lane plugin per project while unchanged.
- **One fallback chain and one report line.** Reachability and preference becomes Reachability and
  the fallback chain: artifact, then file, then terminal, owned by `lib/view-registry.mjs`, and
  every view lane prints `view: <medium> (<what decided it>)`.
- **A team `artifact` no longer publishes a digest.** `/review:explain-change` honored a team
  `artifact` before; under the walk it is ignored with a notice, and the shipped default applies.

## The genre rubric applied to `knowledge:course-digest` and `knowledge:map-corpus`, 2026-11-02

- **Both are recorded with no lane.** Each has a person-facing step in a corpus genre: the
  course's repository report, and the corpus map's approval. In both the text rung loses nothing a
  page would add. Their other outputs are digests, records or handoffs, which stay markdown. The
  reasons are under Wave-1 adoption and grandfathered surfaces.

## The genre rubric applied to the remaining candidates, 2026-11-02

- **`codebase-health:audit` offers a rendered view.** Its report is in the reports genre and feeds
  a fix pass, so it offers to render the report through `visualization:visualize` and never builds a
  page itself. It reads `medium` from a `--medium` argument, then the three layers; `artifact` or
  `hosted` from the team layer passes `file`, so a team layer cannot publish.
- **`harness-ops:morning-brief` is listed as a shared-builder emitter.** It already built its status
  page from the printed brief; the contract now names it. A publishing `medium` from the team
  layer now keeps its page local, as the cascade concern requires.
- **Five more candidates are recorded with no lane.** `education:explain`, three knowledge skills
  and `testing:audit` were assessed and get none, each with its reason under Wave-1 adoption and
  grandfathered surfaces.

## `adhd:clarify` adopts the shared chrome reference, 2026-11-02

- **The chrome reference has a second adopter and is registered.** `adhd:clarify` carries a
  byte-identical copy at `plugins/adhd/reference/html-chrome.html` and cites it for its decision
  page. `scripts/cross-plugin-source-registry.txt` now lists `reference/html-chrome.html`, so the
  drift checker fails when the two copies differ.

## The grandfathered emitters resolve `medium`, 2026-11-02

- **No emitter is grandfathered on its ladder or `medium`.** `architecture:improve`,
  `education:teach` (topic mode), `prototype:explore-directions`, `prototype:pressure-test`,
  planning's interview decision table, PRD pitch view and design topology view, and
  `overengineering:audit` read `medium` from the argument, then the three `rendered-views` layers,
  and keep their shipped behavior when no layer sets it. None publishes a page itself. Each one's
  row implications are under Wave-1 adoption and grandfathered surfaces.
- **`ai-briefing:generate` keeps `--format` as its only selector.** No layer starts its HTML or
  PPTX build.
- **Two stale rows are removed.** `machine-health:audit` writes no model-written view, and
  `visualization:visualize` already reads the argument, its `medium` option and the cascade.

## The shared builder writes the page title, 2026-11-01

- **Rule 5 allows one builder-written title.** `buildView()` takes an optional `title` and
  writes it into the template's `<title>` as escaped plain text, with whitespace collapsed and
  the text cut to 80 characters. The runtime and validator still refuse any binding on
  `<title>`. `education:illustrate` passes the explainer's title and `review:explain-change`
  passes the digest's title, so a published page is named for its content, not its template.

## `adhd:clarify` resolves `medium` from the cascade, 2026-10-31

- **`adhd:clarify` leaves the grandfathered list.** It reads `medium` from the argument and the
  three `rendered-views` layers before choosing a rung. `terminal` or `file` from any layer keeps
  its decision table local, even with the Artifact tool present. `artifact` or `hosted` publishes
  only from the argument, `~/.claude/rendered-views.md`, or an untracked, gitignored overlay; a
  team-layer publishing value keeps the page in a local file. With no layer set, its shipped
  ladder is unchanged.
- **Four lanes name the source of `medium`.** `adhd:clarify`, `review:explain-change`,
  `visualization:present` and `visualization:visualize` tell the reader which layer supplied
  `medium`, or "shipped default". The publish gates in `explain-change` and `present` are
  unchanged.

## `machine-health:audit` builds its decision page through the shared builder, 2026-10-21

- **The `machine-health:audit` decision page uses the shared builder.** Each run writes a local
  page from `latest.json` with the interactive profile; machine-derived text reaches it only as
  data. Its copied payload carries the picked row ids, the run stamp as a builder-assigned choice,
  and the owner's note, and `machine-health:setup picks` resolves it against the run's id map. The
  convention lists the page with the emitters on the shared builder. The static report view the
  model writes in the audit's step 6 stays grandfathered until a cut that waits on eval evidence.

## Two escape exceptions are named, 2026-10-18

- **Python stdlib `html.escape` emitters and the repo-sweep JSON splice are documented
  exceptions** to routing through `lib/html-escape.mjs`, each with its reason, under Documented
  escape exceptions in the security baseline. No shared Python helper is added.

## `education:illustrate` leaves the grandfathered set, 2026-10-18

- **`education:illustrate` defaults to a local `file`, then `terminal`.** It publishes an artifact
  only when an argument or a layer asks for one. It no longer rides the shipped artifact-first
  ladder.
- **Emitter list corrected.** It builds through the shared builder's interactive profile, so the
  convention lists it with the emitters on the shared builder, not the escape-helper gate.

## A failed hosted replace is retried as a create, 2026-10-11

- **The hosted lane recovers from a page deleted elsewhere.** When `pages-publish --id` fails
  with exit 6, the lane retries once without `--id`, records the new id in the sidecar, and lists
  the old id under `stale` for deletion, as for any changed id. A refusal (exit 4) is not retried.

## The `hosted` medium and the `pages-publish` contract, 2026-10-04

- **`medium` gains `hosted`.** A page goes to a shared page host through the operator's
  `pages-publish` command, whose contract (arguments, stamp and temp-directory rules, JSON stdout,
  exit codes) is in the new section The `hosted` medium. Only `/review:explain-change` publishes
  hosted; every other lane reads `hosted` as `artifact`. A team layer cannot select it.
- **The gate always runs for a hosted page.** No layer skips it: a credential refuses the upload,
  and a repository that is not `PUBLIC` or a machine path or hostname sends the page to the private
  host. The gate reads the built page, not the diff. Only the listed shapes are caught, and only
  the plugin gate checks repository visibility.
- **New credential shapes for every lane**: an R2 key pair, an Azure client secret, Cloudflare's
  prefixed tokens, and upload tokens.
- **Rule 7: the save button stays on a top-level `https:` page.** A framed page still loses it.
- **`medium` is no longer called a taste dial.** It decides whether a view leaves the machine, so
  the cascade section says the trusted layers and the gate, not the preference, keep publishing
  safe; the `ai-slop` precedent stays for future presentation-only keys.

## Decks use the account's Slides Artifact type, 2026-10-03

- **New section, Artifact types (#5867).** It says when a producer uses a claude.ai Artifact type
  instead of the shared builder, finds the type at run time through the Artifact tool's
  `quickstart`, falls back to the markdown record when the account has no such type, keeps K2
  content to escaped text, and runs the shared publish gate before the type's create call.
- **`visualization:present` is the deck lane and the second `artifact` default.** It is listed
  under Emitters through an Artifact type and in Default ladder and its reconciliation.
- **The publish gate is a shared library.** `lib/publish-gate.mjs` holds the credential patterns
  and the gate that `review:explain-change` used inline; both lanes carry a generated copy. It
  also resolves the trusted medium layers, so a team file can keep a deck local but never publish it.
- **A K2 deck is held to an allowlist**, read by a quote-aware tokenizer that fails closed, and the
  create call's title is the one the gate read.

## The Claude-interactive tier opens to builder pages, 2026-10-03

- **`session-bridge` meets rule 9, and the triage board and plan view adopt the tier (#5868).** Every wait
  answer now carries the untrusted-content framing contract as its data note. The bridge's new view app
  hands the token only to same-origin page script, so it never enters the page's markup, ends itself and
  its token 600 seconds after the session's watcher last waited, and takes page
  actions holding only builder keys, row ids and the reader's notes. The builder's `--connect` adds one
  `connect-src` naming the loopback origin, which the validator checks. The tier stays closed to
  model-written pages. Rules 3 and 9 and View tiers record the change.
- **Rule 9's token wording states what the code does.** The token is minted per server run, and the
  server exits `IDLE_SECONDS` after the session's last wait (and on stop). The view app also matches
  its validators in full, so a trailing newline no longer passes, and refuses a data dir that is not
  owned by the user or is open to group or other.

## The digest publishes as an Artifact by default, 2026-10-03

- **`review:explain-change` ships `medium: artifact` (#5856).** With no layer setting
  `medium`, the digest page is published as a private Artifact when the repository is public
  and no hunk looks like a credential; otherwise it falls back to `file` and names
  `medium: artifact` as the opt-in. An operator who wants it local sets `medium: file` in a
  personal layer.

## The digest lane is `review:explain-change`, 2026-10-03

- **`review:pr-explainer` is renamed `review:explain-change` (#1217).** The digest lane
  builds an interactive page through the shared builder from a checked-in template, ships
  `medium: file`, and keeps the planned `artifact` default behind its own review. The
  escape-helper bullet and the thin-skill example name the new lane.

## The first interactive emitter, 2026-10-03

- **`education:illustrate` replaces `education:eli5` on the escape-helper emitter list
  (#5858).** It builds its page through the shared builder's interactive profile, from a
  checked-in template plus the explainer model as JSON data, and writes the markdown
  record from the same model.

## The map-* skills offer views on the builder, 2026-10-03

- **The `architecture` `map-*` skills offer interactive views built by `lib/view-builder.mjs` (#5863).**
  One checked-in template plus the skill's JSON record as data, through the interactive profile, with the
  destination taken from the `medium` key. The markdown and the record stay the record.

## Post-mortem and blindspot views on the builder, 2026-10-03

- **`debugging:debug` and `discovery:blindspot` offer interactive views built by `lib/view-builder.mjs` (#5864).**
  Each view is a checked-in template plus the session's JSON as data, through the interactive profile, with
  the destination taken from the `medium` key. Log, error and repository text reaches the page only as data.

## Plan and brainstorm views move onto the builder, 2026-10-03

- **`planning:plan` and `planning:brainstorm` offer interactive views built by `lib/view-builder.mjs` (#5866).**
  Each view is a checked-in template plus the session's JSON as data, through the interactive profile, with the
  destination taken from the `medium` key. The model-written HTML offer in both skills is gone.

## The shared builder ships, 2026-10-02

- **`lib/view-builder.mjs` and `lib/view-runtime.js` implement both validator
  profiles (#5852).** The builder fills a report template's slots with escaped text,
  or puts an interactive page's data only in the JSON data block and inlines the
  runtime under a policy that pins it and the page's style by hash. It refuses any page
  that fails its profile. A lane whose context holds K2 text may now emit through it.
  Rule 7 records what publishing the sample showed: the artifact host wraps the page,
  so the page's policy meta is not applied there, and the host blocks downloads.
- **Six clarifications from the #5875 security review.** Rule 7 forbids the runtime
  from writing a data value to any attribute, URL, or selector. Rule 5 makes ids
  opaque tokens never derived from data and bans pre-filling a form control from
  data. Rule 4 allows `<a href="#id">` and a runtime-created `blob:` download anchor.
  Rule 2 says the runtime reads the data block only with `JSON.parse`. Rule 8 names
  the marker string for each profile and falls back to the report profile for any
  other. A record outside the repository keeps K0 or K1 only with a
  `content-class` provenance line, and a K0 or K1 page inlines its fonts and scripts.
- **Rule 5 refuses bindings outside page text.** No `data-rv-*` binding on `html`,
  `head`, `title`, `meta`, `style`, or `script`, and no content binding on a form
  control, so data cannot become CSS inside the artifact host, where the page's policy
  is not applied.

## Tiers and content classes, 2026-10-02

- **Views gain tiers, content classes, and a validator profile (#5851).** Four
  tiers (static, client-interactive, animated, Claude-interactive), with
  person-facing views interactive by default and reports allowed to stay static.
  Content classes K0 (session-authored) and K1 (this repo's default-branch files)
  may use model-written script under a minimum CSP; K2 (attacker-controllable
  text, and anything derived from it) is builder-only: a checked-in template plus
  escaped JSON data. Model-written text and script are K0 only when the context
  that writes them holds no K2 text; otherwise the page is K2. The class rules
  bind every emitter now, grandfathered ones included; only their ladder and
  `medium` stay grandfathered. Until the builder ships, a lane whose authoring
  context holds K2 text emits the markdown record, terminal output, or a static
  report-profile page through `lib/html-escape.mjs`. The interactive
  validator profile is specified for the shared builder, with an exact
  script-body exemption, `base-uri` and `form-action` set to `'none'`, named SVG
  refusals, and a Claude-interactive rule whose framing, token, and gate bullets
  bind `session-bridge` for every message from every page. The
  Claude-interactive tier is closed to every class until `session-bridge` exists
  and meets that rule; the per-session token, not the origin, authenticates a
  page, since a `file://` page sends `Origin: null`. New rung guidance says when
  text beats a diagram, a page, or a video.
- **Three amendments.** The boundary rule now names video and audio as views and
  emits person-facing views interactive by default; dual-audience reports still
  offer. The generator-skill ban becomes "no generic HTML skill; thin
  intent-named skills allowed". The pull-request digest takes `medium: artifact`
  as its default once its own external-publication review signs off.
- **Record bundle.** The new
  [record-bundle convention](../record-bundle/README.md) holds a record with its
  diagrams and media; views are written outside it. Its links stay inside the
  bundle, and an externally sourced SVG or diagram source in it is K2 and is
  never inlined as markup in a view.
- **Fourth security review.** Every copy, export, and download payload on a K2
  page holds to rule 9's first bullet (reader input plus builder-assigned ids,
  no Pattern 3 prompt or Pattern 5 record built from data-block strings), and
  text pasted or exported from a K2 page is K2. K2 SVG and diagram sources
  render as text or as builder-generated SVG, never as inlined markup. A
  subagent's request is K0 only when it is the user's own typed text; a brief
  from a parent context holding K2 text is K2. The K0/K1 meta CSP is the first
  element after the charset meta, and its policy is exact plus one permitted
  `connect-src` addition.
- **Fifth security review.** Operator-installed configuration is K1: the
  user's CLAUDE.md, AGENTS.md, and rules, installed plugins' skill and agent
  text, installed MCP servers' instructions, and harness status blocks. What
  those tools return during the task is K2. The fresh-subagent K0 example now
  counts that configuration as part of a K2-free context.

## Generated helper copies, 2026-10-02

- **Each adopting plugin's `lib/html-escape.mjs` is generated output (#5836).**
  `scripts/sync-shared-copies.sh` writes it from the canonical with a generated-file
  header and drift-gates it, replacing `scripts/sync-html-escape.sh` (ADR 0019,
  amended). No boundary-rule, genre, or cascade-key change.

## Sharing claim and chrome background, 2026-10-02

- **The sharing paragraph records the repository decision plus a pointer**, an as-of date and a
  recheck trigger, in place of the earlier "verified absent" claim. It states no upstream text.
- **The chrome's ivory background is the sanctioned default.** No skill's styles-to-leave-out
  list names a cream or off-white background; those lists name layout habits. Carve-outs for
  pull-request diffs, fetched content and other repositories' files now read "until the lane is
  wired through the escape helper", not "until the helper ships". No boundary-rule, genre, or
  cascade-key change.

## Education lanes on the escape helper, 2026-10-02

- **`education:eli5` and `education:teach` in codebase mode build their HTML with a checked-in
  builder (#5845).** Each routes every interpolated repository string through the synced
  `lib/html-escape.mjs` and stamps the generator marker. `education:eli5` joins the emitter list
  as an escape-helper lane; `education:teach` stays grandfathered for topic mode. No
  boundary-rule, genre, or cascade-key change.

## Three more lanes on the escape helper, 2026-10-02

- **`knowledge:video-digest`, `harness-ops:observability` and `event-storming:simulation` build
  their HTML with a checked-in builder (#5846).** Each routes every interpolated external string
  (fetched transcripts and titles, telemetry strings, board text) through the synced
  `lib/html-escape.mjs` and stamps the generator marker. The two that were grandfathered
  (`harness-ops:observability`, `event-storming:simulation`) leave that list; the escape-helper
  lanes are named in the emitters paragraph of the README. No boundary-rule, genre, or
  cascade-key change.

## Escape helper, 2026-09-28

- **The wave-2 escape helper shipped (#3605).** `lib/html-escape.mjs` is the
  canonical copy, synced into each adopting plugin at `lib/html-escape.mjs` and
  drift-gated by `scripts/sync-html-escape.sh`. Emitted pages carry a generator
  marker that `validateRenderedPage` checks. `/review:pr-explainer` is the first
  lane on that gate. Existing carve-outs that still do not render another
  repository's files stay in place until those lanes are wired through the
  helper. No boundary-rule, genre, or cascade-key change.

## Template vendoring, 2026-09-28

- **Whole-page vendoring of the 31 html-effectiveness corpus templates is
  declined (#3608).** The derived chrome/token reference remains the sanctioned
  shared piece. Per-genre page-shape is a pointer to the public gallery. A
  future single-page vendor must name which source it took (gallery Apache-2.0
  headers vs `anthropics/html-effectiveness` MIT) and carry the matching
  notice. No boundary-rule, genre, or cascade-key change.
