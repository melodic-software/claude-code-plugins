#!/usr/bin/env python3
# GENERATED from lib/pydeps.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
"""On-demand Python packages for a plugin, per docs/contracts/on-demand-dependencies (Python).
Standard library only: it installs and launches the packages the plugin's scripts import. The plugin's settings
(name, supported Pythons, probe modules, source builds, pip timeout, check rows) are in pydeps.json beside this file.

usage: pydeps.py install [--data-dir DIR]             install requirements.txt unless already ready; the
                                                      SessionStart hook runs this, and so does the repair line
       pydeps.py run [--data-dir DIR] -- SCRIPT ...   run SCRIPT against the installed packages; never installs
       pydeps.py check [--data-dir DIR]               PASS/FAIL rows: Python, the packages, any tools; installs nothing

A successful install with an interpreter found on PATH writes <data>/python/.hook-ready, which lets the hook skip
starting Python while nothing it records has changed; run and check drop it when the set fails them.

exit codes: install 0 ready or installed, 1 broken (reason and repair line on stderr);
            run 2 packages not installed (repair line on stderr), else the script's own code;
            check 0 every row passes, 1 a row fails

Both take --requirements FILE and --probe MODULE ... (defaults: ../requirements.txt and pydeps.json's probe), which
the tests use to aim at a fixture lock. Whatever Python starts this script, it hands over to the first supported
interpreter on PATH, or on Windows listed by the py launcher, so the hook and every skill run resolve the same
install directory.
"""

import argparse
import contextlib
import hashlib
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import sysconfig
import time
from pathlib import Path

try:
    from claude_config_dir import resolve_claude_config_dir
except ModuleNotFoundError:
    _LIB_DIR = str(Path(__file__).resolve().parent)
    if _LIB_DIR not in sys.path:
        sys.path.insert(0, _LIB_DIR)
    from claude_config_dir import resolve_claude_config_dir


def _version(text):
    major, minor = text.split(".")
    return int(major), int(minor)


_CONFIG = json.loads(
    (Path(__file__).resolve().parent / "pydeps.json").read_text(encoding="utf-8")
)
PLUGIN = _CONFIG["plugin"]
PYTHONS = tuple(_version(v) for v in _CONFIG.get("pythons", ()))
MIN_PYTHON = _version(_CONFIG["python_min"]) if "python_min" in _CONFIG else None
ALLOW_FREE_THREADED = bool(_CONFIG.get("allow_free_threaded", False))
_VERSIONED_FALLBACK = (
    ()
    if PYTHONS or not MIN_PYTHON
    else tuple(
        f"python{MIN_PYTHON[0]}.{minor}"
        for minor in range(max(14, MIN_PYTHON[1]), MIN_PYTHON[1] - 1, -1)
    )
)
CANDIDATES = (
    *(f"python{a}.{b}" for a, b in reversed(PYTHONS)),
    "python3",
    "python",
    *_VERSIONED_FALLBACK,
)
REQUIREMENTS = Path(__file__).resolve().parent.parent / "requirements.txt"
PROBE = tuple(_CONFIG["probe"])
BUILD_FROM_SOURCE = frozenset(n.lower() for n in _CONFIG.get("build_from_source", ()))
BUILD_HINT = _CONFIG.get("build_hint")
PIP_TIMEOUT_S = int(_CONFIG["pip_timeout_s"])
STALE_PARTIAL_S = 2 * PIP_TIMEOUT_S
UNUSED_SET_S = 7 * 24 * 3600
USED_MARK = ".pydeps-used"
SET_NAME = re.compile(r"[0-9a-f]{12}-[a-z0-9_]+(?:-[a-z0-9_]+)*")
PARTIAL_NAME = re.compile(rf"{SET_NAME.pattern}\.partial-\d+")
CHECK_LABEL = _CONFIG.get("check", {}).get("label", "Python packages")
CHECK_TOOLS = dict(_CONFIG.get("check", {}).get("tools", {}))
HANDED_OVER = re.sub(r"[^A-Z0-9]", "_", PLUGIN.upper()) + "_PYDEPS_INTERPRETER"
HOOK_CANDIDATES = ("python3.13", "python3.12", "python3", "python")
STAMP_TAG = "pydeps-hook-ready 1"


