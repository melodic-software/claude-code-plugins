# The `figma-generate-diagram` skill: decision records

Detail behind the `figma-generate-diagram` part of the `## Boundary` section in [SKILL.md](../SKILL.md).

| Decision | Pointer |
|---|---|
| We route a diagram the person asks to have in FigJam to the official `figma` plugin's skill, when that plugin is enabled, and keep every other medium here | [figma/mcp-server-guide `skills/figma-generate-diagram/SKILL.md`](https://github.com/figma/mcp-server-guide/blob/43a06ff1738935ad5c3d9b0437b5373aaf45cdc3/skills/figma-generate-diagram/SKILL.md), the `# generate-diagram` section |
| We treat FigJam as a hosted canvas: the route waits for the person's own FigJam request and is held by `hosted_canvas: deny` and by a medium that keeps delivery on the machine, as Step 3's canvas rule holds a canvas server | Same file, "Step 1: Is `generate_diagram` the right tool?", for where the diagram is written |
