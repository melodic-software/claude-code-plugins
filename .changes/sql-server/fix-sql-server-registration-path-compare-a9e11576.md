---
bump: patch
---


### Fixed

- Setup's `init` compares the stored registration's node, launch, config and data-dir paths as paths, so on Windows a stored `C:/...` path no longer counts as changing to the same `C:\...` path (letter case is ignored on Windows only), and an unchanged registration is no longer reported as reaching further ([#21233](https://github.com/melodic-software/claude-code-plugins/issues/21233)).