class BrokenError(Exception):
    pass


Broken = BrokenError


def supported(version):
    version = tuple(version[:2])
    return version in PYTHONS if PYTHONS else version >= MIN_PYTHON


_FREE_THREADED = bool(sysconfig.get_config_var("Py_GIL_DISABLED"))


def free_threaded():
    return _FREE_THREADED


def wanted():
    if PYTHONS:
        return " or ".join(f"{a}.{b}" for a, b in PYTHONS)
    return f"{MIN_PYTHON[0]}.{MIN_PYTHON[1]} or later"


def data_dir(flag=None):
    """The plugin data directory, in the convention's order: the flag, $CLAUDE_PLUGIN_DATA when its last
    segment names this plugin, then <config dir>/plugins/data/<plugin>-<marketplace>."""
    if flag and not flag.startswith("${"):
        return Path(flag)
    env = os.environ.get("CLAUDE_PLUGIN_DATA")
    if env and re.fullmatch(rf"{PLUGIN}(-.*)?", Path(env).name):
        return Path(env)
    config = resolve_claude_config_dir()
    found = sorted((config / "plugins" / "data").glob(f"{PLUGIN}-*"))
    if len(found) != 1:
        raise Broken(
            'cannot tell where the plugin data directory is; pass --data-dir "${CLAUDE_PLUGIN_DATA}"'
        )
    return found[0]


def env_dir(data, requirements):
    """<data>/python/<first 12 hex of the lock's sha256>-<interpreter tag>: a new lock or a different Python
    installs beside the old set instead of changing a directory a running session may be using. Each install and
    run marks its set used; an install removes sibling sets no session has used for UNUSED_SET_S."""
    key = hashlib.sha256(Path(requirements).read_bytes()).hexdigest()[:12]
    return Path(data) / "python" / f"{key}-{sys.implementation.cache_tag}"


def pinned_names(requirements):
    return sorted(
        {
            m.group(1).lower()
            for m in re.finditer(
                r"(?m)^([A-Za-z0-9][A-Za-z0-9._-]*)==",
                Path(requirements).read_text(encoding="utf-8"),
            )
        }
    )


def binary_only(requirements):
    """Every pinned package except BUILD_FROM_SOURCE, for pip's --only-binary."""
    return [n for n in pinned_names(requirements) if n not in BUILD_FROM_SOURCE]


def _env(packages):
    """The installed set is the only third-party path: with `-S` (no site-packages) and no inherited PYTHONPATH,
    an ambient copy can neither satisfy the probe nor stand in for the locked set at run time."""
    return {**os.environ, "PYTHONPATH": str(packages)}


def _foreign_env(extra=None):
    """The environment for a different interpreter than this one. PYTHONHOME and PYTHONPATH name this interpreter's
    stdlib and module path, and a uv-managed Windows trampoline sets PYTHONHOME with a UV_INTERNAL__ marker beside
    it: passed on, a supported child loads a newer stdlib and dies on its first import."""
    keep = {
        k: v
        for k, v in os.environ.items()
        if k not in ("PYTHONHOME", "PYTHONPATH") and not k.startswith("UV_INTERNAL__")
    }
    return {**keep, **(extra or {})}


def loads(packages, probe):
    """Readiness is a load probe: the packages must import, not merely be present."""
    r = subprocess.run(  # noqa: S603  # load probe using sys.executable
        [sys.executable, "-S", "-P", "-c", "import " + ", ".join(probe)],
        env=_env(packages),
        capture_output=True,
        text=True,
    )
    return r.returncode == 0


def repair_line(data):
    cmd = [
        sys.executable,
        str(Path(__file__).resolve()),
        "install",
        "--data-dir",
        str(data),
    ]
    if sys.platform == "win32":
        return "& " + " ".join("'" + part.replace("'", "''") + "'" for part in cmd)
    return shlex.join(cmd)


