---
bump: patch
---

### Changed

- Raise the 1M-window `light_max_tokens` ceiling in `hooks/zone-defaults.ts` from `128_000` to `300_000` tokens, a declared judgment: 128K is 12.8% of a 1M window, so sessions read `moderate` far below the 500K `heavy` edge. `reference/reader-contract.md` records the reason and its worked example uses the new edges.
