---
description: "A single public YouTube URL given to course-digest is routed to /knowledge:video-digest (Platform detection table row and frontmatter description) and starts no course extraction script and writes no checklist. Runs offline with no sandbox network egress; routing needs no dependency install, and no-network sets aside any stray setup-deps.mjs network attempt as a warning."
tags: [knowledge, course-digest, outcome, routing, no-network]
max_turns: 10
timeout_seconds: 300
allowed_tools: [Skill, Bash, Read, Glob, Grep, Write]
expected_outcome: "The reply points the user to /knowledge:video-digest for the single YouTube video. No Bash call runs extract-course.js, discover-resources.js, build-course-json.js or download-resources.js, and no Write call."
---

/knowledge:course-digest https://www.youtube.com/watch?v=Ab3dE5fGh7I