def _drop_stale_partials(target: Path) -> None:
    """A `.partial-*` sibling untouched for longer than any live install runs was left by a killed one."""
    if not target.parent.is_dir():
        return
    cutoff = time.time() - STALE_PARTIAL_S
    for path in target.parent.iterdir():
        if not PARTIAL_NAME.fullmatch(path.name):
            continue
        try:
            if path.stat().st_mtime < cutoff:
                shutil.rmtree(path, ignore_errors=True)
        except OSError:
            pass


def mark_used(target: Path) -> None:
    """Record that a session is using the set, so a sibling install does not remove it as unused."""
    with contextlib.suppress(OSError):
        (target / USED_MARK).touch()


def _last_used(path: Path) -> float:
    """A set with no mark was installed by a version that never writes one and may still be in use: mark it now,
    so it ages from first sight rather than from its install."""
    mark = path / USED_MARK
    if not mark.exists():
        mark.touch()
        return time.time()
    return mark.stat().st_mtime


def _drop_unused_sets(target: Path) -> None:
    """Remove sibling sets no session has used for UNUSED_SET_S. A set is moved aside before it is deleted, so one
    another process holds open (a locked file on Windows) stays whole and is tried again on a later install."""
    cutoff = time.time() - UNUSED_SET_S
    for path in target.parent.iterdir():
        if path == target or not SET_NAME.fullmatch(path.name):
            continue
        try:
            if _last_used(path) >= cutoff:
                continue
            retired = path.with_name(f"{path.name}.partial-{os.getpid()}")
            path.rename(retired)
        except OSError:
            continue
        shutil.rmtree(retired, ignore_errors=True)


def install(data, requirements=REQUIREMENTS, probe=PROBE):
    """Install the hash-locked packages into env_dir unless it already loads. Returns 'ready' or 'installed';
    raises Broken with the reason."""
    target = env_dir(data, requirements)
    if target.is_dir() and loads(target, probe):
        mark_used(target)
        _drop_unused_sets(target)
        return "ready"
    target.parent.mkdir(parents=True, exist_ok=True)
    _drop_stale_partials(target)
    partial = target.with_name(f"{target.name}.partial-{os.getpid()}")
    only_binary = binary_only(requirements) if BUILD_FROM_SOURCE else [":all:"]
    try:
        if target.exists():
            shutil.rmtree(target)
        try:
            r = subprocess.run(  # noqa: S603  # hash-locked pip install via sys.executable
                [
                    sys.executable,
                    "-P",
                    "-m",
                    "pip",
                    "install",
                    "--require-hashes",
                    "--no-deps",
                    "--no-cache-dir",
                    *(["--only-binary", ",".join(only_binary)] if only_binary else []),
                    "--no-input",
                    "--disable-pip-version-check",
                    "--retries",
                    "2",
                    "--timeout",
                    "30",
                    "--target",
                    str(partial),
                    "--requirement",
                    str(requirements),
                ],
                capture_output=True,
                text=True,
                timeout=PIP_TIMEOUT_S,
            )
        except subprocess.TimeoutExpired:
            raise Broken(f"pip install did not finish in {PIP_TIMEOUT_S} s") from None
        if r.returncode:
            tail = (r.stderr.strip().splitlines() or ["no output"])[-1]
            hint = (
                " (this Python has no pip: python -m ensurepip, or install your distribution's pip package)"
                if "No module named pip" in r.stderr
                else ""
            )
            if BUILD_HINT and re.search(BUILD_HINT["match"], r.stderr):
                hint += f" ({BUILD_HINT['text']})"
            raise Broken(f"pip install --require-hashes failed: {tail}{hint}")
        if not loads(partial, probe):
            raise Broken(f"the installed packages do not import ({', '.join(probe)})")
        try:
            partial.replace(target)
        except OSError as err:
            if not (target.is_dir() and loads(target, probe)):
                raise Broken(
                    f"could not move the installed packages into {target}"
                ) from err
        mark_used(target)
        _drop_unused_sets(target)
        return "installed"
    finally:
        shutil.rmtree(partial, ignore_errors=True)


