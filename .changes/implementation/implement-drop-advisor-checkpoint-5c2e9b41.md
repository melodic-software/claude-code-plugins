---
bump: major
---

### Removed

- **Breaking:** `/implementation:implement` Step 5 no longer runs the rubber-duck `advisor` checkpoint for HIGH or CRITICAL changes. A repository that set `verification: standard` or `strict`, or `verification_skills.implement`, in `docs/conventions/implementation.yaml` to keep that checkpoint now gets no checkpoint from that setting; the fresh-context phase verifier and the pre-PR review are the independent checks. The `verification` level now governs only the phase-boundary verifier in this skill, and the `implement-light-skips-advisor-checkpoint` eval case is removed with the rule it tested.
