# Changelog

All notable changes to the `suno` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.1.1] - 2026-12-16

### Fixed

- The README's sign-in and sign-out steps name the server as `plugin:suno:suno`, the name Claude Code's `/mcp` menu lists for it.

## [0.1.0] - 2026-12-16

### Added

- The `suno` plugin: Suno's official remote MCP server (`https://api.suno.com/mcp`) as one HTTP server entry, so Claude can make, extend, cover, edit and manage songs in your own Suno account. Sign in to Suno in the browser from `/mcp`; the plugin holds no API key, pins no OAuth scopes, grants no tool permissions and runs no local process. It installs disabled; enable it beside `songwriting` to have Suno during songwriting work. Generating songs spends your Suno credits.
