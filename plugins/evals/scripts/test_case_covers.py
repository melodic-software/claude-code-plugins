#!/usr/bin/env python3
# test-scope: plugins/evals/scripts/case_covers.py
"""Unit tests for plugins/evals/scripts/case_covers.py."""

import importlib.util
import sys
import unittest
from pathlib import Path
from types import ModuleType


def _load() -> ModuleType:
    path = Path(__file__).resolve().parent / "case_covers.py"
    spec = importlib.util.spec_from_file_location("evals_case_covers", str(path))
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


case_covers = _load()

DOC = """---
title: x
---

# Title

Preamble.

## Alpha ##

Alpha text.

```md
## Not a heading
```

### Alpha child

Child text.

## Beta

Beta text.
"""


class ParseCovers(unittest.TestCase):
    def test_entries_comments_and_headings(self) -> None:
        self.assertEqual(
            [
                ("skills/s/SKILL.md", "Step 1. Ask #2"),
                ("skills/s/context/x.md", None),
            ],
            case_covers.parse_covers(
                "# note\n\n  skills/s/SKILL.md#Step 1. Ask #2  \nskills/s/context/x.md\n"
            ),
        )

    def test_bad_entries_raise(self) -> None:
        for text in (
            "",
            "skills/s/SKILL.md#\n",
            "skills/SKILL.md\n",
            "skills/s/../t/SKILL.md\n",
            "/skills/s/SKILL.md\n",
            "context/x.md\n",
            "skills/s/C:/x.md\n",
        ):
            with self.subTest(text=text), self.assertRaises(ValueError):
                case_covers.parse_covers(text)


class Sections(unittest.TestCase):
    def test_headings_skip_fences_and_closing_hashes(self) -> None:
        self.assertEqual(
            frozenset(["Title", "Alpha", "Alpha child", "Beta"]),
            case_covers.headings(DOC),
        )

    def test_a_nested_fence_closes_only_on_its_own_length(self) -> None:
        text = "# T\n\n## Real\n\n````md\n```\n## Fake\n```\n````\n\nAfter.\n"
        self.assertEqual(frozenset(["T", "Real"]), case_covers.headings(text))
        lines = text.splitlines()
        self.assertIn(
            "Real", case_covers.affected_sections(text)[lines.index("After.")]
        )

    def test_a_line_reaches_its_ancestors_and_its_section_s_subsections(self) -> None:
        lines = DOC.splitlines()
        per_line = case_covers.affected_sections(DOC)
        self.assertEqual(
            frozenset(["Title", "Alpha", "Alpha child"]),
            per_line[lines.index("Alpha text.")],
        )
        self.assertEqual(
            frozenset(["Title", "Alpha", "Alpha child"]),
            per_line[lines.index("Child text.")],
        )
        self.assertEqual(frozenset(), per_line[lines.index("Preamble.")])
        self.assertEqual(frozenset(), per_line[lines.index("title: x")])

    def test_cut_groups_is_whole_for_a_preamble_cut(self) -> None:
        line = DOC.splitlines().index("Preamble.") + 1
        self.assertIsNone(case_covers.cut_groups(DOC, DOC, [(line, 1, line, 1)]))
        beta = DOC.splitlines().index("Beta text.") + 1
        self.assertEqual(
            [("Beta", frozenset(["Title", "Beta"]))],
            case_covers.cut_groups(DOC, DOC, [(beta, 1, beta, 0)]),
        )

    def test_cut_groups_keys_each_cut_by_the_section_it_sits_in(self) -> None:
        lines = DOC.splitlines()
        child = lines.index("Child text.") + 1
        beta = lines.index("Beta text.") + 1
        groups = case_covers.cut_groups(
            DOC, DOC, [(child, 1, child, 0), (beta, 1, beta, 0)]
        )
        self.assertEqual(
            [
                ("Alpha child", frozenset(["Title", "Alpha", "Alpha child"])),
                ("Beta", frozenset(["Title", "Beta"])),
            ],
            groups,
        )
        self.assertEqual(
            frozenset(["Title", "Alpha", "Alpha child", "Beta"]),
            case_covers.merge_groups(groups),
        )
        self.assertIsNone(case_covers.merge_groups(None))

    def test_cut_groups_keeps_same_named_sections_apart(self) -> None:
        doc = "# T\n\n## A\n\n### Ex\n\nOne.\n\n## B\n\n### Ex\n\nTwo.\n"
        lines = doc.splitlines()
        one = lines.index("One.") + 1
        two = lines.index("Two.") + 1
        self.assertEqual(
            [
                ("Ex", frozenset(["T", "A", "Ex"])),
                ("Ex", frozenset(["T", "B", "Ex"])),
            ],
            case_covers.cut_groups(doc, doc, [(one, 1, one, 0), (two, 1, two, 0)]),
        )


if __name__ == "__main__":
    unittest.main()
