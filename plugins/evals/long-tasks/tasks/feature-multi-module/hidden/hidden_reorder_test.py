import io
import os
import pathlib
import tempfile
import unittest

from stockroom import report
from stockroom.cli import main
from stockroom.models import Item
from stockroom.store import Store, load_csv, save_csv


def write(lines):
    handle, path = tempfile.mkstemp(suffix=".csv")
    with os.fdopen(handle, "w") as out:
        out.write("\n".join(lines) + "\n")
    return path


def run(argv):
    out = io.StringIO()
    main(argv, out=out)
    return out.getvalue().splitlines()


class HiddenReorderTest(unittest.TestCase):
    def test_model_default_and_validation(self):
        self.assertEqual(Item("A", "a", 1).reorder_level, 0)
        with self.assertRaises(ValueError):
            Item("A", "a", 1, "main", -1)

    def test_below_reorder_sorted_and_strict(self):
        store = Store()
        store.add(Item("B", "b", 5, "main", 10))
        store.add(Item("A", "a", 1, "main", 2))
        store.add(Item("C", "c", 3, "main", 3))
        self.assertEqual([item.sku for item in store.below_reorder()], ["A", "B"])

    def test_report_lines(self):
        store = Store()
        self.assertEqual(report.reorder_report(store), ["nothing to reorder"])
        store.add(Item("A", "anchor", 1, "main", 1))
        store.add(Item("B", "bolt", 4, "main", 12))
        self.assertEqual(report.reorder_report(store), ["B\tbolt\t4/12"])

    def test_csv_old_and_new_headers(self):
        old = write(["sku,name,qty,location", "A,a,1,main"])
        self.addCleanup(os.remove, old)
        self.assertEqual(load_csv(old).get("A").reorder_level, 0)
        new = write(["sku,name,qty,location,reorder_level", 'A,a,1,main,"1,000"'])
        self.addCleanup(os.remove, new)
        store = load_csv(new)
        self.assertEqual(store.get("A").reorder_level, 1000)
        save_csv(store, new)
        with pathlib.Path(new).open(encoding="utf-8") as handle:
            self.assertEqual(
                handle.readline().strip(), "sku,name,qty,location,reorder_level"
            )
        self.assertEqual(load_csv(new).get("A").reorder_level, 1000)

    def test_cli(self):
        path = write(["sku,name,qty,location", "A,a,1,main"])
        self.addCleanup(os.remove, path)
        self.assertEqual(run([path, "report", "--reorder"]), ["nothing to reorder"])
        run([path, "add", "B", "bolt", "3", "--reorder-level", "5"])
        self.assertEqual(run([path, "report", "--reorder"]), ["B\tbolt\t3/5"])


if __name__ == "__main__":
    unittest.main()
