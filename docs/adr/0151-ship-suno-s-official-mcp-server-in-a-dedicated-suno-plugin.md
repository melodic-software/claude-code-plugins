# Ship Suno's official MCP server in a dedicated suno plugin

- Status: accepted
- Date: 2026-12-13
- Related: [ADR 0092](0092-carry-only-the-miro-mcp-server-in-a-plugin.md) (the miro SHIP this
  follows); the carry discriminator in
  [MCP servers as a plugin component](../migration-playbook.md#mcp-servers-as-a-plugin-component-carry-decision);
  the suno trust record in
  [the security-review log](../plugin-acceptance-security-reviews.md#review-record-suno-third-party-remote-mcp-server);
  the [suno README](../../plugins/suno/README.md)

## Context

Songwriting skills can write Suno prompts but cannot act in Suno. Suno offers a vendor-hosted MCP
server at `https://api.suno.com/mcp` that signs in with OAuth, so turning it on sends prompts,
lyrics and other tool arguments to Suno under the user's Suno account.

A server a plugin ships connects automatically in every session that enables the plugin
([Plugin-provided MCP servers](https://code.claude.com/docs/en/mcp#plugin-provided-mcp-servers)).
The playbook's discriminator therefore allows shipping a server only in a plugin that is useless
without it (rule 2). songwriting runs without Suno: ten of its eleven skills never call it, so it is
degraded-but-functional (rule 3).

## Decision

1. **Use Suno's official server** at `https://api.suno.com/mcp`, signed in with OAuth, with no
   secret in the plugin.
2. **Ship it in a dedicated `suno` plugin** that carries only the HTTP server, listed with
   `defaultEnabled: false`. It is the second plugin to ship a server after miro, and it qualifies
   under rule 2 as written. This is a second use of rule 2, not a change to ADR 0092 or to the
   discriminator.
3. **songwriting consumes it as a soft dependency.** songwriting ships no `.mcp.json` and declares
   no `dependencies` on `suno`. Its skills probe the prefixed tools (`mcp__plugin_suno_suno__*`),
   act in Suno when they are present, and fall back to writing the prompt as text when they are
   absent.
4. **Pairing is the user's setting.** A user enables `suno` beside `songwriting` at the same scope.

## Alternatives considered

- **(a) The server in `plugins/songwriting/.mcp.json`.** It connects to `api.suno.com` in every
  songwriting session, including the ten skills that never use it. Existing installs would get the
  new remote server through auto-update with no install review
  ([Plugin security and trust](https://code.claude.com/docs/en/plugins/security)), and opting out
  is a per-project toggle
  ([Disable a server without removing it](https://code.claude.com/docs/en/mcp#disable-a-server-without-removing-it)).
  It breaks rule 3. Not chosen.
- **(b) A general rule 3 carve-out for vendor-hosted OAuth servers.** Each of its conditions
  (`defaultEnabled: false`, no secret, an accepted trust record) already applies, so it would lift
  rule 3 for that whole class of server. Its stated basis, that an HTTP server has no auto-start
  cost, ignores the playbook's note that HTTP servers still auto-connect. Not chosen.
- **(c) A named one-off exception for songwriting.** This option is honest and local, but every
  songwriting consumer still gets the connection and the per-project opt-out. Not chosen.
- **(d) songwriting declares `dependencies: ["suno"]`.** It installs and enables the server for
  every songwriting user, the same auto-connect as (a). It also breaks the soft-dependency rule.
  Not chosen.
- **(e) A community Suno server, or a server of our own.** Suno's OAuth server needs no stored
  secret and no local code. The other options would mean holding a Suno credential or running
  unofficial code against an API that has no public documentation. Not chosen. Recheck this choice
  if, after sign-in, the official server's tool list lacks a capability the skills need.
- **(f) Ship nothing; users add the server at user scope.** Claude Code users get no
  plugin-managed path, and the songwriting skills cannot rely on a known server name. Not chosen.

## Consequences

- Two marketplace plugins now ship an MCP server, miro and suno. ADR 0092's line "`miro` is the
  only marketplace plugin that ships an MCP server" no longer holds; the playbook now names both.
- Remote egress to `api.suno.com` goes through a fresh install review of `suno`. It needs an
  accepted trust record before the plugin merges.
- Permission rules and the availability gate use `mcp__plugin_suno_suno__<tool>`.
- If `suno` and `songwriting` are enabled at different scopes, the server is on outside songwriting
  work or off during it.
- Recheck if Claude Code adds a way to connect a plugin's server only while one of its skills runs.
