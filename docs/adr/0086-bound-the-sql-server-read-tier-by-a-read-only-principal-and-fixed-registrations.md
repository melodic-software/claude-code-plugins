# Bound the SQL Server read tier by a read-only principal and fixed registrations

Agents need to query shared SQL Server databases without changing data or widening their reach. By default the guarantee is a database login with read grants only, because the engine enforces grants whatever SQL arrives. A person registers the server with a fixed environment list, and only narrowing config changes apply while it runs. Writes need an opt-in at registration, by default a separate login, and a flag that makes Claude Code ask a person on every call, which only a registration with all-local write environments may drop.

## Considered options

- **A statement parser or rolled-back transaction as the guarantee**: a server relying on them had [three read-only bypasses fixed in 2026](https://github.com/melodic-software/claude-code-plugins/issues/5940). Our own check is only a heuristic.
- **Permission rules as the write gate**: they match a tool's name, not the statement it carries.
- **Switching to any configured environment at runtime**: the agent could widen its reach.
- **Tools that appear with a profile or the write opt-in**: the [MCP specification](https://modelcontextprotocol.io/specification/2026-07-28/server/tools#capabilities) forbids a list that varies per connection or after a call, and hidden tools can stay callable by name, so `write` refuses instead.
- **One environment per registration**: dropped because the server this plugin replaces switches environments within a session.
- **Team config in the repository, as [other plugins](0075-resolve-plugin-settings-through-one-four-layer-cascade-and-a-bound-convention-home.md) read it**: the agent can write that file.
- **A server entry shipped in the plugin**: fixed tool names, and per-environment entries would publish an organization's names.
- **.NET with the ScriptDom parser**: a second runtime for a better heuristic. Reconsider if Kerberos is needed.
- **`node-mssql`**: its pool hands an open transaction to the next caller. Our pool keeps the rollback before each call and the discarding of unclean connections together.

## Consequences

- Two read modes opt out of the guarantee. Under `filtered-admin` only the statement check limits a login that can change data, and a local environment can turn it off, leaving no read control. Under `impersonated-reader` the server, not the login, holds reads to a lesser user's grants.
