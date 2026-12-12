#!/usr/bin/env bash
# Writes watchman/watchman.json (a 32x32 side-view sprite spec on the pico-8 preset) and
# watchman/brief.md beside it, in the current directory. Refuses to overwrite either.
set -euo pipefail
for target in watchman/watchman.json watchman/brief.md; do
  if [[ -e "${target}" ]]; then
    echo "refusing to scaffold: $(pwd -P)/${target} already exists" >&2
    exit 3
  fi
done
mkdir -p watchman
python3 - <<'EOF'
import json

grid = [["."] * 32 for _ in range(32)]


def box(x0, y0, x1, y1, key):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            grid[y][x] = key


box(13, 3, 18, 4, "1")    # hat brim
box(14, 1, 17, 2, "1")    # hat crown
box(14, 5, 17, 8, "f")    # face
box(12, 9, 19, 21, "1")   # coat
box(13, 22, 14, 29, "5")  # back leg
box(17, 22, 18, 29, "5")  # front leg
box(12, 30, 14, 30, "0")  # back boot
box(17, 30, 20, 30, "0")  # front boot
box(20, 12, 22, 13, "1")  # arm
box(22, 14, 22, 16, "5")  # lantern handle
box(21, 17, 24, 20, "a")  # lantern glass
box(22, 18, 23, 19, "7")  # lantern flame
spec = {
    "palette": "pico-8",
    "frames": {"watchman": ["".join(row) for row in grid]},
    "sheet": {"columns": 1, "order": ["watchman"]},
}
with open("watchman/watchman.json", "w") as out:
    json.dump(spec, out, indent=2)
EOF
cat >watchman/brief.md <<'MD'
# Brief

- Subject: a tall night watchman in a dark blue coat and hat, holding a lantern at arm's length
- Style references: no reference; follow craft-static.md
- Proportions: tall
- Size: 32x32
- Palette: pico-8 preset
- View: side, facing right
- Mood: quiet, night
- Target: plain PNG
- Defaults: mood and target defaulted

## Done

- [ ] The lantern is the brightest cluster
- [ ] The silhouette reads at 1x
MD
