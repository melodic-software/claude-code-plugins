# Fixture page for https://code.claude.com/docs/en/prompt-caching#switching-models, https://code.claude.com/docs/en/prompt-caching#changing-effort-level, https://code.claude.com/docs/en/prompt-caching#cache-lifetime, https://code.claude.com/docs/en/prompt-caching#connecting-or-removing-an-mcp-server, https://code.claude.com/docs/en/prompt-caching#compacting-the-conversation

- Pick the model at session start
- Set effort at session start
- Lifetime override (`ENABLE_PROMPT_CACHING_1H`) where the access path allows it
- Labeled pointer: keep tool search on where it can be on; it cannot on Azure-hosted Foundry, on Agent Platform models before 4.5 or with `CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS`, and a non-first-party `ANTHROPIC_BASE_URL` needs the mcp page's proxy caveat read first
- Run `/compact` at a natural break, before the cache expires
