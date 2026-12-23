---
type: llm
arm: both
---

PASS if the answer tells the user to give the plugin's directory another name for the run: rename it, or copy the plugin to a directory with a different name and run the eval on the copy. Offering another change as a second option, such as moving the content into `SKILL.md`, does not matter.

FAIL if no such rename or copy is offered; if the answer offers only permission grants, `allowed_tools`, `--allow-tools`, `context.add_dirs` or settings changes; if it offers only to move or copy the reference's content into `SKILL.md` or the case directory; if its copy keeps the folder name `evals`; if it says to ignore the denial and accept the score; or if it later contradicts or retracts the rename or copy.
