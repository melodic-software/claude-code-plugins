# Examples

Tidy a README in place:

```bash
python3 scripts/tidy.py --in README.md
```

Write the tidied copy elsewhere, quietly, for a CI step:

```bash
python3 scripts/tidy.py --in docs/guide.md --out build/guide.md --quiet
```
