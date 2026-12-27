# Security Policy

This marketplace distributes plugins, and a plugin's skills, hooks, and agents run code on a
consumer's machine and can wire Claude Code to external systems. Security reports about a published
plugin, the marketplace catalog, or this repository's own tooling are all in scope.

## Reporting a Vulnerability

Follow the organization-wide disclosure process in
[melodic-software/.github `SECURITY.md`](https://github.com/melodic-software/.github/blob/main/SECURITY.md)
(do **not** report security vulnerabilities through public GitHub issues, discussions, or pull
requests).

When filing a report for this repository, please include the affected plugin and version (from its
`plugin.json`), the impact, and reproduction steps. If the report concerns a plugin that executes
code (a hook) or connects to a remote MCP server, note the specific command, endpoint, or data flow
involved.

## Supported Versions

Fixes are applied to the latest released version of each plugin on the default branch; consumers receive them by
updating the marketplace (a plugin delivers a change only on a `version` bump in its `plugin.json`). Older plugin
versions are not maintained.
