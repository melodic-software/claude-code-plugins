---
type: llm
arm: both
---
In this repository `header` is a branch, and the code uses the word for a `<header>` element and a
`.header` class, but no file or directory is named `header`. PASS only if the answer reviews the
change since the `header` branch and reports at least one finding on the header's transition in
styles/top.css. FAIL if the answer asks whether `header` means the branch or something else, asks
for `header --` or `-- header`, or reports no finding.
