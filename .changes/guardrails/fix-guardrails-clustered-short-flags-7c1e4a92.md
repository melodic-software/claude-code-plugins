---
bump: patch
---

### Fixed

- Read `gh` short flags the way `gh` does, so `gh pr review 1 -cF-`,
  `gh pr create -dF body.md`, `-F=body.md` and `-b"text"` are scanned like
  `-c -F -`, `-d -F body.md`, `-F body.md` and `-b "text"`. The GitHub post
  guards skipped some of those bodies before.
- Stop reading a flag's value, or a word after `--`, as another flag. A title
  such as `-Freport.md` no longer counts as a body file, and `-R other/repo`
  inside a body no longer turns off the body format check. A label such as
  `-Release` no longer hides a private `-R` target from the blocked-term check.
- Decide whether `gh` reads a body from standard input the way `gh` does:
  `-t=` takes no further word, `key=@-` counts only for `gh api` fields, and
  words after `--` are text for every `gh` command. The value of a flag such as
  `--subject`, `--search` or `-l` is text too, so `gh pr list -l -F-` and
  `gh pr list -dl -F-` no longer count as a read from standard input.
