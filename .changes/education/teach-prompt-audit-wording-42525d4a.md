---
bump: patch
---

### Changed

- `/education:teach` still reads the `workspace-root` pointer file with the Read tool in a call of its own, but now gives the current reason (a chained call can be denied by a sandbox or permission rule, which loses the read) instead of citing an eval incident.
- `/education:teach` HTML lessons now list a cream or off-white background among the default styles to leave out, alongside italic accent words, "01 / 02 / 03" labels, monospace labels, and pill-shaped buttons.
