# implement-dispatch: agent teams

**Agent teams.** A phase whose routing row's surface is an agent team runs as one only when agent teams are enabled for this session. Otherwise its rows go out as sub-agent workers one at a time, never in a wave, because the plan routed them to a team for messaging that parallel sub-agents cannot do: each later row's brief carries the earlier rows' returns, and the run summary records the fallback. A phase not routed to a team never runs as one, so a sub-agent row is dispatched without a `name`: with teams enabled, a named call can launch a teammate.

- **Pointer**: whether teams are enabled, and the interactive-session requirement, see <https://code.claude.com/docs/en/agent-teams#enable-agent-teams>; the naming rule, see <https://code.claude.com/docs/en/sub-agents#subagent-names>.
