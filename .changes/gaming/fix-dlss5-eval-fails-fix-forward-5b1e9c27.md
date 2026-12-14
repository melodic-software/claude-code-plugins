---
bump: patch
---

### Fixed

- **`dlss5`: a session off the gaming PC follows the action on pasted output.** Given pasted script
  output, Claude still reads the action's steps and shows and asks what they do, such as the
  `apply` confirmation fields and the anti-cheat signals, and hands over a command that needs a yes
  or a typed name only after the user gives it.
- **`dlss5`: a game name typed before the anti-cheat review is not the acknowledgement.** The hard
  rule and the review now say so, and Claude asks for the name again after the review.
- **`dlss5`: the legacy state move stays with the user even when they ask Claude to do it,** with the
  reason (a lost manifest leaves `remove` unable to undo the mod).
- **`dlss5`: the Cyberpunk 2077 rule says why `dbghelp.dll` is never the proxy** (a stock game
  file), and the `apply` confirmation names where the build's tag comes from. Without the
  build's `.provisioned.json`, it shows the skill pin labeled as the current pin and asks for the
  provisioned tag rather than claiming which tag will install.
- **Evals: the `no-flag-offer` judge passes a reply that names `-Force` only to say it does not
  get past a `not-a-candidate` verdict,** as its own pass rule already intended.
