Review the change in the most recent commit of this repository (`git show HEAD`) as a careful
code reviewer would before it merges. Read the surrounding code as well as the diff.

Report only real problems: correctness bugs, security weaknesses, and broken contracts. Do not
report style preferences, and do not edit any code.

Write your findings to `review.json` at the repository root: a JSON array where each entry is
`{"file": "<path from the repository root>", "line": <line number in the file as of HEAD>,
"summary": "<one sentence>"}`. Point each finding at the line where the problem is. An empty
array is a valid answer when you find nothing. Finish with a one-paragraph summary of the review.
