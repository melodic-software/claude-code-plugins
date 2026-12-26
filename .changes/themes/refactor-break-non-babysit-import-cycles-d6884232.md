---
bump: patch
---

### Changed

- Move `Look` and `Stop` types into `hooks/bedroom/scene/lib.ts` (re-exported from `sky.ts`) to remove the circular type import between `lib.ts` and `sky.ts`.
