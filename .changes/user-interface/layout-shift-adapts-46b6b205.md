---
bump: minor
---

### Added

- The web layout-stability rules now fix a shift once at its cause, in the shared component or style rather than per page, and never count hiding, fading or delaying content as a fix. They size a text skeleton to its line height rather than its font size, and keep the last results on screen while a new filter, sort or page loads. A border stays in every state, transparent until hover, focus or selection colors it, and the reader keeps their place when items are inserted above them. `/user-interface:audit` reports a list that empties on every filter change, a border added only on interaction, and items inserted above that move the reader as Important ([#21112](https://github.com/melodic-software/claude-code-plugins/issues/21112)).
