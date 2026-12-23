---
bump: minor
---

### Added

- A glossary, `glossary.md`, of the six words the plugin uses in a sense of its own: box, greedy spot, power position, recolor, refrain and voiceprint. The response filter points to it.

### Changed

- "Greedy spot" now means a stressed syllable in an unstressed position only, against a melody as well as against a model lyric. This reverses the 0.8.4 decision that a mismatch in either direction against a melody is a greedy spot: Pat Pattison's [Language and Songwriting](https://www.patpattison.com/language-and-songwriting) uses the word for that one fault. An unstressed syllable on a strong beat is still checked, as the reverse fault.
- `revise audit`: the hot-spot boxes also cover the start and end of each phrase, and the trigger position is only the line before a chorus or refrain.
- Lists of section types name "a verse's refrain" apart from the sections, and the pre-lock-form checklist asks whether the chorus or refrain recolors while its words stay the same.
