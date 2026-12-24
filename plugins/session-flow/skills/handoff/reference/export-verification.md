# Verification record: `/export`

This skill suggests `/export` to the person and never runs it, and gates the suggestion on the
command being available in the person's session. We treat it as an interactive built-in that the
Skill tool cannot invoke and a headless run cannot reach.

- **Probe**: our headless run of `/export <path>` was refused and wrote no file (2026-08-24), and
  the command is not a prompt, so the Skill tool never lists it. Reopen the decision when a release
  gives `/export` a headless form or a format or redaction option, or Claude Code gains a surface
  for sharing a conversation.
- **Pointer**: when deciding whether `/export` can run headless or take a format or redaction
  flag, fetch the `/export` row of
  [Commands § All commands](https://code.claude.com/docs/en/commands#all-commands) live.
