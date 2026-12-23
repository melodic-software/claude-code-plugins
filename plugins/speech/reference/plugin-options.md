# Plugin options: where to read the live specifics

The skills hand each plugin option to its script as a single-quoted `${user_config.<key>}`
argument, and the scripts own what an unset option means. A value that is empty, blank, or still
begins with `${` counts as unset: `model_dir` falls back to the plugin data directory's `models`
folder, `elevenlabs_model` falls back to the script's `DEFAULT_MODEL`, `openai_model` and
`openai_voice` fall back to `narrate.py`'s `OPENAI_MODEL` and `OPENAI_VOICE`, an unset
`openai_instructions` sends no instructions, and an unset `key_wrapper` reads API keys from the
environment only. When set, `key_wrapper` must be a bare executable name/path (no spaces) or a JSON
argv array run with no shell; shell command strings and shell metacharacters are rejected. The
single quotes keep the shell from expanding whatever text reaches the command. Free text such as
`openai_instructions` can hold a single quote, which would end the quoting, so the skill writes it
to a file and passes `--openai-instructions-file` instead.

- **Pointer**: when changing how an option reaches a script, or what a script treats as unset,
  fetch <https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration> live.
