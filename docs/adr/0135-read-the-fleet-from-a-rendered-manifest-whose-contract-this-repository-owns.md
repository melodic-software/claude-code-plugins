# Read the fleet from a rendered manifest whose contract this repository owns

The fleet plugin's `SessionStart` peer list must reach each Claude Code lane with no model in the loop, and a public plugin cannot ship one person's machines. It reads `~/.config/fleet/fleet.json`, a versioned file that the operator's configuration renders per lane holding only what the hook uses. This repository owns the [contract](../../lib/references/fleet-manifest.md), decoupling the hook from formats another repository may change.

## Considered options

- **Read dotfiles directly:** owned by another repository whose schema may change, and exposes host keys and account details the hook never uses.
- **Parse `~/.config/fleet/FLEET.md`:** unversioned prose written for `/fleet:reach`, not a machine contract.
- **Plugin option listing lanes:** duplicates host inventory the operator already maintains.

## Consequences

- The reader ignores any unrecognized `version`, so schema bumps must roll out to the reader and renderers together across repositories; until both match, the peer list shows only its own lane.

## Confirmation

Verified by [`peer-list.test.mjs`](../../plugins/fleet/hooks/peer-list.test.mjs).
