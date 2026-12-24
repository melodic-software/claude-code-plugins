# Read the fleet from a rendered manifest whose contract this repository owns

The fleet plugin's SessionStart peer list must reach each Claude Code lane with no model in the loop, and a public plugin cannot ship one person's machines. It reads `~/.config/fleet/fleet.json`, a versioned file that the person's own configuration renders for each lane and that holds only what the hook acts on. This repository owns the [contract](../../lib/references/fleet-manifest.md), so the hook does not depend on a format another repository may change.

## Considered options

- Read the fleet data in the person's dotfiles directly: that format belongs to another repository, which may change it, and the data includes host keys and account details the hook never uses.
- Parse `~/.config/fleet/FLEET.md`, which `/fleet:reach` reads: it is prose written for a model, and its wording changes without a version.
- A plugin option that lists the lanes: it would duplicate host data the person already keeps in their own configuration.

## Consequences

- The reader ignores a file with any other `version`, so a field change must reach the reader and every renderer together, across repositories. Until both have it, the peer list shows only its own lane.
