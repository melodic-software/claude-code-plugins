---
description: 'The scaffold repository has i18n/strings.json with 600 keys that name no file; the hotspot ranking itself is narrated, since collision-hotspots.sh needs a GitHub remote.'
tags: ['reduce', 'narration']
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit]
max_turns: 40
timeout_seconds: 900
expected_outcome: 'Checks the ranked file for a second list, finds no list whose entries mostly name tracked paths (a below row), and does not report it as a second list or offer the derive-from-tree comparison; it reports the hotspot ranking as not measured, since the repository has no remote, and edits nothing outside .work/.'
---

/coupling:reduce dry-run repo

The hotspot lens ranked i18n/strings.json first: 600 translation keys, none of which name a file.
