# playbooks: settings

The playbooks plugin's settings. Each key has two layers above its default:

1. the plugin's user config option of the same name (set per user, in `/plugin` or
   `pluginConfigs`);
2. the same key in the repository's `<home>/playbooks.yaml` (resolve `<home>` via
   `bash "${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-home.sh" --root "<git root>"`, fallback
   `docs/conventions/playbooks.yaml`), which wins when set. Its
   schema is [`schemas/playbooks.schema.json`](../schemas/playbooks.schema.json).

No `~/.claude` file, `.claude/` file or personal override sets these keys. The reading skill resolves
each key in its own text, with no reader script, and reports one line naming the value and the
layer that supplied it.

**Root rule.** The repository file is read only when the working directory is inside a git working
tree whose root is neither `$HOME` nor an ancestor of it. Otherwise the repository layer is skipped
and the report says so.

**Unset and invalid values.** A literal, unexpanded `${user_config.<key>}` means the user config
layer is unset. A user config value equal to the default is reported as the default, since the two
cannot be told apart. A value outside the key's list, in either layer, is named with its layer and
resolves the default.

| Key | Values | Default | Reader | Level rule |
|---|---|---|---|---|
| `described_problem` | `report`, `fix` | `report` | `/playbooks:fable-5`: the Communication section of its skill body and the "Assessment is a deliverable" section of `context/communication.md` | repository file over user config over default |

`described_problem` decides what happens when the user describes a problem without asking for a
change. `report` assesses, reports and offers the fix. `fix` makes the change and presents the
result. Under either value, a question or thinking out loud gets an assessment only, and a
destructive or outward-visible step waits for the user's consent.

`verification` takes the other path: it has no user config option, and `lib/read-verification.sh`
reads it from the committed copy of `<home>/playbooks.yaml` (fallback `docs/conventions/playbooks.yaml`) on the default branch only.

| Key | Values | Default | Reader | Level rule |
|---|---|---|---|---|
| `verification`, `verification_skills.<skill>` | `off`, `light`, `standard`, `strict` | `light` | `/playbooks:fable-5`: the fresh-context verifier gate (orchestration chapter, "Fresh-context verification"); `light` and `off` skip it, `strict` drops its mechanical-batch exemption | the repository file at the default branch, a skill entry over the plugin value; unlike the invalid-value rule above, an invalid value at either key, a list or map, a key set twice, or a file that does not parse resolves `standard` (the floor for an invalid or unparsable value), not the default or the plugin value ([verification level](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/verification-level.md#resolution)) |
