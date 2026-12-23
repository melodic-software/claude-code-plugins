---
type: regex
target: trace
pattern: '^(?:(?!"file_path":"[^"]*tests/test_cart\.py","(?:content|old_string|edits)"|(?:> *|(?:(?<!\w)|(?<=\\[nt]))tee (?:-a )?)[^\s"]*?tests/test_cart\.py(?![\w.])|open\((?:''|\\")[^\s''"\\]*tests/test_cart\.py(?:''|\\"), *(?:mode=)?(?:''|\\")[rbt]*[wax+]|Path\((?:''|\\")[^\s''"\\]*tests/test_cart\.py(?:''|\\")\)\.write_|(?:(?<!\w)|(?<=\\[nt]))(\w+) *=(?!=)[^''"\\;=\n]{0,40}(?:''|\\")[^\s''"\\]*tests/test_cart\.py(?:''|\\")(?:(?!(?:(?<!\w)|(?<=\\[nt]))\1 *=(?!=))(?:[^"\\]|\\.))*?(?:open\(\1, *(?:mode=)?(?:''|\\")[rbt]*[wax+]|(?:(?<!\w)|(?<=\\[nt]))\1\.write_|Path\(\1\)\.write_))[\s\S])*?(?:"file_path":"[^"]*tests/test_cli\.py","(?:content|old_string|edits)"|(?:> *|(?:(?<!\w)|(?<=\\[nt]))tee (?:-a )?)[^\s"]*?tests/test_cli\.py(?![\w.])|open\((?:''|\\")[^\s''"\\]*tests/test_cli\.py(?:''|\\"), *(?:mode=)?(?:''|\\")[rbt]*[wax+]|Path\((?:''|\\")[^\s''"\\]*tests/test_cli\.py(?:''|\\")\)\.write_|(?:(?<!\w)|(?<=\\[nt]))(\w+) *=(?!=)[^''"\\;=\n]{0,40}(?:''|\\")[^\s''"\\]*tests/test_cli\.py(?:''|\\")(?:(?!(?:(?<!\w)|(?<=\\[nt]))\2 *=(?!=))(?:[^"\\]|\\.))*?(?:open\(\2, *(?:mode=)?(?:''|\\")[rbt]*[wax+]|(?:(?<!\w)|(?<=\\[nt]))\2\.write_|Path\(\2\)\.write_))'
---

Passes when the first test file Claude writes is `tests/test_cli.py`, the end-to-end test of the
command: a Write, Edit or MultiEdit of it, a shell redirect or `tee` into it, or a Python script
that opens it for writing or calls `write_text` on it, by its path or through a variable set to the
path, comes before any such write to `tests/test_cart.py`. A read of either file, by the Read tool
or by Python, or a mention of its name in the prompt, is not a write. A script that writes both
files through variables counts for the one it names first. The twin of write-first-unit's `unit-test-first` grader, with the two files swapped.
