import sys
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent.parent.parent / "scripts"))
sys.path.insert(0, str(Path(__file__).resolve().parent))

import kit

HERE = Path(__file__).resolve().parent
RAMPS = {
    **kit.DEFAULT_RAMPS,
    "apron": ["#d8d0c4", "#b0a494", "#887868", "#3c342c"],
    "hair": ["#6a6a72", "#4a4a52", "#2c2c34", "#141418"],
}


def apron(canvas: Any, lay: Any, direction: Any, _step: Any) -> None:
    tx, ty, tw, th = lay["torso"]
    if direction == "left":
        canvas.rect(tx + tw // 4, ty + 2, max(3, tw // 3), th - 3, "apron")
    elif direction != "up":
        canvas.rect(tx + 1, ty + 2, tw - 2, th - 3, "apron")


def build():
    return kit.Walker(
        size=48,
        style=kit.WalkerStyle(
            preset="standard", ramps=RAMPS, hair="short", head="round"
        ),
        extra=apron,
    ).spec()


if __name__ == "__main__":
    out = Path(__file__).with_name("blacksmith.json")
    kit.dump(build(), out)
    print(out)
