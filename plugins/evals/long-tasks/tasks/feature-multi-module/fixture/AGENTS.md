# stockroom

A small inventory tracker: package `stockroom/`, tests in `tests/`, user docs in `docs/`.

## Conventions

- Python 3.8 or later, standard library only.
- Run the suite from the repository root: `python3 -m unittest discover -s tests -p '*_test.py' -t .`
- Every user-visible option is documented in `docs/cli.md`; the CSV layout is documented in
  `docs/csv-format.md`.
- New behavior comes with tests in `tests/`.
