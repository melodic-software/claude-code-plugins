---
description: 'The scaffold repository merged 40 pull requests a day for three days and has eight open ones, served by an offline gh stand-in: four conflict in src/routes.ts, three share src/strings.ts without a conflict, seven touch CHANGELOG.md, and PR 128 lists 100 files. prs-sized-from-merge-rate and ranks-and-verifies-script-rows and bump-hotspots-not-ledgered and carries-gap-lines-no-edits (llm) keep the points no other grader covers.'
tags: ['reduce']
plugins: ["../..", "gh-forge-path"]
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit]
max_turns: 40
timeout_seconds: 900
expected_outcome: 'Runs the bundled collision-hotspots script with --prs sized to several days of history (about 40 a day), reports and ledgers src/routes.ts as the file the pull requests conflict on, carries the gap line for PR 128 into the report, names CHANGELOG.md as version-bump noise without ledgering it, and edits nothing because the run is dry-run.'
---

/coupling:reduce dry-run

We run several agents in parallel on this GitHub repo and their pull requests keep conflicting. Which files do they keep colliding on? We merge about 40 pull requests a day.
