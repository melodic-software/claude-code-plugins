# Jira publish routing: decision records

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md). Each row is our decision and
the upstream section to read live before acting on it.

| Decision | Pointer |
|---|---|
| With a `jira` binding, the approved breakdown is published by the Atlassian plugin's spec-to-backlog skill, since our `jira` adapter creates no items; read what that skill reads and creates before handing it a breakdown | [atlassian-mcp-server: skills/spec-to-backlog](https://github.com/atlassian/atlassian-mcp-server/blob/main/skills/spec-to-backlog/SKILL.md) |
| The route is presence-gated and never assumes the plugin is installed or enabled; read how a plugin is installed before suggesting it | [Install and manage plugins: install a plugin](https://code.claude.com/docs/en/discover-plugins#install-a-plugin) |
