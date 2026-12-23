# Fixture page for https://code.claude.com/docs/en/mcp#configure-tool-search, https://code.claude.com/docs/en/mcp

- Labeled pointer: turn tool search back on (`ENABLE_TOOL_SEARCH`) only where the user switched it off; it stays off on Azure-hosted Foundry, on Agent Platform models before 4.5 and with `CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS`, and a non-first-party `ANTHROPIC_BASE_URL` needs the page's proxy caveat read first
- Narrower queries to the server; raising the output cap or `maxResultSizeChars` is not a speed remedy
