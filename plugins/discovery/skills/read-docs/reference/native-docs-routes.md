# The `claude-platform` built-in plugin and the `claude-code-guide` agent: verification record

Detail behind the second `## Boundary` section in [SKILL.md](../SKILL.md). Each row records our
decision, the pointer to read live, and the event that makes it worth deriving again.

| Decision | Pointer | Recheck when |
|---|---|---|
| We route a platform.claude.com page to the `claude-platform` tools when they resolve in this session, and keep this skill for raw-byte verification and marked silences | No upstream page found for it (search of code.claude.com, 2026-12-02). Our basis is a read of the installed 2.1.333 binary, where it registers as a gated built-in plugin with an MCP server whose description names searching and reading the platform.claude.com docs; that read left its skills unresolved, so its component list is a floor | A release renames or removes it, an extraction resolves its skills, or a docs page starts describing it |
| We route plain "how do I" Claude Code Q&A with no citation need to the `claude-code-guide` agent when it resolves in this session, and keep this skill for verified, cited reads | [Sub-agents: built-in subagents](https://code.claude.com/docs/en/sub-agents#built-in-subagents) | That section renames or removes the agent or changes what it answers |
