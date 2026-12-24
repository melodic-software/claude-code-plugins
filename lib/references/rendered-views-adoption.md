# Rendered views: wave-1 adoption and grandfathered surfaces

Companion ledger to [`rendered-views.md`](rendered-views.md), tracking per-emitter adoption of the
shared `medium` resolver, escape-helper gate, shared builder, genre rubric assessments, and
security-baseline retrofit list.

## Wave-1 adoption and grandfathered surfaces

Wave-1 adopter (cascade wiring plus chrome citation): `visualization:visualize`. Second chrome
adopter, citing its own byte-identical copy: `adhd:clarify`.

Emitters that resolve `medium` through the shared resolver (see
[The `rendered-views` settings](rendered-views.md#the-rendered-views-settings)), keeping their
shipped default only when no scope sets it: `adhd:clarify`. Its output prints the resolver's report
line and notices.

`architecture:improve` resolves `medium` through the shared resolver (producer `architecture`, see
[The `rendered-views` settings](rendered-views.md#the-rendered-views-settings)) and publishes
nothing: `terminal` skips the HTML report and leaves the candidate artifact; every other value
writes the local report.

Emitters that resolve `medium` from the argument, then the cascade, and publish nothing themselves.
None has a `medium` option, so no
plugin dial sits between the argument and the cascade. Each names the source of `medium`, or
"shipped default", and keeps its shipped behavior when no layer sets one:

- `education:teach` (topic mode): `terminal` writes `lesson.md`; `file` keeps the host-aware
  format choice and drops the artifact-share offer; `artifact` and `hosted` keep the offer.
- `prototype:explore-directions`: the mockup stays a local file at every value; `terminal` and
  `file` drop the design-canvas offer, since the canvas is published.
- `prototype:pressure-test`: `terminal` picks the terminal app; `file`, `artifact` and `hosted`
  override nothing, so the audience routing still picks the shell, and an HTML demo stays a local
  file. An explicit shell request still wins.
- `planning:interview`'s read-only decision table, `planning:prd`'s pitch view and
  `planning:design`'s topology view (`plugins/planning/reference/rendered-view.md`, "Other optional
  views"): `terminal` writes no file; every other value writes the local file.
- `overengineering:audit`: `terminal` drops the offer to render the findings through
  `visualization:visualize`; `file` keeps the offer and passes `file` to it; a value from the
  `--medium` argument keeps the offer and passes that value to it; every other value keeps the
  offer and leaves the medium to `visualization:visualize`.
- `ai-briefing:generate`: only `--format` selects HTML or PPTX, so no layer starts the build; the
  briefing stays markdown under every layer.
- `codebase-health:audit` (genre: reports; dual-audience, since its findings feed a fix pass):
  `terminal` drops the offer to render the report through `visualization:visualize`; `file` keeps
  the offer and passes `file` to it; a value from the `--medium` argument keeps the offer and
  passes that value to it; `artifact` or `hosted` from the team layer keeps the offer and passes
  `file` to it, so a team layer cannot publish; every other value keeps the offer and leaves the
  medium to `visualization:visualize`.

`visualization:visualize` reads the argument, its `medium` option and the cascade (the Wave-1
adopter above). `machine-health:audit` writes no model-written view: its report is markdown, and
its decision page is on the shared builder (below). Every surface the grandfathered list named has
left it, and the list is empty.

Emitters on the escape-helper gate (the third bullet of the security baseline), each building
its page with a checked-in builder: `education:teach` (codebase mode),
`knowledge:video-digest`, `harness-ops:observability`, `event-storming:simulation`. They left the
grandfathered list when they moved onto it.

Emitters on the shared builder (`lib/view-builder.mjs`, interactive profile): `education:illustrate`
(`plugins/education/skills/illustrate/scripts/build-explainer.mjs`), which has left the grandfathered
set and defaults to a local `file`, then `terminal`, publishing an artifact only when an argument or
a layer asks for one; `planning:brainstorm`, offering its view from a checked-in template plus the
session's JSON as data, and `planning:plan` and `planning:design`, offering views of PLAN.md and of its
`## Design` section, each kind an entry in the
builder's view-kind registry rendered through `render(producerId, kind, record)`
(`plugins/planning/scripts/build-view.mjs`); `debugging:debug` (post-mortem) and `discovery:blindspot`, built
the same way (`plugins/debugging/scripts/build-view.mjs`, `plugins/discovery/scripts/build-view.mjs`); and the
`architecture` `map-*` skills, each offering a view of its JSON record from one checked-in template
(`plugins/architecture/scripts/build-view.mjs`); and the `machine-health:audit` decision page, which
its orchestrator builds for each run from `latest.json`
(`plugins/machine-health/skills/audit/scripts/build-checkup-view.mjs`), with a copied payload that
`machine-health:setup picks` resolves against the run's id map; and `work-items:morning-brief`
(genre: reports and status), which builds its status page from the printed brief
(`plugins/work-items/skills/morning-brief/scripts/build-brief-view.mjs`) and resolves `medium` from
the cascade, defaulting to a local `file`; `artifact` or `hosted` from the team layer keeps the page local.

Assessed under the genre rubric and given no producer:

- `education:explain`: a concept explainer, but its answer is short text the reader uses where they
  read, the cheapest form. Its page and video views already exist as `education:illustrate` and
  `explainer-video:produce`.
- `knowledge:docpage-digest` and `knowledge:distill`: each delivers a
  record a later pass reads (a knowledge slice with its interview handoff, skill reference files). The next consumer is that pass, not a person, so no genre
  applies. `knowledge:video-digest` is on the escape-helper gate (above).
- `knowledge:course-digest` (genre: reports, for `repo-candidates.md` and `action-items.md`;
  dual-audience, since each action item needs research before adoption): the person works the
  report in the markdown itself, ticking `action-items.md`'s checkboxes, so a page would be a
  read-only second copy and the text form loses nothing. Its course directory (transcripts,
  frames, module summaries) is a digest, which is always markdown. The course is paid content
  kept in a private work root, so a view of it could never publish.
- `knowledge:map-corpus` (genre: plans presented for approval, for its Phase 3 map approval;
  dual-audience, since later phases re-read the approved `link-map.json`): the person approves or
  narrows a map of at most `max_resources` in-corpus rows (default 30), shown as tallies, the
  in-corpus list with reasons, bounds and batch plan, which the text form serves without loss.
  `queue.json` lists the URLs handed to the `knowledge:docpage-digest` runs; it is a record, so
  it gets no view. `mapper-handoff.md` (genre: reports) goes to `planning:interview` when that
  plugin is installed, and its read-only decision table (above) is the view of what comes next;
  otherwise the person reads it directly. It is a short markdown summary of tallies, `uncertain`
  verdicts with evidence, companion and external lists, and drop candidates, so the text form
  serves those drop decisions without loss.
- `testing:audit`: the scanner's output, presented as the script prints it: one rule-tagged
  `path:line` row per finding and a coverage block. Its gate (`--check`) and its fix-pass file
  (`--persist-findings`) are separate script modes. The text form loses nothing a page would add.

Emitters through an Artifact type (see [Artifact types](rendered-views.md#artifact-types)):
`/visualization:present`, a deck made from the account's Slides type, gated by
`plugins/visualization/skills/present/scripts/check-deck.mjs`.

Retrofit list (existing producers rendering untrusted-ish content, aligned to the security
baseline by the tracked retrofit issue, not silently): `adhd:clarify`,
`architecture:improve`. Each HTML producer repeats the
baseline's rules in its own instruction text (a skill runs where this file is not on
disk) and keeps only additions specific to that surface. `architecture:improve` also
carries the third bullet's exception: the escape helper has shipped
(`lib/html-escape.mjs`), and wiring that producer through it remains the retrofit, so
another repository's files are still not rendered to HTML. `visualization:visualize`
keeps the same carve-out. The first two bullets are registered as the `rendered-views-security-baseline` clause in
`scripts/contract-clause-registry.json`, so `scripts/check-contract-clause-coverage.py`
holds each inline copy to every one of them.

## Named readers

- `lib/references/rendered-views.md`
