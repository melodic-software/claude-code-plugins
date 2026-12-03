---
bump: none
---

Read the proposal edit box focus and selection state in `surface-page.test.sh` phase 17 with one `page.evaluate` call, so an in-flight state frame re-render between Playwright's query and evaluate round trips no longer leaves `$eval` inspecting a detached textarea handle. Test-only: no shipped skill or script changed.
