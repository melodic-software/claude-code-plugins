---
bump: patch
---

### Fixed

- **`confirm` no longer names bundled toolchain defaults.** The ecosystem filter line listed bundled `dotnet`/`python`/`typescript`/`bash`/`powershell`/`markdown`/`go` defaults the `toolchain` plugin no longer ships. It now says an id must be recorded in `docs/conventions/ecosystems/`, stated in the repository's instructions or implied by its build files.
- **`confirm`'s recheck note reads as a trigger.** The model-release note in Stage 2 step 7 now reads "recheck trigger: a Claude model release after Fable 5.2, Opus 5.5, Sonnet 5.5 and Haiku 5.5", instead of a line that read as already due.
- **`confirm`'s context files point at the current verdict-record step.** `outcome.md`, `fix.md` and `refactor.md` cited a "Record the verdict for the head it judged" section that `confirm`'s SKILL.md does not have; they now cite Stage 2 step 7, "Record verdict".
