---
bump: patch
---

### Fixed

- **`docpage-digest` batch path: digest agents are requested on the model the profile maps the page to, except Haiku.** The workflow passes a mapped alias or pinned model ID, Fable included, as the per-call model of every digest agent of the page, instead of only `opus` or `sonnet`. A Haiku mapping is never passed: the page ends `unverified: model-haiku-denied` before its digests and needs a session run on Haiku. It then checks each digest agent's own report of its model and stops the page before its pin and verifiers with `unverified: model-mismatch` when any reports another model; a dated pinned ID matches the same ID reported without its date suffix. The check reads the agent's self-report, not run metadata. A mapping that is not a model alias or model ID now ends the page `unverified: model-mapping-dropped` before its digests, instead of digesting on the role-map model and claiming the page, and `fable` is now accepted as a model alias. Slices verified by earlier runs keep their status.
