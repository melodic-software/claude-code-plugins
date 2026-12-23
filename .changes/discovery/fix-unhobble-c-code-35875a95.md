---
bump: patch
---

### Changed

- The deep-tier sweep now lists in `gaps` every searcher that returned no usable source or reported a failed search, with its reason, tells the completeness critic about them, and logs why a stage gave no result.

### Removed

- The WebFetch truncation hook no longer repeats WebFetch's own read-on note, which already names the offset to continue from. It still speaks up for a bare truncation marker.
