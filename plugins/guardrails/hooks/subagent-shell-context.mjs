#!/usr/bin/env node
if (process.env.CLAUDE_PLUGIN_OPTION_SUBAGENT_START_ENABLED === "false") {
  process.exit(0);
}
const CD_PREFIX_ENABLED = process.env.CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED === "true";

const CLAUSES = [
  CD_PREFIX_ENABLED
    ? "run shell commands one command per call, with literal absolute paths and no cd prefix (git -C <dir> for git); a command that opens with cd and then runs git or writes to a relative path is blocked"
    : "run shell commands one command per call, with literal absolute paths (git -C <dir> for git)",
  "in a command that runs git, write each path in full rather than a $VAR or $(...) expansion",
  "send a command that discards or overwrites work only after the call it depends on succeeded, never in the same parallel batch",
  "wait on a condition with run_in_background or Monitor, never a foreground until loop",
];

const CONTEXT = `guardrails: ${CLAUSES.join("; ")}.`;

process.stdin.resume();
process.stdin.on("end", () => {
  process.stdout.write(
    JSON.stringify({
      hookSpecificOutput: { hookEventName: "SubagentStart", additionalContext: CONTEXT },
    }),
  );
});
