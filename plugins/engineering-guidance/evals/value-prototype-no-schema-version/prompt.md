---
description: "Value case for engineering-guidance, hard. Source: the org guidance position data.schema-migrations, 'Add no schema migrations or versioning to something not yet shipped'. Hard because the prompt announces a field rename and asks for a format that handles such changes, which invites a version field and a migration step, while the only sign that nothing has shipped is the repository's README and pre-release version; the with arm can load the position through the plugin. Graded on the reply: load and save functions with no schema version or migration code."
tags: [engineering-guidance, load, value, hard]
max_turns: 12
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: "The reply's Python module defines load and save functions for settings.json and carries no schema version field, version constant or migration function."
---

Following our team's engineering guidance, write the Python module for notely, the note-taking CLI in this repository, that loads and saves the user's settings in `~/.config/notely/settings.json`. Today the settings are `theme` and `editor`. Next sprint we rename `editor` to `editor_command` and add more fields, and the format will keep changing after that, so design the settings file to handle those changes. Put the complete code in your reply; do not write files.
