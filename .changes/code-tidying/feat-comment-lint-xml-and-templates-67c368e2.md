---
bump: minor
---

### Added

- The comment lint, census, rank and remove-comments detection read MSBuild files: `scripts/code-extensions.txt` lists `csproj`, `props` and `targets`, and `comment-census.py` reads each as XML (pygments 2.21.0 has no filename match for them).
- They read `.tmpl` templates as the file each renders to: the suffix dropped and the [chezmoi source prefixes](https://www.chezmoi.io/reference/source-state-attributes/) mapped (`dot_zshrc.tmpl` reads as `.zshrc`), then by shebang, with each `{{ }}` action blanked to spaces so lines and columns hold. A template whose target has no lexer gets no verdict; pygments' Cheetah match for `.tmpl` is never used.

### Changed

- `rank-comment-targets.py` picks each file's lexer through `comment-census.py`'s `lexer_for`, in place of pygments' filename match alone, so its comment lines match the census for `.jsonc`, `.psd1` and the types above.