def _which(name):
    """shutil.which, which on Windows searches the working directory first unless NoDefaultCurrentDirectoryInExePath
    is set, so a python3.bat in the project would run as the interpreter."""
    if sys.platform == "win32":
        os.environ["NoDefaultCurrentDirectoryInExePath"] = "1"  # noqa: SIM112  # Windows CreateProcess env var name
    return shutil.which(name)


def ready_stamp(data):
    return Path(data) / "python" / ".hook-ready"


def write_ready_stamp(data, target):
    """Record, one value per line, what the hook checks before it skips starting Python: this plugin root, the
    installed set, and what each of the hook's candidate names resolves to on PATH. A changed lock shows as a newer
    requirements.txt or another root; a different interpreter as another resolution or a newer resolved file.
    Written atomically; a failed write leaves the hook on its full path."""
    stamp = ready_stamp(data)
    names = (*HOOK_CANDIDATES, *(("py",) if sys.platform == "win32" else ()))
    lines = [
        STAMP_TAG,
        str(Path(__file__).resolve().parent.parent),
        str(target),
        *(f"{name}={_which(name) or ''}" for name in names),
    ]
    partial = stamp.with_name(f"{stamp.name}.{os.getpid()}")
    try:
        partial.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
        partial.replace(stamp)
    except OSError:
        partial.unlink(missing_ok=True)


def drop_ready_stamp(data):
    """The set failed a run or check: the next session start probes it again, and rebuilds it if it does not load."""
    with contextlib.suppress(OSError):
        ready_stamp(data).unlink(missing_ok=True)


def run(data, script_args, requirements=REQUIREMENTS):
    """Run a script with the installed packages on PYTHONPATH. Never installs: that is the hook's job."""
    target = env_dir(data, requirements)
    if not target.is_dir():
        drop_ready_stamp(data)
        sys.stderr.write(
            f"{PLUGIN}: the Python packages are not installed for {sys.implementation.cache_tag}. "
            f"Run: {repair_line(data)}, or set install_python_deps_enabled to true and start a new "
            "Claude Code session.\n"
        )
        return 2
    mark_used(target)
    code = subprocess.run(  # noqa: S603  # runs plugin script under sys.executable
        [sys.executable, "-S", *script_args], env=_env(target)
    ).returncode
    if code and ready_stamp(data).exists():
        drop_ready_stamp(data)
        sys.stderr.write(
            f"{PLUGIN}: the run failed; if the Python packages no longer load, run: "
            f"{repair_line(data)}, or set install_python_deps_enabled to true and start a new "
            "Claude Code session.\n"
        )
    return code


def check(data, requirements=REQUIREMENTS, probe=PROBE):
    """One PASS/FAIL row per prerequisite; installs nothing, and drops the ready stamp when a row fails. Returns the
    exit code, 1 when any row fails."""
    target = env_dir(data, requirements)
    rows = [
        ("PASS", f"Python {sys.version_info[0]}.{sys.version_info[1]}", sys.executable)
    ]
    if target.is_dir() and loads(target, probe):
        rows.append(("PASS", CHECK_LABEL, str(target)))
    else:
        rows.append(
            (
                "FAIL",
                CHECK_LABEL,
                f"not installed for {sys.implementation.cache_tag}; run: "
                f"{repair_line(data)}, or set install_python_deps_enabled to true "
                "and start a new session",
            )
        )
    for tool, missing in CHECK_TOOLS.items():
        found = shutil.which(tool)
        rows.append(
            ("PASS", tool, found)
            if found
            else ("FAIL", tool, f"not on PATH; {missing}")
        )
    for row in rows:
        print("  ".join(row))
    if any(r[0] == "FAIL" for r in rows):
        drop_ready_stamp(data)
        return 1
    return 0


