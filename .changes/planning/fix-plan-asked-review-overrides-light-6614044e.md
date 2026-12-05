---
bump: patch
---

### Fixed

- run the plan reviewer when the user asks for it, whatever the verification level

  Under the default verification level light, /planning:plan skipped the
  reviewer even when the user asked in so many words for a stress-test, so
  plan-reviewer-flags-spread-fact scored 0.55 with the plugin against 1.00
  without. An explicit request for a plan review or stress-test is now the
  reviewer rule's first row; light still skips an unasked one. Review mode
  now reads DEVIATIONS.md with the Read tool, and names-spread-fact no
  longer matches "retention" inside a path.
