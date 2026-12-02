# The `figma-generate-diagram` skill: decision records

Detail behind the `figma-generate-diagram` part of the `## Boundary` section in [SKILL.md](../SKILL.md).

| Decision | Pointer |
|---|---|
| We route a diagram the person asks to have in FigJam to the official `figma` plugin's skill, when that plugin is enabled, and keep every other medium here | [figma/mcp-server-guide `skills/figma-generate-diagram/SKILL.md`](https://github.com/figma/mcp-server-guide/blob/43a06ff1738935ad5c3d9b0437b5373aaf45cdc3/skills/figma-generate-diagram/SKILL.md), the `# generate-diagram` section |
| We route only on the person's own FigJam request, never as a default, because the skill writes a FigJam file in the person's Figma account | Same file, "Step 1: Is `generate_diagram` the right tool?" |
