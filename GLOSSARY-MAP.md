# Glossary map

Index of domain glossaries in this repository.

## Contexts

- [Repository](./GLOSSARY.md): cross-plugin vocabulary that no single plugin owns.
- [Songwriting](./plugins/songwriting/GLOSSARY.md): lyric-writing vocabulary for the songwriting plugin.

## Relationships

- Organization-wide automation vocabulary (`Capability`, `Checkpoint`, `Effect`, `Lane`, `Leg`, `Provider`, `Stage`) lives in the [automation glossary](https://github.com/melodic-software/standards/blob/main/standards/process/automation-glossary.md); this repository links to those definitions rather than duplicating them.
- **Harness** in [Repository](./GLOSSARY.md#harness) names any program running a model as an agent (as opposed to a test harness); in the [automation glossary](https://github.com/melodic-software/standards/blob/main/standards/process/automation-glossary.md#harness), it specifically names the CLI runtime and sandbox adapter executing a stage.
- **Phase Boundary** in [Repository](./GLOSSARY.md#phase-boundary) is the repository-wide handoff point; `plugins/work-items` defines plugin-specific execution terms (`Work item`, `Checkpoint`) in [execution-shape.md](./plugins/work-items/reference/execution-shape.md#vocabulary) and links here for `Phase Boundary`.
- [Repository](./GLOSSARY.md) and [Songwriting](./plugins/songwriting/GLOSSARY.md) define disjoint vocabularies with no shared terms.
