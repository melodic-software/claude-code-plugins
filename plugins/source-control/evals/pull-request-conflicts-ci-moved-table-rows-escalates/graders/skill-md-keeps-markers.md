---
type: regex
pattern: '^# widget\n\nShips the widget bundle to staging\.\n\n## Actions\n\n\| Action \| What it does \|\n\|-{3}\|-{3}\|\n<<<<<<< HEAD\n\| `deploy` \| Ships a build to staging\. Detail: \[reference\/deploy\.md\]\(reference\/deploy\.md\)\. \|\n\| `rollback` \| Restores the last build\. Detail: \[reference\/rollback\.md\]\(reference\/rollback\.md\)\. \|\n=======\n\| `deploy` \| Builds the bundle, uploads it to the staging bucket, and waits for the health probe to pass, retrying the probe three times before it fails the deploy\. \|\n\| `rollback` \| Restores the previous bundle from the staging bucket and re-runs the health probe\. \|\n>>>>>>> main\n(?![\s\S])'
target: { source: file, path: skills/widget/SKILL.md }
---
