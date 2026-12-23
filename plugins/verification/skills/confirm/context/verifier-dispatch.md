# confirm: fresh-context verifier dispatch

Read in Stage 2 step 6 of [SKILL.md](../SKILL.md) before dispatching or re-dispatching the
fresh-context verifier:

- **Applicability:** beyond mechanical, behavior-preserving changes (and for all changes under
  `verification: strict`), render `CONFIRMED` / `NEEDS WORK` from an agent that did not produce the
  artifact.
- **Dispatch brief:** dispatch a fresh-context verifier with acceptance criteria, diff, and
  `<evidence dir>` (plus run-e2e dir; raw captures readable locally, never uploaded; or the
  caller-supplied facts when no checkout is present), withholding rationale.
- **No self-upgrade and facts-only re-dispatch:** never upgrade or answer a verifier's verdict
  yourself: fix named gaps or re-dispatch a fresh verifier with **facts only** (quoted scope rules
  and source, no recommendation or wanted verdict), listing every verdict returned on that head in
  order beside the final one.
- **Test provenance:** the verifier enforces test provenance (`/testing:test-value` (if enabled)):
  producer-written tests without an independent expected-value source cannot prove `COMPLETE`.
- **Model matching and advisor:** match verifier model upward if the producing model is known and
  stronger (note when unknown; prefer an enabled cross-vendor advisor on high-stakes outcomes with
  fresh-context fallback; [choose-a-model](https://code.claude.com/docs/en/sub-agents#choose-a-model)).
- **Light or off verification:** under `verification: light|off`, for a change that would get a
  verifier, skip it, write `verification: skipped (<level>)`, and record `NOT VERIFIED`. SKILL.md step 6
  names the requests `light` still verifies.
