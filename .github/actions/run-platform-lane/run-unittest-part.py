"""Run one part of a unittest discovery: part I/N runs every N-th test, starting at the I-th.

usage: run-unittest-part.py I/N DIRECTORY PATTERN [PATTERN...] [--list]

Parts 1..N together run each discovered test exactly once. --list prints the part's test
ids and runs nothing.
"""

import pathlib
import re
import sys
import unittest


def tests_in(suite):
    for item in suite:
        if isinstance(item, unittest.TestSuite):
            yield from tests_in(item)
        else:
            yield item


def main(argv):
    listing = "--list" in argv
    args = [a for a in argv if a != "--list"]
    part = re.fullmatch(r"([1-9]\d*)/([1-9]\d*)", args[0]) if args else None
    if not part or len(args) < 3 or int(part[1]) > int(part[2]):
        print(__doc__, file=sys.stderr)
        return 2
    index, count = int(part[1]), int(part[2])
    sys.path.insert(0, str(pathlib.Path.cwd()))
    found = [
        t
        for pattern in args[2:]
        for t in tests_in(unittest.TestLoader().discover(args[1], pattern))
    ]
    found.sort(key=lambda t: t.id())
    chosen = found[index - 1 :: count]
    if listing:
        for test in chosen:
            print(test.id())
        return 0
    print(
        f"part {index}/{count}: {len(chosen)} of {len(found)} tests",
        file=sys.stderr,
        flush=True,
    )
    if not chosen:
        print("run-unittest-part: this part has no test to run", file=sys.stderr)
        return 1
    runner = unittest.TextTestRunner(
        verbosity=2, warnings=None if sys.warnoptions else "default"
    )
    return 0 if runner.run(unittest.TestSuite(chosen)).wasSuccessful() else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
