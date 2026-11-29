# Fixture page for https://code.claude.com/docs/en/costs#why-usage-climbs-in-a-long-session, https://code.claude.com/docs/en/costs#write-specific-prompts, https://code.claude.com/docs/en/costs#work-efficiently-on-complex-tasks, https://code.claude.com/docs/en/costs#reduce-mcp-server-overhead, https://code.claude.com/docs/en/costs#move-instructions-from-claude-md-to-skills

- Prefer a clear plus a written handoff when continuity is not needed; add compaction instructions when it is
- Name the files, scenario, constraints, an example pattern and what "fixed" looks like
- Plan when the approach is uncertain, the change spans files or the code is unfamiliar; skip it when the diff fits in one sentence
- Disable unused servers in `/mcp`; prefer CLI tools such as `gh` over an MCP server
- Move workflow-specific instructions into skills
