---
bump: minor
---

### Changed

- The `necessary` posture of `/code-tidying:remove-comments` keeps a comment on an outside constraint only when it cites its source: the link or RFC section, with a few words that name the subject. A comment that states the constraint with no source is deleted and listed as an uncited outside constraint; one that links the source and restates it is cut to the citation.
- A doc comment is exempt, in every posture, only as a public API contract with callers outside the repository. An exported name alone is not enough; the keep list says how to tell when it is unclear.
- `necessary` keeps a script's exit-code list only when a caller branches on the codes or a tool prints the header.
- `necessary` and `none` delete a comment paired with a regression test, because the test holds the rule. `explanatory` still keeps it.
- A deleted constraint with no test, type or lint check that holds it is a reshape flag that names the check to add.
- The comment lint's message asks for a name, a type or a test, or the cited source, in place of the commit message. What the lint blocks is unchanged.
- When an outside party documents nothing, a comment may cite a record of your own measurement.
- The shipped keep list credits its source: Lauren Tan's Comment Sicko and no-comments (pstack, MIT).
