# The Firecrawl MCP tools or this skill's CLI

Both reach the same Firecrawl API. The CLI is the default for every call.

## Use this skill's CLI by default

- every job: one page, one search, a crawl, a map of a site, or a batch of scrapes;
- one result is likely to pass Claude Code's inline MCP output limit: read
  [MCP output limits and warnings](https://code.claude.com/docs/en/mcp#mcp-output-limits-and-warnings)
  for the current limit;
- the output should be kept on disk, read in parts, or compared across runs.

The CLI writes to the `-o` path ("Core pattern" in [SKILL.md](../SKILL.md)), so only the parts that
are read enter the conversation. It runs only when called.

## The MCP tools (`mcp__firecrawl__*`) are optional

- When the session already has the Firecrawl MCP server connected, a call for one page or one
  search read in full may use the MCP tools.
- When the session has the MCP server and no CLI, use the MCP tools. For a job whose output should
  stay on disk, name the CLI install line from the status line in [SKILL.md](../SKILL.md).

## Running both

This plugin ships neither the MCP server nor the CLI. A registered MCP server starts in every
session, used or not, and stays running for the whole session, so each concurrent session pays its
idle memory. The CLI covers every call above, so a user who runs many sessions at once can drop the
MCP registration; see
[Reduce MCP server overhead](https://code.claude.com/docs/en/costs#reduce-mcp-server-overhead).
Firecrawl's own position on running both is in
[Firecrawl skills for Claude Code](https://www.firecrawl.dev/blog/firecrawl-skills-claude-code-16-powers).
If the two conflict in a session, report it with the call that failed.

## Sources

- Firecrawl's guidance for Claude Code:
  [Claude Code integration](https://firecrawl.dev/integrations/claude-code).
- Anthropic's advice on CLI tools and MCP servers:
  [Reduce MCP server overhead](https://code.claude.com/docs/en/costs#reduce-mcp-server-overhead).
- A measured comparison of the two interfaces on long tasks:
  [MCP vs. CLI](https://labs.scale.com/blog/mcp-vs-cli).
