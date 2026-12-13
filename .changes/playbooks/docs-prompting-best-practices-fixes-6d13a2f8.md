---
bump: patch
---

### Changed

- **`skill-authoring`: each multi-line example sits apart from the instructions**, in its own fenced block or `<example>` tags.
- **`fable-5` orchestration: each block pasted into a spec goes in its own descriptive tag**, with the spec's parts outside them, so the worker can tell instructions from material.
- **Opus 5 model adaptation: the playbook's adversarial self-review floor still applies**, since it is concrete test actions rather than a carried-over self-check line.
- **Prompt caching: request assembly ends the request on a user turn**, with a pointer to migrating away from prefilled responses.
