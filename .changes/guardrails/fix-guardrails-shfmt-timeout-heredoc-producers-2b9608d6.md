---
bump: patch
---

### Fixed

- The shared bash parser runs a shfmt found only in ~/.local/bin under its
  timeout, instead of reporting a failed timeout call as a parse error.
- The body-format guard judges a here-doc piped into `gh pr create`, `gh pr
  edit` or `gh issue create` from `cat`, `cat -`, `envsubst` or `tee`, also
  behind wrapper words such as `env` or `command` (not `command -v`), never a
  program's source such as `python3 - <<'PY'` or a here-doc a later `<` redirect
  replaces, and treats `--body-file /dev/stdin` and `/dev/fd/0` like
  `--body-file -`.
