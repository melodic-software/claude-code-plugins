# Examples

Tidy a README in place:

```bash
python3 scripts/tidy.py --input README.md
```

Write the tidied copy elsewhere, silently, for a CI step:

```bash
python3 scripts/tidy.py --input docs/guide.md --output build/guide.md --silent
```

Preview a rewrap at 80 columns without writing:

```bash
python3 scripts/tidy.py --input notes.md --width 80 --dry-run
```
