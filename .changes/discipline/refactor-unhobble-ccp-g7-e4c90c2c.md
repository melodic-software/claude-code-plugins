---
bump: patch
---

### Changed

- **`reuse-or-replace` and `scrutinize-dont-coast`: headings drop the "(mandatory)" suffix.** The misconstrual-guard and fresh-context-pass headings no longer carry emphasis; each section body still states its rule unchanged.
- **Correctors no longer confirm every clean self-audit with a subagent.** The shared method's step 2 now confirms a clean self-audit of depended-on work with a fresh-context subagent only when the self-audit was shallow or the stakes are high (about to merge, ship, or be handed on); otherwise the corrector reports clean. The step-3 fresh-context re-derivation of a suspected own-judgment drift is unchanged. Each corrector that restated the old default, and `sweep-all`'s batched pass, follow the new wording.
