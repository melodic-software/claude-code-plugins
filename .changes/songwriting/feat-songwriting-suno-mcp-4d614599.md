---
bump: minor
---

### Added

- **`suno` acts in Suno when Suno's MCP tools are in the session.** Make, generate, create or hear requests make the song in Suno; extend, cover, edit, stems, remaster and library, visibility and remix changes run through the `act` action. A request for a prompt returns the text plus a one-line offer to make the song. The skill spends credits on its own judgment (one Create, judge, repeat only when needed), reports what landed, downloads only when asked, and makes a song public or publishes an album only when the request names it. With no Suno tools, or signed out, it returns the prompt as text plus one line on how to connect or sign in. It learns tool names and parameters from the session at run time and grants no tool permission itself.
- **`suno` hub sections "Generation settings" and "Acting in Suno"**, a `## Next`, and a `## Gotchas` section on the three server-name forms Suno tools can appear under.
- **`setup` reports the Suno server's status** in `check`: present is PASS; signed out or absent is INFO, never FAIL.

### Changed

- **The Suno content is refreshed for the current models.** Volatile Suno facts (versions, limits, plan tiers, slider figures, song-length ranges) are replaced by pointers to the live help-center or pricing section, and help-page disagreements are recorded where they are used.
- **The confidence labels are redefined.** HIGH is a first-party page read live; MEDIUM is two or more independent community sources; LOW-MEDIUM is one. Every community or writer label names the model it was observed on.
- **Genre stacking follows one rule:** one anchor genre plus at most one accent, flagged at three or more.
- **`v55-features.md` is removed;** its surviving guidance moved to the hub (generation settings), `voices.md` (Voices and Custom Models), `style.md` (magic wand and My Taste), `lyrics.md` (multilingual lyrics) and `advanced.md` (Edit Lyrics, Sounds, Speech, Visuals).
- **The drift ledger is reshaped** into an index of community and writer-observed claims, source conflicts by site and probe records, with an "Observed on" column and no row dates.
- **The README, `workflow`, `revise` and the cross-skill routing index** describe making songs in Suno, and `workflow` and `revise` gain a `## Next`.

### Removed

- **Techniques with no source:** the timing cue inside lyrics, middle-tag softening, and unsourced figures (BPM adherence percentages, tag-count effects, slider bands, Voice clip-length and Custom Model counts). Our craft advice that made no claim about Suno's behavior stays, marked as house method.
