# Agent hook fixtures

`agent-pretooluse.json` is a real PreToolUse event for the `Agent` tool, captured on 2026-12-08 from
Claude Code 2.1.340. A scratch plugin passed with `--plugin-dir` registered one PreToolUse hook on
`Agent` whose command was `cat > <capture file>`, and this headless session, capped at four turns, spawned one subagent:

```shell
claude -p --plugin-dir <scratch plugin> --model haiku "Use the Agent tool exactly once, with subagent_type Explore and the prompt 'Find all API endpoints', then reply with one word: done."
```

`session_id`, `prompt_id`, `tool_use_id`, `cwd` and `transcript_path` were replaced with neutral
placeholders; nothing else changed. `derive.mjs` builds the test cases from it by changing only
`tool_input.prompt` or `tool_name`.
