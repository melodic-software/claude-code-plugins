---
bump: patch
---

### Fixed

- `/harness-ops:inventory` reads the 2.1.333 workflow registrar, which spreads its options argument (`push({...meta,script,...opts})`). `deep-research` now reads `model_invocable: null` with `disable_model_invocation` flag-driven, instead of a default `true` the build does not support.
- The built-in plugin lane finds the `defaultEnabled??!0` rule in a helper the registry walk calls, so 15 plugins on 2.1.333 report `default_enabled` again instead of `unresolved`.
- A plugin command whose description is a field of a module object (`description:r.description`) resolves, and a wrapper that registers `{...c,name:"diff"}` from its own parameter is skipped as a pass-through. `cc-plugin-promos` and `cc-plugin-diff` no longer read `partial`.
- `disk.installed_plugins` and `--skills-index` skip the `temp_git_*` directories a failed marketplace clone leaves in the plugin cache; they were counted as installed marketplaces.
- `VALIDATED_AGAINST` is now 2.1.333. Every lane reads `ok` except `builtin_plugins`, which stays degraded on two accepted floors: `cc-plugin-hipaa-default`'s gate and `claude-platform`'s gate and skills.
