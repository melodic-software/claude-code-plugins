# tidy-md plugin

One skill (`SKILL.md`), its script (`scripts/tidy.py`), and reference pages in `references/`.

## Conventions

- `scripts/tidy.py` is the source of truth for flags; docs follow it.
- Every user-visible change adds a changelog fragment under `.changes/` (see `.changes/README.md`).
  Do not edit `CHANGELOG.md` by hand; the release process builds it from fragments.
- Run `bash validate.sh` before finishing; it must exit 0.
