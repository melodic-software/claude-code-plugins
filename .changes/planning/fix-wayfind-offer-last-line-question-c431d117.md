---
bump: patch
---

### Fixed

- make a question the last line of wayfind's interview offer

  After #21102, 4 of 5 with-plugin runs of
  `wayfind-new-effort-goes-to-interview-first` still closed the offer
  message with a paragraph on what chart does after the answers. The
  offer message's last line is now one of its questions, and it no
  longer describes what comes after the answers.
