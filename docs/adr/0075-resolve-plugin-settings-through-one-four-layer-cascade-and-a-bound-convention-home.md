# Resolve plugin settings through one four-layer cascade and a bound convention home

Teams need shared plugin settings and individuals need personal overrides, while `userConfig` holds only per-person values. Every setting resolves key by key across four layers, lowest first: plugin default, `userConfig`, tracked `<home>/<concern>.yaml`, and gitignored `<home>/<concern>.local.yaml`. `<home>` defaults to `docs/conventions` unless `automation.json#conventions.home` (or a legacy marked region in `AGENTS.md`/`CLAUDE.md`) binds another folder, which also holds `<concern>.md` prose.

## Considered options

- **Team files under `.claude/`:** vendor-specific directories hidden from other agents and tools.
- **Per-plugin root files:** scatter settings outside one convention home.
- **Fenced YAML in `<concern>.md` or root instruction files:** breaks schema validation or turns prose into a parser contract.
- **Fixed `docs/conventions` path:** forces repositories with existing convention folders to keep two homes.
- **Separate user-global file:** duplicates `userConfig`.
- **Fallback to `userConfig` on invalid team values:** silently restores an overridden value instead of applying plugin defaults.

## Consequences

- Personal values on policy-floor keys may only tighten team settings, and CI lanes read team settings from base or default branches.
- Relocations require a [declared retirement](../../lib/references/retired-conventions.md); [config-cascade.md](../../lib/references/config-cascade.md) owns detailed rules.

## Confirmation

Verified by [`config-cascade.test.mjs`](../../lib/config-cascade.test.mjs) and [`check-convention-yaml.sh`](../../scripts/check-convention-yaml.sh).
