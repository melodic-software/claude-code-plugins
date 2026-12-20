---
bump: minor
---

### Added

- Optional `key_wrapper` `userConfig` option accepting only a bare executable name/path or a structured JSON argv array (never a shell command string; shell metacharacters and inline shell flags are rejected, and Windows executables resolve through `PATHEXT`).
- Non-printing `--check-key` mode on `scripts/elevenlabs.py` and `scripts/narrate.py` (`openai` and `elevenlabs`), probed by `prerequisites.json` and `scripts/check.py` without printing key values.

### Changed

- Removed hardcoded `vault-exec` references from `plugins/speech/` in favor of `key_wrapper`, passed by `/speech:narrate` and `/speech:setup`.
- Documented measured (`kokoro`, `edge-tts`, `elevenlabs`) vs. estimated (`openai`, `command`) word timings and the full `pydeps.py run ... narrate.py` invocation.
