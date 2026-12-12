# Changelog for the authoring-formats convention

Notable changes to the authoring-formats contract. Per the README's Versioning section, removing a
key, removing an allowed value, or changing a default is a major change; adding a key or an allowed
value is minor; clarification is a patch. A recheck of the Mermaid-C4 record lands here only when
it produces a drift outcome; refreshing the record's as-of date with no verdict change is no entry
and no version bump, per the upstream-drift contract's "When a trigger fires".

## [1.0.9] - 2026-12-08

Clarification. The resolution ladder anchors at the git toplevel of `${CLAUDE_PROJECT_DIR}` when
set, else of the current directory, and the layer and ladder text name the surface as "this
surface". No key, allowed value, or default changes.

## [1.0.8] - 2026-11-18

Clarification. No key, allowed value, or default changes.

- The Mermaid-C4 record no longer restates mermaid's C4 docs: the decision rests on the condition
  this repository owns (no reader of the key can emit mermaid C4), and the stability and landscape
  questions are read at the record's pointer, per upstream-drift 6.0.0.

## [1.0.7] - 2026-11-11

Clarification. No key, allowed value, or default changes.

- The Mermaid-C4 record drops its as-of date and keeps its named trigger, per upstream-drift
  owner decision D26: it records no upstream number or string.

## [1.0.6] - 2026-11-11

Clarification. No key, allowed value, or default changes.

- **Record shape follows upstream-drift 5.0.0.** The Boundary and C4 dialect surfaces sections no
  longer name a four-part record: the upstream-drift contract now requires an as-of date and recheck
  trigger only on a stored value, and the Mermaid-C4 record's named trigger is unchanged.

## [1.0.5] - 2026-11-04

Clarification. No key, allowed value, or default changes.

- **Mermaid-C4 record re-derived (#12998).** The record's recheck trigger fired: the banner it
  quoted is gone from mermaid's C4 page. Outcome: `mermaid` stays out of `diagram_dialect.system`.
  Basis: on the 2026-11-04 read, mermaid did not document its C4 syntax as stable, and no reader
  of the key has a mermaid C4 resolver path or renderer. The landscape default and the landscape
  output shape are unchanged, since mermaid still documented no landscape type. The record now
  takes the upstream-drift 2.x shape: the decision in our words, a pointer, an as-of date of
  2026-11-04, and a trigger for any of three events: mermaid documents the C4 syntax as stable,
  mermaid documents a landscape type, or an issue in this repository asks for mermaid C4 output
  from a reader of `diagram_dialect.system`.

## [1.0.4] - 2026-10-29

Clarification. No key, allowed value, or default changes.

- **One bundled copy per plugin (#10119).** A consuming plugin restates the ladder once, in a file
  it bundles, and each of its reading skills points at that file instead of carrying its own copy.
  The planning plugin's copy is `plugins/planning/context/authoring-formats.md`.

## [1.0.3] - 2026-09-28

Clarification. No key, allowed value, or default changes.

- **Architecture map readers (#4639).** `diagram_dialect.system` gains four readers:
  `/architecture:map-components`, `/architecture:map-context`, `/architecture:map-containers`,
  and `/architecture:map-deployment`. Each draws a C4 view of the code only when the key names
  `likec4` or `c4-plantuml`; unset, the view is not drawn, and mermaid stays refused.
  `diagram_dialect.data` gains `/architecture:map-data`. `landscape_dialect` stays the
  architecture plugin's key for `/architecture:map-landscape` alone.

## [1.0.2] - 2026-09-08

Clarification. Ladder step 3 now says the printed home is repo-relative and must be joined to the
root resolved in step 1 before the convention doc is read, so an agent whose cwd is not the repo
root does not open the wrong file.

## [1.0.1] - 2026-09-08

Clarification patch: no key, allowed value, or default changes.

- **Two C4 dialect surfaces (#3910).** `diagram_dialect.system` (the opt-in container view
  `/planning:design` emits) and `landscape_dialect` (the system landscape
  `/architecture:map-landscape` emits) are different artifacts, so their defaults may differ. The
  README now maps both. Mermaid C4 remaining experimental is why the system key still refuses
  mermaid; it is not a claim that mermaid is unfit for the landscape surface.
- **Recheck-trigger consequence extended.** The existing four-part mermaid-C4 record (as-of
  2026-09-06, not refreshed) now also covers whether `landscape_dialect`'s mermaid default should
  change, and whether `/architecture:map-landscape`'s mermaid output should use a dedicated
  landscape type instead of a `C4Context` diagram without a focal system. The trigger fires on
  either the experimental banner dropping or mermaid documenting a dedicated landscape type.
  Architecture cites that record rather than carrying a second stamp.

## [1.0.0] - 2026-09-06

First release. Registers the concern, declares both keys, and states the resolution ladder
consuming skills restate.

- **`acceptance_criteria_format`** takes `free-text` (default) or `ears`. `free-text` is today's
  behavior; `ears` selects the five EARS patterns as the shape emitted criteria are tagged with.
- **`diagram_dialect`, split by artifact kind.** `data` takes `mermaid` (default) or `dbml`;
  `system` takes `likec4` or `c4-plantuml` and has **no default**. The system key is deliberately
  defaultless: a default would make a consumer who never opted in start emitting a C4 container
  view they did not ask for. Unset, no C4 view is emitted and the design skill behaves exactly as
  it does today. The `data` key can carry a default because `mermaid` is already what those
  artifacts are emitted in, so the default adds no output.
- **Mermaid is not offered for the system key**, carrying a four-part upstream-drift record:
  claim (Mermaid documents its C4 diagram type as experimental), basis
  (<https://mermaid.js.org/syntax/c4.html>, rung-2 `curl` read, 111,058 bytes, page arrived whole),
  as-of date (2026-09-06), and recheck trigger (that page dropping the experimental banner).
- **Consumer surface in convention-doc expression**: `<home>/authoring-formats/README.md`, one
  layer (team, via the pointer line), no overlay channel, unknown keys inert. Neither key is a
  plugin-manifest option: a team-shared format choice has no per-operator axis, per
  `docs/plugin-philosophy.md` § Configuration ownership and scope.
- **Resolution ladder** stated in a copyable block: anchor, home resolution, read, layer order,
  defaults, soft degrade, provenance reporting. A consuming skill restates it rather than citing
  this file, because an installed plugin never sees this repository's `docs/conventions/`.
- **Registered** in the convention registry in `docs/plugin-philosophy.md` and in the
  [config-cascade](../config-cascade/README.md) Implementers table.

No skill reads either key on `main` at this release. The consuming changes are separate slices,
each of which adds its own reading and updates the Consumers table in the same change.
