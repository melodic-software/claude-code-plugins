# Jira publish routing: decision records

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md). Each row is our decision and
the upstream section to read live before acting on it.

| Decision | Pointer |
|---|---|
| The route applies only when the source is a Confluence page, since the skill's workflow starts by fetching one; read its workflow before routing | [spec-to-backlog: core workflow](https://github.com/atlassian/atlassian-mcp-server/blob/b74220d41142fae52b4f680c805b2ab81050991a/skills/spec-to-backlog/SKILL.md#core-workflow), [step 1: fetch Confluence page](https://github.com/atlassian/atlassian-mcp-server/blob/b74220d41142fae52b4f680c805b2ab81050991a/skills/spec-to-backlog/SKILL.md#step-1-fetch-confluence-page) |
| The skill builds its own breakdown and shows it for review, so the Step 3 slices are handed over as the breakdown to keep; read where it presents the breakdown | [step 4: present breakdown to user](https://github.com/atlassian/atlassian-mcp-server/blob/b74220d41142fae52b4f680c805b2ab81050991a/skills/spec-to-backlog/SKILL.md#step-4-present-breakdown-to-user) |
| It creates Jira issues, so it runs only after Step 3's approval; read what it creates | [step 5: create epic first](https://github.com/atlassian/atlassian-mcp-server/blob/b74220d41142fae52b4f680c805b2ab81050991a/skills/spec-to-backlog/SKILL.md#step-5-create-epic-first), [step 6: create child tickets](https://github.com/atlassian/atlassian-mcp-server/blob/b74220d41142fae52b4f680c805b2ab81050991a/skills/spec-to-backlog/SKILL.md#step-6-create-child-tickets) |
| Any other source on a `jira` binding is reported for manual entry, since our `jira` adapter creates no items | [providers: `jira`](../../setup/reference/providers.md#jira) |
| The route is presence-gated and never assumes the plugin is installed or enabled; read how a plugin is installed before suggesting it | [Install and manage plugins: install a plugin](https://code.claude.com/docs/en/discover-plugins#install-a-plugin) |
