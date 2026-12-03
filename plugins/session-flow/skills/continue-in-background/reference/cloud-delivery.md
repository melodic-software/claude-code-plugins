# continue-in-background: delivery variant --cloud

Same hard gate, completion condition gate, save-point, `/goal` payload, prompt file, failure
fallback and stop, plus one more condition: the user's own words asked for a cloud session.
Whether a cloud session arms a `/goal` from its first prompt has not been probed, so the report
says so and tells the user to confirm `◎ /goal active` when they open the session. A request for background work alone
does not cover it; without that, drop `--cloud` and take the local delivery. Steps 1 to 3
change, because this skill launches a cloud session only from a clean checkout whose branch
matches its remote:

1. **Only pushed work reaches it.** Launch only when `git status --porcelain -uall` lists nothing
   but save-point files (neither the linked-worktree exception nor `worktree.bgIsolation: none` applies), `git fetch --quiet` then
   succeeds, and `git rev-parse HEAD` equals `git rev-parse @{upstream}`; the fetch keeps a stale
   tracking ref from passing the check. No upstream, a failed command, or any other result → no
   launch; fall back as the dirty case does and name commit-and-push as the fix. Upstream can
   also bundle a repo in some cases (Pointer below). This skill does not take that path, so the
   cloud session starts from pushed state; a user who wants a bundle starts `claude --cloud`
   themselves. A
   handoff file in the memory tier never reaches the VM, and the full path's `Read @` names a
   local path, so launch only on the prompt-only path. When the save-point takes the full path,
   forced or by default, do not launch: tell the user to commit and push the handoff or plan,
   then rerun as `--cloud prompt <topic> <purpose naming its repo-relative path>`. This skill
   commits nothing.
2. **Launch** from the project root with the prompt file:
   `claude --cloud "$(cat "<prompt-file>")" && rm -f "<prompt-file>"`, with `--effort "<level>"`
   before the prompt argument when "What the launched session inherits" calls for one. If the CLI
   rejects `--effort` with `--cloud`, relaunch without it and have the report name the level and
   tell the user to send `/effort <level>` in the session. If it refuses `--cloud` because there is
   no terminal, take the local delivery with the same prompt file instead of the failure
   fallback, so the work keeps moving: local steps 3 and 4 then replace cloud step 3, and the
   report adds that the cloud launch was refused and the run went local. Pointer: probe 3 in
   [reference/goal-probe.md](goal-probe.md). A cloud launch carries no settings file, so
   when the `plugin-profiles` plugin is enabled the report says the cloud session
   starts without this session's plugin profile.
3. **Report** the session id and link it prints, plus the return paths: `claude --teleport <id>`
   or `/teleport` to continue it in a terminal (its requirements: Pointer below), which needs the
   same account; `claude -p "<message>" --cloud <id>` to queue a follow-up. Name
   the account the CLI is signed in to now: the session's limits, teleport, follow-ups and plugin
   loading all depend on that account (Pointer below). Say that the user's own setup stays
   behind: user-level settings with their hooks and permission rules, plugins enabled only in user
   settings, MCP servers added at local or user scope, and the user `~/.claude/CLAUDE.md` do not
   apply in the cloud session; the repository's `CLAUDE.md` and, in a session with one
   repository, its `.claude/settings.json` hooks and permission rules do, as do the organization's
   server-managed settings (Pointer below: what the session lacks).

- **Pointer**: <https://code.claude.com/docs/en/claude-code-on-the-web#start-a-cloud-session-from-your-terminal>,
  <https://code.claude.com/docs/en/claude-code-on-the-web#send-local-repositories-without-github>,
  <https://code.claude.com/docs/en/claude-code-on-the-web#manage-context> (`/effort` in a session),
  <https://code.claude.com/docs/en/claude-code-on-the-web#continue-a-cloud-session-in-your-terminal>,
  <https://code.claude.com/docs/en/claude-code-on-the-web#send-follow-ups-from-the-cli>; what the
  session lacks: <https://code.claude.com/docs/en/cloud-environments#what-carries-over-from-your-setup>.
