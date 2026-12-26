# The bundled `design` skill: verification record

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md). Each row is a four-part
record: the claim, the basis it rests on, the date it was checked (left empty on pointer rows), and the event that makes it
worth checking again. The `visualization` plugin's `visualize` skill keeps its own record against
the same surface in its decision-matrix catalog.

| Claim | Basis | As of | Recheck when |
|---|---|---|---|
| `/design` drafts a hand-editable design canvas published as an Artifact, and is gated. What it drafts, how the person edits and exports it, and its gates are read live, not from this row | Pointer: when offering `/design` or answering what it produces or requires, fetch [Artifacts: Draft a design canvas](https://code.claude.com/docs/en/artifacts#draft-a-design-canvas) and its parent [Start from a Slides, Design, or Docs template](https://code.claude.com/docs/en/artifacts#start-from-a-slides-design-or-docs-template) live |  |  |
| The canvas inherits every artifacts availability condition; this skill never lists them | Pointer: when deciding whether the canvas can be offered, fetch [Artifacts: Availability](https://code.claude.com/docs/en/artifacts#availability) live |  |  |
| The 2.1.285 binary resolves one bundled `design` registration, model-invocation-disabled, user-invocable and gated. The model never lists or invokes `design`, so this skill offers `/design` to the person instead. It is a user-only design-Artifact creator (standalone `claude.ai/design` and its former `ClaudeDesign` hub closed in v2.1.349); its identity string, which the offer quotes, is "Make a new Design artifact from a brief" | Probe: `/harness-ops:inventory` on the 2.1.285 binary, 2026-09-29, plus a string search of the same binary, 2026-09-30; standalone closure verified on v2.1.358, 2026-12-26 | 2026-12-26 | A release makes the `design` registration model-invocable, changes its description (the identity string the offer quotes), changes its gating, or splits or merges its registrations |
| Settings can remove the skill | Pointer: when a person asks how to turn `/design` off, fetch [`disableBundledSkills`](https://code.claude.com/docs/en/settings-reference#disablebundledskills) and [`skillOverrides`](https://code.claude.com/docs/en/settings-reference#skilloverrides) live |  |  |
| Changelog v2.1.349 names `/design-sync`, removes `/design-login`, `/design consent`, and `/design revoke`, and records standalone Claude Design's closure; the `/design` canvas version floor still comes only from the first row's pointer | Probe: Claude Code changelog v2.1.349 (<https://code.claude.com/docs/en/changelog#2-1-349>) | 2026-12-26 | A changelog entry names `/design` or changes the canvas version floor |

## Why the verdict is complementary

`/design` drafts a persistent, shareable canvas that the user edits by hand. This skill builds throwaway variants as a local HTML mockup by default, or on the real stack on request, switchable
from a control bar, and captures only the winning-variant key. The canvas is the right shape when
the user wants to keep tweaking a layout; the mockup is right when the question is which
direction, answered and discarded.

## Presence and the offer

The model cannot check presence: a model-invocation-disabled skill never enters its listing. When
the intent selector lands on the HTML mockup substrate, build the mockup either way and give the
user the conditional sentence from the Boundary section ("If /design is available in your session
..."), with the lifecycle difference stated; the user checks their own session and runs
`/design <scope>` if they want the canvas.
