# Loop-lane launch prompts

Reusable templates for the three-lane topology plus on-demand parked-decision burn-down (3b).
Load only the spokes for the lane you are launching.

## Prompt assembly order

When pasting a complete launch prompt for a lane split across multiple spokes, concatenate that
lane's spokes in the left-to-right order listed in [Spokes](#spokes) below (following each spoke's
`Continue:` link from `=== COPY FROM HERE ===` through `=== COPY TO HERE ===`), then replace every
`{{...}}` placeholder per [variables-and-injection.md](variables-and-injection.md).

## Shared factory glossary

Look up canonical factory terms on demand before naming workflows, labels, or sections:
[Shared factory glossary](https://github.com/melodic-software/standards/blob/main/standards/process/factory-glossary.md).

## Launch effort pins

```bash
claude --model opus --effort high     # worker lane
claude --model opus --effort medium   # merge lane
claude --model opus --effort high     # attended queue
```

## Spokes

| Topic | Spokes |
|---|---|
| State ownership & variables | [state-ownership.md](state-ownership.md), [variables-and-injection.md](variables-and-injection.md) |
| <a id="per-repository-profile"></a>Repository profile & adoption | [commands](per-repository-profile-commands.md), [classification](per-repository-profile-classification.md), [surfaces](per-repository-profile-surfaces.md), [adopting](adopting-a-repository.md) |
| Models & concurrency | [tiers](models-tiers.md), [effort](models-effort.md), [concurrent-workers.md](concurrent-workers.md) |
| <a id="1-worker-lane"></a>1. Worker lane | [core](worker-lane-core.md), [dispatch](worker-lane-dispatch.md), [boundaries](worker-lane-boundaries.md) |
| <a id="2-merge-lane"></a>2. Merge lane | [core](merge-lane-core.md), [rules](merge-lane-rules.md) |
| <a id="3-attended-queue"></a>3. Attended queue | [setup](attended-queue-setup.md), [prompt](attended-queue-prompt.md) |
| <a id="3b-parked-decision-burn-down-attended-on-demand"></a>3b. Parked-decision burn-down | [overview](parked-decisions-overview.md), [inventory](parked-decisions-inventory.md), [queries](parked-decisions-queries.md), [outcomes](parked-decisions-outcomes.md), [classes](parked-decisions-classes.md), [rate-limit floor](parked-decisions-rate-limit-floor.md), [closing](parked-decisions-closing.md) |
| Known gaps & filled profiles | [known-gaps.md](known-gaps.md), [loop-lane-profile-claude-code-plugins.md](loop-lane-profile-claude-code-plugins.md) |
