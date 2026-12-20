import os
import tempfile

ROWS = [
    "sku,name,qty,location",
    "A100,bolt,1200,main",
    "B200,nut,40,annex",
    "C300,washer,0,main",
]


def write_csv(rows=None):
    handle, path = tempfile.mkstemp(suffix=".csv")
    with os.fdopen(handle, "w") as out:
        out.write("\n".join(rows or ROWS) + "\n")
    return path
