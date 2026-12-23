"""A stdlib subset of JSON Schema 2020-12 for the surface's shipped schemas in schema/.

Keywords: type, enum, required, properties, additionalProperties (false or a schema), items,
maxLength, minimum, maximum, minItems, maxItems, oneOf, anyOf, allOf, and $ref to `#/$defs/<name>` or to another shipped schema by $id.
Anything else in a schema is ignored. `first_error` returns the first failure as
`<path>: <message>` (path in `$.a[0].b` form), or None when the instance is valid.
`registry` and `load` take an optional schema directory (default `schema/` here); each
directory keeps its own registry, and a cross-schema $ref resolves in any loaded one. This
directory and `shared/schema/` always load, so a page schema can $ref the shared question shape.
"""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any

SCHEMA_DIR = Path(__file__).resolve().parent / "schema"
SHARED_SCHEMA_DIR = Path(__file__).resolve().parent.parent / "shared" / "schema"
TYPES = {
    "object": lambda v: isinstance(v, dict),
    "array": lambda v: isinstance(v, list),
    "string": lambda v: isinstance(v, str),
    "integer": lambda v: isinstance(v, int) and not isinstance(v, bool),
    "number": lambda v: isinstance(v, (int, float)) and not isinstance(v, bool),
    "boolean": lambda v: isinstance(v, bool),
    "null": lambda v: v is None,
}
_REGISTRIES = {}


def registry(schema_dir=SCHEMA_DIR):
    """Every `*.schema.json` in `schema_dir`, keyed by its $id; loaded once per directory."""
    key = Path(schema_dir).resolve()
    if key not in _REGISTRIES:
        reg = {}
        for path in sorted(key.glob("*.schema.json")):
            s = json.loads(path.read_text(encoding="utf-8"))
            reg[s["$id"]] = s
        _REGISTRIES[key] = reg
    return _REGISTRIES[key]


def load(name, schema_dir=SCHEMA_DIR):
    """The schema `<schema_dir>/<name>.schema.json`."""
    for s in registry(schema_dir).values():
        if s["$id"].rsplit("/", 1)[-1] == name:
            return s
    raise KeyError(name)


def _by_id(sid):
    if not any(sid in reg for reg in _REGISTRIES.values()):
        registry()
        registry(SHARED_SCHEMA_DIR)
    for reg in _REGISTRIES.values():
        if sid in reg:
            return reg[sid]
    raise KeyError(sid)


def _resolve(ref, root):
    base, _, frag = ref.partition("#")
    doc = _by_id(base) if base else root
    node = doc
    for part in [p for p in frag.split("/") if p]:
        node = node[part]
    return node, doc


def _scalar_error(inst: Any, schema: dict[str, Any], path: str) -> str | None:
    types = schema.get("type")
    if types is not None:
        names = [types] if isinstance(types, str) else types
        if not any(TYPES[t](inst) for t in names):
            return f"{path}: expected {' or '.join(names)}, got {type(inst).__name__}"
    if "enum" in schema and inst not in schema["enum"]:
        return f"{path}: {inst!r} is not one of {schema['enum']}"
    if isinstance(inst, str) and len(inst) > schema.get("maxLength", len(inst)):
        return (
            f"{path}: allows at most {schema['maxLength']} characters, has {len(inst)}"
        )
    if isinstance(inst, (int, float)) and not isinstance(inst, bool):
        if inst < schema.get("minimum", inst):
            return f"{path}: must be at least {schema['minimum']}, is {inst}"
        if inst > schema.get("maximum", inst):
            return f"{path}: must be at most {schema['maximum']}, is {inst}"
    return None


def _dict_error(
    inst: dict[str, Any], schema: dict[str, Any], path: str, root: dict[str, Any]
) -> str | None:
    for key in schema.get("required", []):
        if key not in inst:
            return f"{path}: missing required {key!r}"
    props = schema.get("properties", {})
    extra = schema.get("additionalProperties", True)
    for key, val in inst.items():
        sub = f"{path}.{key}"
        if key in props:
            err = first_error(val, props[key], sub, root)
        elif extra is False:
            err = f"{path}: unexpected property {key!r}"
        elif isinstance(extra, dict):
            err = first_error(val, extra, sub, root)
        else:
            err = None
        if err:
            return err
    return None


def _list_error(
    inst: list[Any], schema: dict[str, Any], path: str, root: dict[str, Any]
) -> str | None:
    if len(inst) < schema.get("minItems", 0):
        return f"{path}: needs at least {schema['minItems']} items, has {len(inst)}"
    if len(inst) > schema.get("maxItems", len(inst)):
        return f"{path}: allows at most {schema['maxItems']} items, has {len(inst)}"
    if "items" in schema:
        for i, val in enumerate(inst):
            err = first_error(val, schema["items"], f"{path}[{i}]", root)
            if err:
                return err
    return None


def _combinator_error(
    inst: Any, schema: dict[str, Any], path: str, root: dict[str, Any]
) -> str | None:
    for sub in schema.get("allOf", []):
        err = first_error(inst, sub, path, root)
        if err:
            return err
    if "anyOf" in schema:
        errs = [first_error(inst, sub, path, root) for sub in schema["anyOf"]]
        if all(errs):
            return f"{path}: matches none of anyOf ({'; '.join(errs)})"
    if "oneOf" in schema:
        errs = [first_error(inst, sub, path, root) for sub in schema["oneOf"]]
        hits = errs.count(None)
        if hits != 1:
            why = (
                "; ".join(e for e in errs if e)
                if hits == 0
                else f"{hits} branches match"
            )
            return f"{path}: must match exactly one of oneOf ({why})"
    return None


def first_error(
    inst: Any,
    schema: dict[str, Any],
    path: str = "$",
    root: dict[str, Any] | None = None,
) -> str | None:
    root = root if root is not None else schema
    if "$ref" in schema:
        target, doc = _resolve(schema["$ref"], root)
        err = first_error(inst, target, path, doc)
        if err:
            return err
    err = _scalar_error(inst, schema, path)
    if err:
        return err
    if isinstance(inst, dict):
        err = _dict_error(inst, schema, path, root)
        if err:
            return err
    if isinstance(inst, list):
        err = _list_error(inst, schema, path, root)
        if err:
            return err
    return _combinator_error(inst, schema, path, root)
