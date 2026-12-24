import json
import sys
from pathlib import Path


def number(section, key, fallback):
    value = section.get(key)
    return value if isinstance(value, int) and not isinstance(value, bool) else fallback


def cap(section, key):
    value = section.get(key)
    if value is None or isinstance(value, bool):
        return ""
    if isinstance(value, (int, float)):
        return str(int(value)) if value > 0 else ""
    text = str(value).strip()
    return "" if text in ("", "0") else text


def rollup_depth(section):
    value = section.get("rollup_depth", 2)
    if isinstance(value, bool) or not isinstance(value, int):
        sys.stderr.write(
            f"audit-duplication.sh: duplication.rollup_depth must be an integer (got {value!r})\n"
        )
        raise SystemExit(2)
    return value


def main(config_path):
    config = json.loads(Path(config_path).read_text(encoding="utf-8"))
    section = config.get("duplication") or {}
    ignore = section.get("ignore")
    print(number(section, "min_tokens", 50))
    print(number(section, "min_lines", 5))
    print(",".join(str(item) for item in ignore) if isinstance(ignore, list) else "")
    print(cap(section, "max_lines"))
    print(cap(section, "max_size"))
    print(rollup_depth(section))


if __name__ == "__main__":
    main(sys.argv[1])