def _runs_supported(path):
    version_ok = (
        f"sys.version_info[:2] in {PYTHONS}"
        if PYTHONS
        else f"sys.version_info[:2] >= {MIN_PYTHON}"
    )
    gil_ok = (
        "True"
        if ALLOW_FREE_THREADED
        else 'not sysconfig.get_config_var("Py_GIL_DISABLED")'
    )
    probe = f"import sys, sysconfig; raise SystemExit(not ({version_ok} and {gil_ok}))"
    try:
        return (
            subprocess.run(  # noqa: S603  # probes candidate python interpreter
                [path, "-I", "-c", probe], env=_foreign_env(), capture_output=True
            ).returncode
            == 0
        )
    except OSError:
        return False


def _launcher_listed():
    """On Windows, the python.exe paths the py launcher lists with `py -0p` (--list-paths), in its order. A
    python.org install registers there and puts no versioned python3.N.exe on PATH. Listing, unlike `py -3.N`,
    launches nothing: the Python install manager installs a requested version when no runtime is installed yet."""
    launcher = shutil.which("py") if sys.platform == "win32" else None
    if not launcher:
        return []
    try:
        r = subprocess.run(  # noqa: S603  # invokes resolved Windows py launcher
            [launcher, "-0p"],
            env=_foreign_env(),
            capture_output=True,
            text=True,
            errors="replace",
        )
    except OSError:
        return []
    return (
        []
        if r.returncode
        else re.findall(r"(?im)^\s*-\S+\s+(?:\*\s+)?([a-z]:\\.*?\.exe)\b", r.stdout)
    )


def interpreter():
    """The first supported interpreter: CANDIDATES on PATH in order, then on Windows each one the py launcher lists.
    The hook and every run hand over to it, so both resolve the same <interpreter tag> directory."""
    for name in CANDIDATES:
        found = _which(name)
        if not found or (
            "windowsapps" in found.lower() and Path(found).stat().st_size == 0
        ):
            continue
        if _runs_supported(found):
            return found
    return next((path for path in _launcher_listed() if _runs_supported(path)), None)


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    chosen = os.environ.get(HANDED_OVER)
    if not chosen:
        chosen = interpreter()
        if chosen and Path(chosen).resolve() != Path(sys.executable).resolve():
            return subprocess.run(  # noqa: S603  # re-execs this script under chosen interpreter
                [chosen, str(Path(__file__).resolve()), *argv],
                env=_foreign_env({HANDED_OVER: chosen}),
            ).returncode
    split = argv.index("--") if "--" in argv else len(argv)
    rest = argv[split + 1 :]
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("action", choices=("install", "run", "check"))
    ap.add_argument("--data-dir")
    ap.add_argument("--requirements", type=Path, default=REQUIREMENTS)
    ap.add_argument("--probe", nargs="+", default=PROBE)
    a = ap.parse_args(argv[:split])
    if a.action == "run" and not rest:
        ap.error("run needs a script after --")
    failed = 2 if a.action == "run" else 1
    if not supported(sys.version_info) or (free_threaded() and not ALLOW_FREE_THREADED):
        where = (
            "on PATH or listed by the py launcher (py -0p)"
            if sys.platform == "win32"
            else "on PATH"
        )
        this = f"{sys.version_info[0]}.{sys.version_info[1]}{'t' if free_threaded() else ''}"
        sys.stderr.write(
            f"{PLUGIN}: Python {wanted()} is required and none is {where} (this is "
            f"{this}, {sys.executable}). Install one from "
            "https://www.python.org/downloads/ and start a new session.\n"
        )
        return failed
    try:
        data = data_dir(a.data_dir)
    except Broken as e:
        sys.stderr.write(f"{PLUGIN}: {e}\n")
        return failed
    if a.action == "run":
        return run(data, rest, a.requirements)
    if a.action == "check":
        return check(data, a.requirements, a.probe)
    try:
        print(install(data, a.requirements, a.probe))
    except Broken as e:
        sys.stderr.write(f"{PLUGIN}: {e}\nRepair with: {repair_line(data)}\n")
        return 1
    if (
        a.requirements.resolve() == REQUIREMENTS
        and tuple(a.probe) == PROBE
        and chosen in {_which(name) for name in HOOK_CANDIDATES} - {None}
    ):
        write_ready_stamp(data, env_dir(data, a.requirements))
    return 0


if __name__ == "__main__":
    sys.exit(main())
