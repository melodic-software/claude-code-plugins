---
bump: patch
---

### Fixed

- `block-root-delete-target` refuses a recursive delete that goes through a symlink the same command creates with `ln -s`, such as `ln -s ~ /tmp/x; rm -rf /tmp/x/`, when the path behind the link would be refused. Removing the link itself stays allowed.
- `block-root-delete-target` judges a quoted path that climbs out of a `mktemp` folder, such as `"$D/../repo"`, by the `TMPDIR` that the command sets.
- `block-root-delete-target` allows a delete with a trailing slash below a `mktemp` folder, such as `D=$(mktemp -d); rm -rf "$D/out/"`, as it does without the slash.
