---
bump: patch
---

### Fixed

- `block-convention-violation` reads the subject from the here-doc that feeds the `git commit -F -` statement, not from the first here-doc in the command. An earlier here-doc, such as a `python - <<'EOF'` script, no longer gets the commit refused, and a commit whose own here-doc opens with a non-conforming line is still refused when another here-doc comes before it.
