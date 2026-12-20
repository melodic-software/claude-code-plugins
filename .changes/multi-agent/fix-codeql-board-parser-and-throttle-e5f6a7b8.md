---
bump: patch
---

### Fixed

- Replace regex comment, `<script>`, and `<style>` stripping in `board-parser.mjs` `extractHtmlTables` with an ASCII linear scanner to satisfy CodeQL `js/incomplete-multi-character-sanitization`.
