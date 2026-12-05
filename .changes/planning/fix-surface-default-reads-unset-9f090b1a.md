---
bump: patch
---

### Fixed

- show the interview's other surfaces when the surface option is unset

  Claude Code substitutes the plugin.json default (terminal) for an unset
  surface option, so the resolver read it as a user choice and never
  printed the one-line offer of the other surfaces the option promises.
  A userConfig value equal to the plugin default now reads as unset.
