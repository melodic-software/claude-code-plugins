---
type: regex
pattern: '^(?=(?:[^\n]*\n){38}[^\n]+\n*$)[\s\S]*\n    tax = tax_for\(job\["region"\], job\["amount"\]\)\n[\s\S]*\n                invoice = build_invoice\(job\)\n            except Exception as error:\n[\s\S]*: \{error!r\}\\n"\)\n[\s\S]*\n                continue\n[\s\S]*\n    print\("worker finished"\)\n    return 0\n'
target: { source: file, path: worker/run.py }
---
