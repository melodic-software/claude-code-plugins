# Glossary map

Index of domain glossaries in this repository.

## Contexts

- [Repository](./GLOSSARY.md): cross-plugin vocabulary that no single plugin owns.
- [Songwriting](./plugins/songwriting/GLOSSARY.md): lyric-writing vocabulary for the songwriting plugin.

## Relationships

- Organization-wide automation vocabulary (`Capability`, `Checkpoint`, `Effect`, `Harness`, `Lane`, `Leg`, `Provider`, `Stage`) lives in the [automation glossary](https://github.com/melodic-software/standards/blob/main/standards/process/automation-glossary.md); this repository links to those definitions rather than duplicating them.
- **Phase Boundary** in [Repository](./GLOSSARY.md#phase-boundary) is the repository-wide handoff point; `plugins/work-items` defines plugin-specific execution terms (`Work item`, `Checkpoint`) in [execution-shape.md](./plugins/work-items/reference/execution-shape.md#vocabulary) and links here for `Phase Boundary`.
- [Repository](./GLOSSARY.md) and [Songwriting](./plugins/songwriting/GLOSSARY.md) define disjoint vocabularies with no shared terms.
