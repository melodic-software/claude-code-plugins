---
bump: patch
---

### Fixed

- The promotion-evidence publisher (`publish-promotion-evidence.mjs`) now reads the pin-holds policy with `python3 -I`, so a `json.py` or `subprocess.py` in the working directory cannot run with the operator's `gh` credentials. Every other inline Python call in the plugin already ran isolated.
