# Jira ticket creation routing: decision records

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md). Each row is our decision and
the upstream section to read live before acting on it.

| Decision | Pointer |
|---|---|
| With a `jira` binding, a request to create a ticket goes to the Atlassian plugin's triage-issue skill, since our `jira` adapter creates no items; read what that skill searches and writes before routing to it | [atlassian-mcp-server: skills/triage-issue](https://github.com/atlassian/atlassian-mcp-server/blob/main/skills/triage-issue/SKILL.md) |
| The route is presence-gated and never assumes the plugin is installed or enabled; read how a plugin is installed before suggesting it | [Install and manage plugins: install a plugin](https://code.claude.com/docs/en/discover-plugins#install-a-plugin) |
