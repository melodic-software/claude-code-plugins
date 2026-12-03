# Alias binding and rate-limit windows: tiers

The tier table above binds each tier to an alias, never to a model version, so a release that
moves an alias needs no edit here. Which model an alias resolves to, on each provider, is read live
from the model page whenever it matters, and never restated in this convention.

- **Pointer:** for what each alias resolves to on each provider, see
  [Model aliases](https://code.claude.com/docs/en/model-config#model-aliases); for each model's
  position and capabilities, see
  [models overview: compare models](https://platform.claude.com/docs/en/about-claude/models/overview#latest-models-comparison).

The reasons behind each binding:

- **frontier binds `best`, not `fable`.** We bind the frontier tier to `best` because that alias
  names the tier rather than a model family, so the binding does not pin a stale model; what it
  resolves to today is in the 2026-11-09 note below. For Fable's access, version and billing
  requirements, see
  [Work with Fable](https://code.claude.com/docs/en/model-config#work-with-fable).

  *Note, 2026-11-01:* `best` is a launch alias, not a value the Agent tool's per-invocation
  `model` takes
  ([subagents: choose a model](https://code.claude.com/docs/en/sub-agents#choose-a-model)). A
  lane's frontier-tier Agent dispatch, the security-surface rule's included, therefore names `opus`
  while the Fable rung waits on an owner decision and a per-week Fable allowance, as the CI lane profiles' ladder paragraph under "Models" in
  `docs/conventions/pr-pipeline/README.md` records, and `fable` once both are set. The lane prompts follow this note.
  One exception: the explicit-`autopilot` pre-escalation resolver (babysit-loop's
  `reference/pre-escalation-dispatch.md`) does not take `opus`, because `opus` is also the strong
  tier's alias and adds no capability over the review-work model that reference rules out; while
  the Fable rung is off, that run escalates instead of dispatching.
