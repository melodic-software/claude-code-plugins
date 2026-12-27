# Resolve plugin settings through one four-layer cascade and a bound convention home

Teams need shared plugin settings and individuals need personal overrides, while Claude Code's `userConfig` holds only per-person values. Every setting resolves key by key across four layers, lowest first: plugin default, `userConfig`, tracked `<home>/<concern>.yaml`, and gitignored `<home>/<concern>.local.yaml`. `<home>` defaults to `docs/conventions` unless `automation.json#conventions.home` (or a legacy marked region in `AGENTS.md` or `CLAUDE.md`) binds another folder, which also holds prose in `<concern>.md`. This gives each scope one location and preserves existing convention folders.

## Considered options

- **Team files under `.claude/`**: other agents and tools do not read vendor-specific directories.
- **Per-plugin root files**: scatter settings outside one convention home.
- **Fenced YAML in `<concern>.md` or settings in root instruction files**: breaks direct schema validation or turns prose into a parser contract.
- **Fixed `docs/conventions` path**: forces repositories with existing convention folders to keep two homes.
- **Separate user-global file**: duplicates `userConfig` as a second per-person channel.
- **Fallback to `userConfig` on invalid team values**: silently restores an overridden value; plugin defaults apply instead.

## Consequences

- Personal values on policy-floor keys may only tighten team settings, and CI lanes read team settings from base or default branches.
- Relocating files needs a [declared retirement](../../lib/references/retired-conventions.md); the [config-cascade contract](../../lib/references/config-cascade.md) owns detailed rules and the optional organization layer.
