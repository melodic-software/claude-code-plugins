---
bump: minor
---

### Changed

- babysit-prs' merge policy reads a lane pull request's linked-issue hold from the issue's Work status field when the repository maps `models.issue-status`: a hold label that model maps, such as `needs-human` on the issue, no longer holds the pull request, while labels outside the model, such as `attended`, still do.
