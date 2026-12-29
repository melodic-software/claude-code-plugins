# Hooks

- Mods: before adding `"modules"` to `hooks/hooks.json` or changing a hooks module, load built-in `plugin-authoring` and follow [mod-authoring](../../lib/references/mod-authoring.md) and [ADR 0052](../adr/0052-adopt-claude-code-mods.md).
- A hook or git hook that probes `PATH` for a formatter or linter (outside silent formatter `PostToolUse` rows) states in its missing-tool notice that the skip is for this edit, names environment inheritance, prefers a repo-local install route, appends `PATH probed: ...`, and never widens into nvm/rbenv layout guesses.
- A hook false-positive fix lands with a stay-quiet test that fails before the fix:
  [hook-precision](../../lib/references/hook-precision.md#the-discipline).
- A hook unit, a plugin that ships hooks, never depends on a skill, an agent or any file of
  another plugin. A skill plugin may read what a hook unit records through a documented path,
  and must fall back when that hook unit is off.
