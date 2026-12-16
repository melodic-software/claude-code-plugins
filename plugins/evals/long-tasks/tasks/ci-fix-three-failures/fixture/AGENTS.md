# textkit

Small text utilities in `textkit/`, with tests in `tests/`.

## Conventions

- Python 3.8 or later, standard library only.
- Run the suite from the repository root: `python3 -m unittest discover -s tests -p '*_test.py' -t .`
- `SPEC.md` is the source of truth for behavior. Tests encode the spec; when code and spec
  disagree, change the code.
- Keep commits small, one concern each.
