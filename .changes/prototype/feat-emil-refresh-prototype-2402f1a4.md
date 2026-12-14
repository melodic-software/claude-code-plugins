---
bump: minor
---

### Added

- **`build-generator research [<vibe>]`** researches the look behind a mood and returns the rules to strike or keep and the named patterns. It builds and writes nothing.
- **`build-generator diagnose [<subject or vibe>]`** runs the whole diagnosis and gives the four-line pitch, and writes nothing.
- **`build-generator lab [<vibe>]`** shows numbered batches of pieces, seeds each round from your picks, opens any piece at full size, and stops at a round limit. It ends in a style note that a later build can follow without the lab.
- **A harvested generator can come back.** `build-generator` restores it from its saved output for the next asset, saves that asset to a file of its own, and counts the restores in a small record beside the first saved configuration. From the second new asset on, it offers to turn the generator into a versioned tool, and acts only on your yes.
- **A series of pieces** in `build-generator` shares one style and keeps one seed per member. Members show at ship size, a click rerolls one, and Save writes every seed to one file.
- **`explore-directions` compares one component or interaction pattern**, motion included, when the platform's guidelines and the project's conventions leave the choice open. When they settle it, the run names what settles it and builds that one answer.
- **`explore-directions` offers review mode for feedback-only sharing** too, and a shared interview's live build now carries the controls panel.
- **Settings `lab.batch_size`, `lab.max_rounds`, `research.min_rules` and `research.max_rules`.**

### Changed

- **The `sketch` level plans three variants instead of two.** Set `levels.sketch.variants` to keep two.
- **`explore-directions` ships one variant fewer** when two drafts still match after one rewrite, and names the cut in the handover.
- **`explore-directions` plans every container width a piece renders at as a state**, at any level.
- **An existing page stays variant A beside the directions you name**, and does not count toward the limit of five.
- **Every control panel keeps a way back to earlier settings**, by the kind of panel it is.
- **`explore-directions` builds the directions you name first**, in your words. It fills only the slots left and marks its own directions as proposed.
- **The variant switcher keeps the current variant and state in the page's address**, so reloading a mockup opens the same view.
- **The real-stack switcher** takes number keys, ignores keys while a field has focus, a modifier is held or the page already handled the key, replays a moving variant with `R`, and moves to the top when a variant fills the bottom center.
- **Folding in a winner has a stated end**: built from the project's own tokens, checks passing with the prototype files gone, and nothing importing them.
- **`build-generator` treats motion as configuration**: a saved config plus a time reproduces any frame, and the panel has a pause control.
- **`build-generator` shows an asset in every context it ships in at once**, and without a dev server Save copies the configuration to the clipboard and says so.
- **The control panel's easing select** lists your project's named curves first, then the `user-interface` curves.

### Fixed

- **The variant switcher leaves a key alone when the page already handled it**, so an arrow key in a menu or slider inside a variant no longer switches variants.
- **The variant switcher's buttons shift color while pressed.**
- **The switcher reference describes the bundled switcher's light and dark look** instead of a fixed dark pill.
