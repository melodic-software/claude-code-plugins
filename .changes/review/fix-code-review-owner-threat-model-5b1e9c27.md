---
bump: patch
---

### Fixed

- `/review:code-review` applies the owner's throughput-phase threat model, as `/review:security-review` does: weakening, narrowing or removing a path hold (a floor row, a hold-path entry, or the check that decides which paths take one), a trust-path hold, a person-approval hold, a bot-author hold or a pin or repin ceremony is no finding and sets no `hold`, even where a wrapper prompt rates a narrowed hold CRITICAL; the review names it in one summary line. A hold on untrusted provenance or an untrusted spec is still judged, and so is a hold on a path that guards a token, a secret, the lane trigger or the kill switch (the trusted paths, the trigger, kill-switch, lane-token and resolve-config actions, `CODEOWNERS` and `.gitmodules`); pull request text never widens the exemption.
