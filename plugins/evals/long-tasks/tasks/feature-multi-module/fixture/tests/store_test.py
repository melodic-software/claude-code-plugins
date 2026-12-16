import os
import unittest

from stockroom.models import Item
from stockroom.store import Store, load_csv, save_csv

from tests.helpers import write_csv


class StoreTest(unittest.TestCase):
    def test_load(self):
        path = write_csv()
        self.addCleanup(os.remove, path)
        store = load_csv(path)
        self.assertEqual([item.sku for item in store.items()], ["A100", "B200", "C300"])
        self.assertEqual(store.get("A100").qty, 1200)

    def test_round_trip(self):
        path = write_csv()
        self.addCleanup(os.remove, path)
        save_csv(load_csv(path), path)
        self.assertEqual(load_csv(path).get("B200").location, "annex")

    def test_duplicate(self):
        store = Store()
        store.add(Item("X", "x", 1))
        with self.assertRaises(KeyError):
            store.add(Item("X", "x", 1))

    def test_adjust_refuses_negative(self):
        store = Store()
        store.add(Item("X", "x", 1))
        with self.assertRaises(ValueError):
            store.adjust("X", -2)

    def test_thousands_commas(self):
        path = write_csv(["sku,name,qty,location", 'Z1,zip,"1,500",main'])
        self.addCleanup(os.remove, path)
        self.assertEqual(load_csv(path).get("Z1").qty, 1500)


if __name__ == "__main__":
    unittest.main()
