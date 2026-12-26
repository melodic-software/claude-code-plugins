# Glossary

Words that clash between plugins and that no single plugin can settle. See [GLOSSARY-MAP.md](GLOSSARY-MAP.md) for all repository glossaries. Organization automation words, such as lane and stage, are in the [automation glossary](https://github.com/melodic-software/standards/blob/main/standards/process/automation-glossary.md). Songwriting words are in the [songwriting glossary](plugins/songwriting/GLOSSARY.md). Naming rule: split a concept into its core responsibilities and name each piece so the pieces compose. Rename a misleading name before adding a word. If the code disagrees with an entry, the code wins: report it.

## Brief

The agreed statement of what one engineering task must achieve, locked before planning. An agent brief is the specification on a work item, and a worker's brief instructs one run.

## Frontier

The work items ready to take now: open, unblocked and unassigned, never a container or map that groups other items. In an interview, it is the questions that wait for no open decision. The model level of the same name is defined in [model levels](https://github.com/melodic-software/standards/blob/main/components/model-routing/README.md).

## Harness

The program that runs a model as an agent, such as Claude Code or Codex CLI. Code that runs a test, eval or benchmark is a test harness.

## Phase Boundary

The point where one phase of a plan, or one stage of the session workflow, has produced its result and the next has not begun.

## Pool

One GitHub [rate-limit budget](https://docs.github.com/en/rest/rate-limit/rate-limit), such as `core` or `graphql`; GitHub calls it a resource. In the lane limits, a pool is the set of margins for one token or kind of call.

## Slice

The working folder for one topic: its plans and research, or a captured source and the notes on it. A work item cut through every layer is a vertical slice, never a slice.

Also called: memory slice, topic slice
