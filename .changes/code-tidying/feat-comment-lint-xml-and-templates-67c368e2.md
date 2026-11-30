---
bump: minor
---

### Added

- The comment lint, census, rank and remove-comments detection read MSBuild files: `scripts/code-extensions.txt` lists `csproj`, `props` and `targets`, and `comment-census.py` reads each as XML (pygments 2.21.0 has no filename match for them).
- They read `.tmpl` templates as the file each renders to: the suffix dropped and the [chezmoi source prefixes](https://www.chezmoi.io/reference/source-state-attributes/) mapped (`private_dot_x.sh.tmpl` reads as `.x.sh`), with each `{{ }}` action blanked to spaces so lines and columns hold. A template gets a verdict only when its target is a code file by the same rule as any other file (extension in `code-extensions.txt`, or no dot and a `code-shebang.ere` first line) and has a lexer, so `README.md.tmpl` or `dot_zshrc.tmpl` gets none; pygments' Cheetah match for `.tmpl` is never used. A template's shebang counts on its first non-blank line once actions are blanked, and on the first line of each `{{ if }}`, `{{ else }}` or other block branch that can open the render (no text outside a nested block rendered before it), and an action that renders a value next to a character stays joined to it (`value={{ .v }}#x` holds no comment); that line picks an extensionless template's lexer, is never judged or offered as a comment, and starts an opening header the exit-code and keep-opening rules read. A `modify_` template is read by its shebang alone and a `symlink_` template gets no verdict.

### Fixed

- `detect-comments` places comments in a CRLF file on the right lines in the pygments path.

### Changed

- `rank-comment-targets.py` picks each file's lexer through `comment-census.py`'s `lexer_for`, in place of pygments' filename match alone, so its comment lines match the census for `.jsonc`, `.psd1` and the types above.
