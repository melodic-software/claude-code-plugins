# Native permission surfaces: decision records

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md). Each row is our decision and
the upstream section to read live before acting on it.

| Decision | Pointer |
|---|---|
| Read-only command allowlist fixes go to the bundled `fewer-permission-prompts` skill rather than into the user-run script; read what it scans and which settings file it writes before offering it | The `/fewer-permission-prompts` row of [commands: all commands](https://code.claude.com/docs/en/commands#all-commands) |
| The hand-off never assumes the skill is present; read the settings that hide a bundled skill or keep the model from starting it | [skills: override skill visibility from settings](https://code.claude.com/docs/en/skills#override-skill-visibility-from-settings) |
| Every other blocked settings edit stays a user-run script; read what the classifier blocks before choosing | [permission modes: what the classifier blocks by default](https://code.claude.com/docs/en/permission-modes#what-the-classifier-blocks-by-default) |
