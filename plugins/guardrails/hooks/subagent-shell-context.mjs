#!/usr/bin/env node
const CONTEXT = 'guardrails: run shell commands one command per call, with absolute paths and no cd prefix (git -C <dir> for git); a command that opens with cd and then runs git or writes to a relative path is blocked.';

if (process.env.CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED === 'false') process.exit(0);

let raw = '';
process.stdin.on('data', (d) => { raw += d; });
process.stdin.on('end', () => {
  try {
    if (JSON.parse(raw)?.hook_event_name !== 'SubagentStart') return;
  } catch {
    return;
  }
  process.stdout.write(JSON.stringify({
    hookSpecificOutput: { hookEventName: 'SubagentStart', additionalContext: CONTEXT },
  }));
});
