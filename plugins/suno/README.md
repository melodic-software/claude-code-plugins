# suno

A Claude Code plugin that connects Suno's official remote MCP server, so Claude can make, extend,
cover, edit and manage songs in your own Suno account. The plugin is only that one server entry:
it ships no skills, hooks or scripts, and no local process runs.

| Server | Transport | URL | Run by |
|---|---|---|---|
| `suno` | Streamable HTTP | `https://api.suno.com/mcp` | Suno |

Suno documents the server and what it can do on its own pages: [Suno MCP](https://suno.com/mcp)
and the [Suno help center](https://help.suno.com). Which tools it offers is read from the server
when you connect, so this README does not list them.

## Install and enable

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install suno@melodic-software
```

The plugin **installs disabled** (`defaultEnabled: false`). While it is enabled, Claude Code
connects the server at the start of every session, used or not, so turn it on only where you
want Suno: `claude plugin enable suno@melodic-software`, the `/plugin` interface, or an
`enabledPlugins` entry in the settings scope you choose. For how plugin servers start, see
[MCP: Plugin-provided MCP servers](https://code.claude.com/docs/en/mcp#plugin-provided-mcp-servers).

## Sign in

The server uses OAuth. There is no API key and nothing to configure in the plugin. After you
enable it, run `/mcp`, pick `plugin:suno:suno`, and sign in to your Suno account in the
browser. Until you sign in, the server shows as needing authentication and its tools are
unavailable. To sign out, use **Clear authentication** for `plugin:suno:suno` in `/mcp`. Claude
Code's sign-in, token storage and sign-out behavior: [MCP: Authenticate with remote MCP servers](https://code.claude.com/docs/en/mcp#authenticate-with-remote-mcp-servers).

The plugin does not pin OAuth scopes, so the Suno server decides which scopes to request. To cap
them yourself, add your own user-scope `suno` server at the same URL with `oauth.scopes`; see
[MCP: Restrict OAuth scopes](https://code.claude.com/docs/en/mcp#restrict-oauth-scopes) and
[MCP: Scope hierarchy and precedence](https://code.claude.com/docs/en/mcp#scope-hierarchy-and-precedence)
for which entry then loads. Sign in to the entry that loads under the name `/mcp` lists for it.

## Credits, visibility and permissions

Making songs spends your Suno credits, and Suno says the server can also manage song settings,
visibility and your plan and credits. The plugin grants no tool permissions: every call goes through your own permission settings.
To allow, ask for or deny Suno tools, write rules in your settings against the plugin tool names,
`mcp__plugin_suno_suno__<tool>`
([Permissions: MCP](https://code.claude.com/docs/en/permissions)).

## Data

Everything Claude sends to a Suno tool (style text, lyrics, titles, uploaded audio, MIDI or
images) goes to Suno, under your Suno account and Suno's
[Terms of Service](https://suno.com/terms) and [Privacy Notice](https://suno.com/privacy). Tool
results, including other creators' songs and profiles, are third-party content. The trust review
for this plugin is in the
[plugin-acceptance security review log](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/plugin-acceptance-security-reviews.md).

## With the songwriting plugin

The `songwriting` plugin's `suno` skill uses any connected Suno server when one is present and
writes paste-ready text when none is. It does not depend on this plugin. To have Suno available
during songwriting work, enable `suno` in the same settings scope as `songwriting`.

If you also connect Suno another way, such as the claude.ai Suno connector or a `suno` server you
added yourself at the same URL, Claude Code loads one of them; which one wins is in
[MCP: Scope hierarchy and precedence](https://code.claude.com/docs/en/mcp#scope-hierarchy-and-precedence).
