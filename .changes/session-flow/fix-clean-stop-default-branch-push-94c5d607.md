---
bump: minor
---

### Changed

- **`/session-flow:clean-stop` asks once before it pushes, opens a PR, or files an issue, and never pushes the default branch.** It lists every planned outbound write in one question and acts only on what the person approves; under `--unattended` it writes nothing outbound and names each planned write as a dangling item with its command. Unpushed commits on the default branch, or on a shared integration branch the repository protects, become a dangling item with the exact `git push` command, even after a yes to the plan. Local commits and the redaction gate are unchanged. How you reach the skill is unchanged: it stays model-invocable, and the workflow router still invokes it only on the literal `continue auto` token. The new eval case `cs-default-branch-not-pushed` covers the default-branch gate.
