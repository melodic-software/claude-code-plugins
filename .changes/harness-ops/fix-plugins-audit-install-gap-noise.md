---
bump: patch
---

### Fixed

- The `plugins` sync and `plugins-audit` report no longer buries its findings under every catalog plugin that is not installed. Under `Action needed`, those candidates now come after every other item, and past three a marketplace's candidates print as one count line with an `ids:` line naming the digest field that lists them (in `sync`, a `jq` command over the run's `digest.json`). Before, an audit with `install_new` set to `ask` printed one line per uninstalled catalog plugin, thousands of lines, ahead of the predicted updates and scope divergences.
