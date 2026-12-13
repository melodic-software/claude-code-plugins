---
bump: patch
---

### Fixed

- **`setup` offers all five canonical role remaps.** The role-label pass named three roles; it now names `owner-decision` and `session-owned` with their defaults too, and warns for `session-owned` as well as `human-gated`, since `list-frontier --autonomous` keys on both.
- **The label taxonomy shows the binding shape in YAML.** The example was a JSON object without the `tracker` parent key, which the YAML binding reader rejects; it is now block YAML under `tracker:`. The tracker seam calls a malformed binding one that "does not parse" instead of "invalid JSON".
- **The README lists every `track` action** and points the bug report and investigate sections at the work skill's `context/bug-path.md`.
