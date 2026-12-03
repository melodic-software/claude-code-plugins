# Alias binding: tier bindings

The tier table in [capability-tiers.md](capability-tiers.md) binds each tier to an alias, never to a model version, so a release that
moves an alias needs no edit in this convention. Which model an alias resolves to, on each provider, is read live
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

  *Note, 2026-11-09:* from Claude Code v2.1.321, `best` resolves to the same model as `opus`, so
  a frontier launch on `best` runs Opus. The binding stays `best` by owner decision (2026-11-09): lane dispatch already
  names `opus` while the Fable rung waits on the owner, so nothing a lane runs changes. Binding the
  frontier tier to `fable` is part of that same pending decision. Pointer:
  [Model aliases](https://code.claude.com/docs/en/model-config#model-aliases). As of: 2026-11-09.
  Recheck trigger: that table changing what `best` resolves to.
- **strong binds `opus`.** We bind the strong tier to `opus` because the models overview names the
  model it resolves to as the general starting point; raw capability order (Fable above Opus) does
  not decide the binding alone.
- **fast binds `sonnet`.** We bind the fast tier to `sonnet` for mechanical items whose output an
  objective check decides, where its speed and cost against the tiers above (see the models
  overview) pay. The tier has nothing to do with Claude Code's fast mode, a separate speed setting
  on the models its page lists. Pointer:
  [Speed up responses with fast mode](https://code.claude.com/docs/en/fast-mode) (the supported
  models sit in the page's opening).
