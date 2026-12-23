---
bump: patch
---

### Removed

- `/source-control:babysit-prs` no longer admits a Dependabot fix commit that moves an `allowScripts` approval of the Claude Code npm package. A fix that changes `allowScripts` is refused, as for any other package.
