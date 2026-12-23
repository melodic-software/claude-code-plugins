#!/usr/bin/env python3
"""Handoff save-point engine: new / fill / amend / validate / emit / launch / read / chain.

Thin facade re-exporting the vertical-slice modules beside this script so all
existing CLI invocations, imports, and tests keep their exact contract.
Stdlib only; Python 3.10+.
"""

from __future__ import annotations

import sys
from pathlib import Path

_scripts_dir = str(Path(__file__).resolve().parent)
if _scripts_dir not in sys.path:
    sys.path.insert(0, _scripts_dir)

import handoff_chain as _handoff_chain  # noqa: E402
import handoff_fit as _handoff_fit  # noqa: E402
import io_streams as _io_streams  # noqa: E402
import save_point_amend as _amend  # noqa: E402
import save_point_amend_ops as _amend_ops  # noqa: E402
import save_point_chain as _chain  # noqa: E402
import save_point_cli as _cli  # noqa: E402
import save_point_doc as _doc  # noqa: E402
import save_point_emit as _emit  # noqa: E402
import save_point_entries as _entries  # noqa: E402
import save_point_fill as _fill_mod  # noqa: E402
import save_point_launch as _launch  # noqa: E402
import save_point_new as _new  # noqa: E402
import save_point_rails as _rails  # noqa: E402
import save_point_retire as _retire  # noqa: E402
import save_point_schema as _schema  # noqa: E402
import save_point_skeleton_3 as _skeleton_3  # noqa: E402
import save_point_skeleton_common as _skeleton_common  # noqa: E402
import save_point_standing as _standing  # noqa: E402
import save_point_validate as _validate  # noqa: E402
import save_point_validate_carry as _validate_carry  # noqa: E402
import save_point_validate_checks as _validate_checks  # noqa: E402
import save_point_validate_shape3 as _validate_shape3  # noqa: E402

HANDOFF_SHAPE = 5
CHECKS = 3

_REEXPORT_MODULES = (
    _handoff_chain,
    _handoff_fit,
    _io_streams,
    _schema,
    _doc,
    _chain,
    _standing,
    _entries,
    _retire,
    _rails,
    _validate_checks,
    _validate_carry,
    _validate_shape3,
    _validate,
    _launch,
    _emit,
    _fill_mod,
    _amend_ops,
    _amend,
    _skeleton_common,
    _skeleton_3,
    _new,
    _cli,
)

for _module in _REEXPORT_MODULES:
    for _name, _value in vars(_module).items():
        if not _name.startswith("_") and _name not in ("HANDOFF_SHAPE", "CHECKS"):
            globals()[_name] = _value

CheckKind = _doc.CheckKind
Doc = _doc.Doc
Entry = _doc.Entry
Finding = _doc.Finding
Findings = _doc.Findings
HandoffChainMeta = _chain.HandoffChainMeta
UNPARSABLE_SHAPE = _doc.UNPARSABLE_SHAPE

build_parser = _cli.build_parser
build_skeleton = _skeleton_common.build_skeleton
build_skeleton_3 = _skeleton_3.build_skeleton_3
cmd_amend = _amend.cmd_amend
cmd_chain = _emit.cmd_chain
cmd_emit = _emit.cmd_emit
cmd_fill = _fill_mod.cmd_fill
cmd_launch = _launch.cmd_launch
cmd_memory_root = _new.cmd_memory_root
cmd_new = _new.cmd_new
cmd_read = _emit.cmd_read
cmd_validate = _validate.cmd_validate
handoff_chain_meta = _chain.handoff_chain_meta
hop_file_text = _skeleton_common.hop_file_text
index_rel = _standing.index_rel
legacy_chain = _chain.legacy_chain
main = _cli.main
origin_identity = _chain.origin_identity
parse_doc = _doc.parse_doc
parse_entries = _doc.parse_entries
validate_doc = _validate.validate_doc

_fill = _schema._fill
_launch_command = _launch._launch_command
_mobile_prompt = _emit._mobile_prompt
_size_finding = _retire._size_finding
_size_parts = _retire._size_parts

if __name__ == "__main__":
    sys.exit(main())
