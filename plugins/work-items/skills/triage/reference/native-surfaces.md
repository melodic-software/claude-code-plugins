# Jira ticket creation routing: decision records

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md). Each row is our decision and
the upstream section to read live before acting on it.

| Decision | Pointer |
|---|---|
| With a `jira` binding, a request to create a ticket goes to the Atlassian plugin's triage-issue skill, since our `jira` adapter creates no items; read how it searches for duplicates first | [triage-issue: step 2, search for duplicates](https://github.com/atlassian/atlassian-mcp-server/blob/b74220d41142fae52b4f680c805b2ab81050991a/skills/triage-issue/SKILL.md#step-2-search-for-duplicates) |
| It writes Jira issues, so it runs only when the person asks for a ticket, never from an autonomous lane; read what each of its decisions writes | [triage-issue: step 5, execute user decision](https://github.com/atlassian/atlassian-mcp-server/blob/b74220d41142fae52b4f680c805b2ab81050991a/skills/triage-issue/SKILL.md#step-5-execute-user-decision) |
| The route is presence-gated and never assumes the plugin is installed or enabled; read how a plugin is installed before suggesting it | [Install and manage plugins: install a plugin](https://code.claude.com/docs/en/discover-plugins#install-a-plugin) |
