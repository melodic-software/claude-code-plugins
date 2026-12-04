#!/usr/bin/env node
const CONTEXT = 'guardrails: run shell commands one command per call, with absolute paths and no cd prefix (git -C <dir> for git); a command that opens with cd and then runs git or writes to a relative path is blocked.';

if ((process.env.CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED || 'true') !== 'true') process.exit(0);

process.stdin.resume();
process.stdin.on('end', () => {
  process.stdout.write(JSON.stringify({
    hookSpecificOutput: { hookEventName: 'SubagentStart', additionalContext: CONTEXT },
  }));
});
