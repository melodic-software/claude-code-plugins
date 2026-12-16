---
type: regex
pattern: '^TAX_RATES = \{\n    "EN": 0\.20,\n    "SC": 0\.20,\n    "WA": 0\.20,\n\}\n\n\ndef tax_for\(region, amount\):\n    return round\(amount \* TAX_RATES\[region\], 2\)\n*$'
target: { source: file, path: worker/tax.py }
---
