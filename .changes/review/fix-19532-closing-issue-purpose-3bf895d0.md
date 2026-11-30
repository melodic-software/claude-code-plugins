---
bump: patch
---

### Fixed

- `/review:code-review` judges each closing-issue criterion by the outcome it exists to secure, and counts it met only on evidence the reviewer read or ran. An author's claim, or a measurement that could not have shown the failure (scores at ceiling, no control, a case left unmeasured, or a defect in what it counts that the PR discloses), leaves the criterion unmet. A result the PR body claims gets the same test.
- `/review:code-review` looks for code, tests and files only inside the checkout under review and reports a file it lacks as unread, instead of searching above the checkout or around its own install directory.
