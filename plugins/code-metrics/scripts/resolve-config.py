#!/usr/bin/env python3
from __future__ import annotations

import argparse
import copy
import importlib.util
import json
import os
import re
import subprocess
import sys
from collections.abc import Callable
from pathlib import Path
from typing import Any, cast


class ConfigTypeError(ValueError):
    pass


SCRIPT_DIR = Path(__file__).resolve().parent
LAYER_NAMES = ("userConfig", "team", "local")
SURFACE = "code-metrics"


def _module(name: str) -> Any:
    spec = importlib.util.spec_from_file_location(name, SCRIPT_DIR / f"{name}.py")
    if spec is None or spec.loader is None:
        raise ImportError(f"cannot load {name}.py from {SCRIPT_DIR}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


yaml_subset = _module("yaml_subset")
pathglob = _module("pathglob")
python_floor = _module("python_floor")

CONTROL = re.compile(r"[\n\r\t]")
LANGUAGE_ID = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*")
STRING_LISTS = {"suppressions.correctness_rules"}


def _reserved(key: str) -> bool:
    return key.startswith("_") or key == "thresholds"


def _load_layer(path: str, warnings: list[str]) -> dict[str, Any] | None:
    try:
        value = yaml_subset.load(path)
        if value is not None and not isinstance(value, dict):
            raise yaml_subset.YamlSubsetError(1, "the top level must be a mapping")
    except yaml_subset.YamlSubsetError as exc:
        warnings.append(f"{path}: outside the YAML subset ({exc}); layer ignored")
        return None
    return value or {}


_MISSING = object()


def _lookup(node: Any, parts: list[str]) -> Any:
    for part in parts:
        if not isinstance(node, dict) or part not in node:
            return _MISSING
        node = node[part]
    return node


def _is_number(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _invalid_glob(glob: Any) -> str | None:
    try:
        re.compile(pathglob.translate(str(glob)))
    except re.error as exc:
        return f"{str(glob)!r} is not a usable glob ({exc})"
    return None


def _invalid(
    key: str, value: Any, defaults: dict[str, Any], threshold_keys: set[str]
) -> str | None:
    parts = key.split(".")
    scalars = value if isinstance(value, list) else [value]
    if CONTROL.search(key) or any(
        isinstance(item, str) and CONTROL.search(item) for item in scalars
    ):
        return (
            "a control character (newline, carriage return or tab) would break "
            "the resolver's line-oriented output"
        )
    if key in threshold_keys and not (value is None or _is_number(value)):
        return "a reference must be a number or null"
    if (
        parts[0] == "languages"
        and len(parts) > 1
        and not LANGUAGE_ID.fullmatch(parts[1])
    ):
        return "a language id must be lowercase kebab-case"
    language_node = parts[0] == "languages" and (
        len(parts) == 2 or (len(parts) == 3 and parts[2] == "collectors")
    )
    if language_node and value is not None:
        return "must be a mapping"
    default = _lookup(defaults, parts)
    if isinstance(default, dict):
        return "must be a mapping"
    collectors = (
        len(parts) == 4 and parts[0] == "languages" and parts[2] == "collectors"
    )
    if (isinstance(default, list) or collectors) and not (
        value is None or isinstance(value, list)
    ):
        return "must be a list or null"
    if (
        key in STRING_LISTS
        and isinstance(value, list)
        and not all(isinstance(item, str) for item in value)
    ):
        return "every item must be a string"
    if key == "scope.exclude" and isinstance(value, list):
        for glob in value:
            error = _invalid_glob(glob)
            if error is not None:
                return error
    return None


def _drop(node: dict[str, Any], key: str) -> None:
    node.pop(key, None)
    for name, child in node.items():
        if isinstance(child, dict) and key.startswith(f"{name}."):
            _drop(child, key[len(name) + 1 :])


def _reset(
    config: dict[str, Any],
    defaults: dict[str, Any],
    parts: list[str],
    layers: dict[str, str],
) -> None:
    default = _lookup(defaults, parts)
    parent: Any = config
    for part in parts[:-1]:
        child = parent.get(part)
        if not isinstance(child, dict):
            if default is _MISSING:
                break
            child = parent[part] = {}
        parent = child
    else:
        if default is _MISSING:
            parent.pop(parts[-1], None)
        else:
            parent[parts[-1]] = copy.deepcopy(default)
    dotted = ".".join(parts)
    for key in [k for k in layers if k == dotted or k.startswith(dotted + ".")]:
        del layers[key]


def merge(
    base: Any, override: Any, layer: str, prefix: str, layers: dict[str, str]
) -> Any:
    if isinstance(base, dict) and isinstance(override, dict):
        result = dict(base)
        for key, value in override.items():
            dotted = f"{prefix}.{key}" if prefix else key
            result[key] = merge(base.get(key), value, layer, dotted, layers)
        return result
    layers[prefix] = layer
    return override


def _walk(node: Any, prefix: str, out: dict[str, Any]) -> None:
    if isinstance(node, dict):
        for key, value in node.items():
            _walk(value, f"{prefix}.{key}" if prefix else key, out)
    else:
        out[prefix] = node


def repo_root() -> str:
    git_exe = python_floor.find_git()
    if git_exe:
        try:
            out = subprocess.run(  # noqa: S603  # false-positive: no shell, the arguments are fixed and find_git names the program
                [git_exe, "rev-parse", "--show-toplevel"],
                capture_output=True,
                text=True,
                check=False,
            )
            if out.returncode == 0 and out.stdout.strip():
                return out.stdout.strip().replace("\\", "/")
        except OSError:
            pass
    return str(Path.cwd()).replace("\\", "/")


def org_record_paths(rows: str) -> dict[str, str]:
    fields = (row.split("\t") for row in rows.splitlines())
    return {language: path for language, path, _ in fields}


AUTOMATION_ECO_MARKER = "/automation.json#conventions.ecosystems."


def _as_str_dict(value: object) -> dict[str, Any] | None:
    if not isinstance(value, dict):
        return None
    mapping = cast(dict[object, object], value)
    return {key: item for key, item in mapping.items() if isinstance(key, str)}


def _read_automation_ecosystems(
    root: str, warnings: list[str] | None = None
) -> dict[str, Any]:
    auto_path = Path(root) / "automation.json"
    if not auto_path.is_file():
        return {}
    try:
        parsed: object = json.loads(auto_path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        message = f"{root}/automation.json: not read ({error}); its conventions.ecosystems records are ignored"
        if warnings is not None and message not in warnings:
            warnings.append(message)
        return {}
    top = _as_str_dict(parsed)
    if top is None:
        return {}
    conventions = _as_str_dict(top.get("conventions"))
    if conventions is None:
        return {}
    ecosystems = _as_str_dict(conventions.get("ecosystems"))
    return ecosystems if ecosystems is not None else {}


def _load_automation_ecosystem(path: str, warnings: list[str]) -> dict[str, Any] | None:
    root, _, language = path.partition(AUTOMATION_ECO_MARKER)
    ecosystems = _read_automation_ecosystems(root)
    record: object = ecosystems.get(language)
    if record is None:
        return None
    parsed = _as_str_dict(record)
    if parsed is None:
        warnings.append(f"{path}: expected a mapping; layer ignored")
        return None
    return parsed


def ecosystem_layer_paths(
    home: str,
    root: str,
    language: str,
    org_records: dict[str, str],
    warnings: list[str],
) -> list[tuple[str, str]]:
    env_cfg = os.environ.get("CLAUDE_CONFIG_DIR")
    default_home = os.environ.get("HOME") or str(Path.home())
    user_config_dir = (
        Path(env_cfg) if env_cfg and home == default_home else Path(home) / ".claude"
    )
    paths = [
        (
            "user-global",
            str(user_config_dir / "ecosystems" / f"{language}.yaml"),
        ),
    ]
    if language in org_records:
        paths.append(("org", org_records[language]))
    auto_ecos = _read_automation_ecosystems(root, warnings)
    if language in auto_ecos:
        paths.append(("team", f"{root}{AUTOMATION_ECO_MARKER}{language}"))
        local_new = f"{root}/docs/conventions/ecosystems/{language}.local.yaml"
        local_old = f"{root}/.claude/ecosystems/{language}.local.yaml"
        if Path(local_new).is_file() and Path(local_old).is_file():
            warnings.append(
                f"{local_new} and {local_old} both exist; using {local_new}"
            )
        paths.append(("local", local_new if Path(local_new).is_file() else local_old))
        return paths
    for layer, name in (
        ("team", f"{language}.yaml"),
        ("local", f"{language}.local.yaml"),
    ):
        new = f"{root}/docs/conventions/ecosystems/{name}"
        old = f"{root}/.claude/ecosystems/{name}"
        if Path(new).is_file() and Path(old).is_file():
            warnings.append(f"{new} and {old} both exist; using {new}")
        paths.append((layer, new if Path(new).is_file() else old))
    return paths


USER_OPTION = "config_file"


def user_file(raw: str | None, home: str, warnings: list[str]) -> str | None:
    value = (raw or "").strip()
    if not value or value.startswith("${user_config."):
        return None
    if value.startswith("~/"):
        value = str(Path(home) / value[2:])
    if not Path(value).is_absolute():
        warnings.append(
            f"the {USER_OPTION} option {value!r} is not an absolute path; the "
            "userConfig layer is skipped, so set an absolute path in /config"
        )
        return None
    return value


def _surface_file(root: str, filename: str) -> str:
    config_path = Path(root) / "config" / filename
    if config_path.is_file():
        return str(config_path)
    return str(Path(root) / "docs" / "conventions" / filename)


def surface_layer_paths(
    home: str,
    root: str,
    warnings: list[str],
    user_option: str | None,
) -> list[tuple[str, str]]:
    user = user_file(user_option, home, warnings)
    layers: list[tuple[str, str]] = []
    if user is not None:
        layers.append(("userConfig", user))
    layers.append(("team", _surface_file(root, f"{SURFACE}.yaml")))
    layers.append(("local", _surface_file(root, f"{SURFACE}.local.yaml")))
    return layers


def _sanitize_override(
    override: dict[str, Any],
    defaults: dict[str, Any],
    threshold_keys: set[str],
    path: str,
    warnings: list[str],
) -> tuple[dict[str, Any], list[list[str]]]:
    warnings.extend(
        f"{path}: key {key!r} is reserved and ignored"
        for key in override
        if _reserved(key)
    )
    cleaned = {k: v for k, v in override.items() if not _reserved(k)}
    leaves: dict[str, Any] = {}
    _walk(cleaned, "", leaves)
    dropped: list[list[str]] = []
    for key, value in leaves.items():
        reason = _invalid(key, value, defaults, threshold_keys)
        if reason is None:
            continue
        warnings.append(
            f"{path}: {key} = {value!r}: {reason}; this layer's value is "
            "dropped and the key resolves from a higher layer or the bundled default"
        )
        _drop(cleaned, key)
        dropped.append(key.split("."))
    return cleaned, dropped


def _prune_collectors_by_ladder(
    config: dict[str, Any], ladder_path: str, warnings: list[str]
) -> None:
    known: set[tuple[str, str, str]] = set()
    with Path(ladder_path).open(encoding="utf-8") as handle:
        for raw in handle:
            if raw.startswith("#") or not raw.strip():
                continue
            parts = raw.rstrip("\n").split("\t")
            if len(parts) >= 3:
                known.add((parts[0], parts[1], parts[2]))
    for language, language_cfg in (config.get("languages") or {}).items():
        collectors = (language_cfg or {}).get("collectors") or {}
        for measure, tools in list(collectors.items()):
            if not isinstance(tools, list):
                warnings.append(
                    f"languages.{language}.collectors.{measure}: expected a list; ignored"
                )
                del collectors[measure]
                continue
            kept: list[str] = []
            for tool in tools:
                if (language, measure, str(tool)) in known or (
                    language,
                    "*",
                    str(tool),
                ) in known:
                    kept.append(str(tool))
                else:
                    warnings.append(
                        f"languages.{language}.collectors.{measure}: {tool!r} is not in the ladder for {language}/{measure}; dropped"
                    )
            collectors[measure] = kept


def _resolve_ecosystems(
    config: dict[str, Any],
    ecosystem_paths: Callable[[str], list[tuple[str, str]]] | None,
    files_read: list[str],
    warnings: list[str],
) -> dict[str, Any]:
    ecosystems: dict[str, Any] = {}
    if not ecosystem_paths:
        return ecosystems
    listed = [
        language
        for language in (config.get("languages") or {})
        if LANGUAGE_ID.fullmatch(str(language))
    ]
    for language in listed:
        eco: dict[str, Any] = {}
        eco_layers: dict[str, str] = {}
        for layer, path in ecosystem_paths(language):
            if AUTOMATION_ECO_MARKER in path:
                override = _load_automation_ecosystem(path, warnings)
            else:
                if not Path(path).is_file():
                    continue
                override = _load_layer(path, warnings)
            if override is None:
                continue
            eco = merge(eco, override, layer, "", eco_layers)
            files_read.append(path.replace("\\", "/"))
        if not eco:
            continue
        globs = eco.get("globs")
        enabled = eco.get("enabled", True)
        ecosystems[language] = {
            "globs": [str(g) for g in globs] if isinstance(globs, list) else None,
            "enabled": bool(enabled) if enabled is not None else True,
            "layer": eco_layers.get("globs") or eco_layers.get("enabled") or "team",
        }
    return ecosystems


def resolve(
    defaults_path: str,
    layer_files: list[tuple[str, str]],
    ecosystem_paths: Callable[[str], list[tuple[str, str]]] | None,
    ladder_path: str | None,
    warnings: list[str] | None = None,
) -> dict[str, Any]:
    with Path(defaults_path).open(encoding="utf-8") as handle:
        config: Any = json.load(handle)
    defaults = copy.deepcopy(config)
    threshold_keys = {
        str(entry.get("config_key"))
        for entry in defaults.get("thresholds") or []
        if entry.get("config_key")
    }
    layers: dict[str, str] = {}
    files_read: list[str] = []
    warnings = [] if warnings is None else warnings
    for layer, path in layer_files:
        if not Path(path).is_file():
            continue
        override = _load_layer(path, warnings)
        if override is None:
            continue
        cleaned, dropped = _sanitize_override(
            override, defaults, threshold_keys, path, warnings
        )
        for parts in dropped:
            _reset(config, defaults, parts, layers)
        config = merge(config, cleaned, layer, "", layers)
        files_read.append(path.replace("\\", "/"))
    if ladder_path:
        _prune_collectors_by_ladder(config, ladder_path, warnings)
    ecosystems = _resolve_ecosystems(config, ecosystem_paths, files_read, warnings)
    flat: dict[str, Any] = {}
    _walk({k: v for k, v in config.items() if not _reserved(k)}, "", flat)
    provenance = {
        key: {"value": value, "layer": layers.get(key, "bundled default")}
        for key, value in flat.items()
    }
    config["_layers"] = layers
    config["_provenance"] = provenance
    config["_files"] = files_read
    config["_ecosystems"] = ecosystems
    config["_warnings"] = warnings
    return config


def _field(config: dict[str, Any], key: str, value: Any, tabs: bool = False) -> str:
    text = str(value)
    bad = [
        name
        for ch, name in (("\n", "newline"), ("\r", "carriage return"))
        if ch in text
    ]
    if tabs and "\t" in text:
        bad.append("tab")
    if not bad:
        return text
    layer = (config.get("_layers") or {}).get(key)
    where = f" (layer {layer})" if layer else ""
    raise ConfigTypeError(
        f"{key}{where} must not contain a {' or '.join(bad)}: the resolver's "
        f"output is line oriented, so {text!r} would reach the dispatcher as "
        "more than one directive"
    )


def dispatch_args(config: dict[str, Any]) -> list[str]:
    lines: list[str] = []
    scope = config.get("scope") or {}
    default = scope.get("default")
    if default == "all":
        lines.append(f"--scope-default {default}")
    base = scope.get("base")
    if isinstance(base, str) and base.strip() and base != "auto":
        lines.append(f"--scope-base {_field(config, 'scope.base', base.strip())}")
    languages = config.get("languages") or {}
    ecosystems = config.get("_ecosystems") or {}
    for language in sorted(set(languages) | set(ecosystems)):
        eco = ecosystems.get(language) or {}
        plugin_enabled = (languages.get(language) or {}).get("enabled", True)
        enabled = eco.get("enabled", True)
        name = _field(config, "languages.<language>", language)
        if plugin_enabled is False or enabled is False:
            lines.append(f"--disable-language {name}")
            continue
        if eco.get("globs"):
            globs = ",".join(
                _field(config, f"ecosystems.{name}.globs", glob)
                for glob in eco["globs"]
            )
            lines.append(f"--language-globs {name}={globs}")
    return lines


def ladder_overrides(config: dict[str, Any]) -> list[str]:
    lines: list[str] = []
    for language, language_cfg in sorted((config.get("languages") or {}).items()):
        name = _field(config, "languages.<language>", language, tabs=True)
        for measure, tools in sorted(
            ((language_cfg or {}).get("collectors") or {}).items()
        ):
            key = f"languages.{name}.collectors.<measure>"
            column = _field(config, key, measure, tabs=True)
            if not tools:
                lines.append(f"{name}\t{column}\tnone")
                continue
            lines.extend(
                f"{name}\t{column}\t{_field(config, key, tool, tabs=True)}"
                for tool in tools
            )
    return lines


def _require_list(config: dict[str, Any], key: str, value: Any, noun: str) -> None:
    if value is None or isinstance(value, list):
        return
    layer = (config.get("_layers") or {}).get(key, "bundled default")
    raise ConfigTypeError(
        f"{key} (layer {layer}) must be a list of {noun} or null, "
        f"got {type(value).__name__} {value!r}"
    )


def excludes(config: dict[str, Any]) -> list[str]:
    patterns = (config.get("scope") or {}).get("exclude")
    _require_list(config, "scope.exclude", patterns, "globs")
    return [
        _field(config, "scope.exclude", p) for p in patterns or [] if str(p).strip()
    ]


def registries(config: dict[str, Any]) -> list[str]:
    scope_list = (config.get("scope") or {}).get("registries")
    dup_list = (config.get("duplication") or {}).get("registries")
    for key, value in (
        ("scope.registries", scope_list),
        ("duplication.registries", dup_list),
    ):
        _require_list(config, key, value, "registry paths")
    chosen, key = (scope_list, "scope.registries")
    if not chosen:
        chosen, key = (dup_list or [], "duplication.registries")
    return [_field(config, key, p) for p in chosen if str(p).strip()]


def emit_or_fail(config: dict[str, Any], fmt: str) -> int:
    try:
        emit(config, fmt)
    except ConfigTypeError as exc:
        print(f"resolve-config.py: {exc}", file=sys.stderr)
        return 2
    return 0


LINE_FORMATS = {
    "dispatch-args": dispatch_args,
    "ladder-overrides": ladder_overrides,
    "excludes": excludes,
    "registries": registries,
}


def emit(config: dict[str, Any], fmt: str) -> None:
    build = LINE_FORMATS.get(fmt)
    if build is None:
        print(json.dumps(config, indent=2))
        return
    sys.stdout.write("".join(line + "\n" for line in build(config)))


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(
        prog="resolve-config.py",
        description="Resolve the plugin's configuration; reference/config.md describes the layers.",
        epilog="Exit 0 on success, warnings included; 2 for a usage error, or for a --from-json "
        "document whose line-oriented field would break its line.",
    )
    parser.add_argument(
        "layers",
        nargs="*",
        help="user, team and local YAML files, in that order, in place of the discovered ones",
    )
    parser.add_argument(
        "--defaults",
        default=str(SCRIPT_DIR / "config-defaults.json"),
        help="bundled defaults (default: config-defaults.json beside this script)",
    )
    parser.add_argument(
        "--ladder",
        help="validate languages.<language>.collectors.<measure> names against this ladder",
    )
    parser.add_argument(
        "--home",
        default=None,
        help="folder of the user's own files (default: $HOME)",
    )
    parser.add_argument(
        "--repo-root",
        help="default: the git top level, else the working directory",
    )
    parser.add_argument(
        "--user-file",
        help="the config_file option's value: the userConfig layer's file; empty is unset",
    )
    parser.add_argument(
        "--org-records",
        default="",
        type=org_record_paths,
        help="rows that reference/ecosystem-org-record.sh prints; empty: no organization layer",
    )
    parser.add_argument(
        "--from-json",
        help="skip resolution and derive the format from a document this script printed earlier",
    )
    parser.add_argument(
        "--format",
        choices=("json", *LINE_FORMATS),
        default="json",
        help="json (default): every key, plus _layers, _provenance, _files, _ecosystems and "
        "_warnings; dispatch-args: one dispatcher option per line; ladder-overrides: "
        "language<TAB>measure<TAB>tool rows; excludes: one scope.exclude glob per line; "
        "registries: one sanctioned-replication registry path per line",
    )
    args = parser.parse_args(argv)
    if args.from_json:
        try:
            with Path(args.from_json).open(encoding="utf-8") as handle:
                config = json.load(handle)
        except (OSError, json.JSONDecodeError) as exc:
            print(f"resolve-config.py: {args.from_json}: {exc}", file=sys.stderr)
            return 2
        return emit_or_fail(config, args.format)
    if len(args.layers) > 3:
        print(
            "resolve-config.py: at most three positional layer files (user, team, local)",
            file=sys.stderr,
        )
        return 2
    root = (args.repo_root or repo_root()).replace("\\", "/")
    warnings: list[str] = []
    home = args.home or os.environ.get("HOME") or str(Path.home())
    if args.layers:
        layer_files = [(LAYER_NAMES[i], path) for i, path in enumerate(args.layers)]
        for _, path in layer_files:
            if not Path(path).is_file():
                print(
                    f"resolve-config.py: layer file does not exist: {path}",
                    file=sys.stderr,
                )
                return 2
    else:
        layer_files = surface_layer_paths(home, root, warnings, args.user_file)

    def discovered(language: str) -> list[tuple[str, str]]:
        return ecosystem_layer_paths(home, root, language, args.org_records, warnings)

    ecosystem_paths = None if args.layers else discovered
    try:
        config = resolve(
            args.defaults, layer_files, ecosystem_paths, args.ladder, warnings
        )
    except OSError as exc:
        print(f"resolve-config.py: {exc}", file=sys.stderr)
        return 2
    for warning in config.get("_warnings", []):
        print(f"resolve-config.py: warning: {warning}", file=sys.stderr)
    return emit_or_fail(config, args.format)


if __name__ == "__main__":
    python_floor.require_python("resolve-config.py")
    sys.exit(main(sys.argv[1:]))
