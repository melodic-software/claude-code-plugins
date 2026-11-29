#!/usr/bin/env python3
"""Read-only prerequisite report for the speech plugin: one PASS or FAIL row per prerequisite, then a summary.
Standard library only, and it installs nothing.

usage: check.py [--data-dir DIR] [--model-dir DIR] [--openai-model M]

Rows: each cli and runtime entry in ../prerequisites.json (found on PATH, at its version floor), each env entry (set
or not; an unset optional one is an INFO row, and the value is never printed), the openai backend's model as OpenAI's
/v1/models/<id> reports it when OPENAI_API_KEY is set (FAIL when no longer served or past its shutdown_date, WARN
with the date when one is set or when the check could not reach OpenAI), the hash-locked
Python packages the SessionStart hook installs, and the Kokoro model files /speech:setup apply downloads. A FAIL row
carries the entry's degrade line and its install hints, or the repair command. Exit 1 when any row fails.
"""

import argparse
import datetime
import json
import os
import re
import shutil
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

import assets
import narrate
import openai_voice
import pydeps

PREREQUISITES = Path(__file__).resolve().parent.parent / "prerequisites.json"


def version_tuple(text):
    return tuple(int(p) for p in text.split("."))


def declared_rows(path=PREREQUISITES, which=shutil.which):
    """(status, id, detail) for each cli and runtime entry: the first name in detect.any on PATH, at its floor."""
    rows = []
    for entry in json.loads(Path(path).read_text(encoding="utf-8"))["requires"]:
        detect = entry["detect"]
        if entry["kind"] == "env":
            name = detect["name"]
            rows.append(
                ("PASS", entry["id"], f"{name} is set")
                if os.environ.get(name, "").strip()
                else (
                    "INFO",
                    entry["id"],
                    f"{name} is not set (optional). {entry['degrade']}",
                )
            )
            continue
        if entry["kind"] not in ("cli", "runtime"):
            continue
        found = next((p for p in map(which, detect["any"]) if p), None)
        status, detail = "PASS", found
        if not found:
            status, detail = "FAIL", f"none of {', '.join(detect['any'])} is on PATH"
        elif "version" in detect:
            v = detect["version"]
            r = subprocess.run([found, *v["args"]], capture_output=True, text=True)
            m = re.search(v["pattern"], r.stdout + r.stderr)
            if not m:
                detail = f"{found} (version unreadable, not verified)"
            elif version_tuple(m.group(1)) < version_tuple(v["min"]):
                status, detail = "FAIL", f"{found} is {m.group(1)}, below {v['min']}"
            else:
                detail = f"{found} {m.group(1)}"
        if status == "FAIL":
            hints = "; ".join(f"{k}: {val}" for k, val in entry["install"].items())
            detail += f". {entry['degrade']} Install: {hints}"
        rows.append((status, entry["id"], detail))
    return rows


def package_row(data):
    target = pydeps.env_dir(data, pydeps.REQUIREMENTS)
    if target.is_dir() and pydeps.loads(target, pydeps.PROBE):
        return (
            "PASS",
            "python-packages",
            f"{', '.join(pydeps.PROBE)} load from {target}",
        )
    return (
        "FAIL",
        "python-packages",
        f"not installed for {sys.implementation.cache_tag}; run: {pydeps.repair_line(data)}, "
        "or set install_python_deps_enabled to true and start a new session",
    )


def model_row(data, model_dir=None):
    m = assets.manifest()
    gaps = assets.missing(data, m, model_dir)
    where = f"{assets.assets_dir(data, m, model_dir)} (set by the {assets.models_root(data, model_dir)[1]})"
    if not gaps:
        return "PASS", "kokoro-model", where
    size = sum(m["files"][g]["size"] for g in gaps) / 1e6
    return (
        "FAIL",
        "kokoro-model",
        f"{len(gaps)} of the pinned files are missing from {where} ({size:.0f} MB); run /speech:setup apply "
        "install-model to download them",
    )


DEPRECATIONS = "https://developers.openai.com/api/docs/deprecations"


def openai_model_row(model, key, fetch=urllib.request.urlopen, today=None):
    """The configured openai model as OpenAI's retrieve-model endpoint reports it: served, retired, or due to shut down."""
    if not key:
        return (
            "INFO",
            "openai-model",
            f"{model} not checked: OPENAI_API_KEY is not set",
        )
    req = urllib.request.Request(
        f"https://{openai_voice.OPENAI_HOST}/v1/models/{urllib.parse.quote(model)}",
        headers={"Authorization": f"Bearer {key}"},
    )
    try:
        with fetch(req, timeout=20) as r:
            shutdown = json.loads(r.read()).get("shutdown_date")
    except urllib.error.HTTPError as e:
        e.close()
        if e.code == 404:
            return (
                "FAIL",
                "openai-model",
                f"OpenAI no longer serves {model}; set openai_model to a current model ({DEPRECATIONS})",
            )
        return "WARN", "openai-model", f"{model} not checked: HTTP {e.code}"
    except (urllib.error.URLError, OSError, ValueError) as e:
        return "WARN", "openai-model", f"{model} not checked: {type(e).__name__}"
    if not shutdown:
        return "PASS", "openai-model", f"{model} is served, with no shutdown date"
    if shutdown <= (today or datetime.date.today().isoformat()):
        return (
            "FAIL",
            "openai-model",
            f"{model} shut down on {shutdown}; set openai_model to a current model ({DEPRECATIONS})",
        )
    return (
        "WARN",
        "openai-model",
        f"{model} shuts down on {shutdown}; move openai_model to its replacement before then ({DEPRECATIONS})",
    )


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--data-dir")
    ap.add_argument("--model-dir")
    ap.add_argument("--openai-model", default="")
    a = ap.parse_args(argv)
    rows = declared_rows()
    rows.append(
        openai_model_row(
            narrate.option(a.openai_model, narrate.OPENAI_MODEL),
            os.environ.get("OPENAI_API_KEY", "").strip(),
        )
    )
    try:
        data = pydeps.data_dir(a.data_dir)
        rows += [package_row(data), model_row(data, a.model_dir)]
    except pydeps.Broken as e:
        rows.append(("FAIL", "data-dir", str(e)))
    for status, name, detail in rows:
        print(f"{status}  {name}: {detail}")
    failed = sum(s == "FAIL" for s, _, _ in rows)
    info = sum(s == "INFO" for s, _, _ in rows)
    warn = sum(s == "WARN" for s, _, _ in rows)
    print(
        f"{len(rows) - failed - info - warn} passed, {failed} failed"
        + (f", {warn} to act on before it fails" if warn else "")
        + (f", {info} optional not set" if info else "")
    )
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
