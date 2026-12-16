# Loop-lane launch prompts

Templates for the three-lane topology and parked-decision burn-down (3b). Load only the spokes
needed for your lane and fill every `{{...}}` variable per
[variables-and-injection.md](variables-and-injection.md).

## Shared automation glossary

Canonical terms:
[Shared automation glossary](https://github.com/melodic-software/standards/blob/main/standards/process/automation-glossary.md).

## Launch effort pins

```bash
claude --model opus --effort high     # worker lane
claude --model opus --effort medium   # merge lane
claude --model opus --effort high     # attended queue
```

## Spokes

### State ownership and variables

[state-ownership.md](state-ownership.md), [variables-and-injection.md](variables-and-injection.md)

### Per-repository profile

[commands](per-repository-profile-commands.md), [classification](per-repository-profile-classification.md), [surfaces](per-repository-profile-surfaces.md), [adopting](adopting-a-repository.md)

### Models and concurrency

[tiers](models-tiers.md), [effort](models-effort.md), [concurrent-workers.md](concurrent-workers.md)

### 1. Worker lane

[worker-lane.md](worker-lane.md) (whole `COPY FROM..COPY TO` block)

### 2. Merge lane

[merge-lane.md](merge-lane.md) (whole `COPY FROM..COPY TO` block)

### 3. Attended queue

[setup](attended-queue-setup.md), [prompt](attended-queue-prompt.md) (whole `COPY FROM..COPY TO` block)

### 3b. Parked-decision burn-down (attended, on demand)

[setup](parked-decisions-setup.md), [prompt](parked-decisions-prompt.md) (whole `COPY FROM..COPY TO` block)

### Known gaps and filled profiles

[known-gaps.md](known-gaps.md), [loop-lane-profile-claude-code-plugins.md](loop-lane-profile-claude-code-plugins.md).
New repo: follow [adopting-a-repository.md](adopting-a-repository.md) and add a sibling `loop-lane-profile-<repo>.md`.
