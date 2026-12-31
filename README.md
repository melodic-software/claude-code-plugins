# Melodic Software Claude Code plugins (Retired)

> **Retired as of 2026-12-30.** This repository is archived and read-only. New
> installations and updates are no longer supported.

## Why this repository was retired

This marketplace served a single agent tool, whereas shared engineering work in
this organization needs to work across agent tools and harnesses. Skills, hooks,
and plugins have given way to tool-agnostic reusable workflows, standalone CLI
tools, shared standards, and portable prompts.

## What replaces it

- Reusable CI and automation workflows:
  [melodic-software/ci-workflows](https://github.com/melodic-software/ci-workflows)
- Standalone tools and MCP servers:
  [melodic-software/tools](https://github.com/melodic-software/tools)
- Shared engineering standards, conventions, and schemas:
  [melodic-software/standards](https://github.com/melodic-software/standards)
- Tool-agnostic operating prompts:
  [melodic-software/agent-prompts](https://github.com/melodic-software/agent-prompts)

## Use this marketplace

New installations and updates are no longer supported, and the `dist` branch is
removed as part of archiving. Existing local installs remain in your local
plugin cache and continue to load offline. `.claude-plugin/marketplace.json` is
left intact so existing installs are not forcibly uninstalled or flagged as
missing.

To remove this marketplace and uninstall its plugins from Claude Code, run:

```shell
claude plugin marketplace remove melodic-software
```

## Archive reference

Historical documentation remains readable in this archive, including the
[Glossary](GLOSSARY-MAP.md) and [Plugin catalog](docs/catalog.md).

## License

[MIT](LICENSE).
