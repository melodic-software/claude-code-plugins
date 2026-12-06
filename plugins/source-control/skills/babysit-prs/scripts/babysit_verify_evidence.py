#!/usr/bin/env python3
"""Verifier verdicts for the pr-merge lane.

`.github/workflows/pr-verify.yml` judges each pull request head that passes
PR Require Checks and uploads an artifact named
`pr-verify-<pr>-<head-sha>-<pass|pass-notes|fail>-<ref-digest>` holding
`verdict.json`. `Reader.evidence` decides one pull request at its vetted head,
and `main` exposes the `evidence`, `lane-room`, `capped-close`, `settle`,
`check-code`, and `legacy-fails` CLI subcommands.
"""

from __future__ import annotations

import argparse
import base64
import contextlib
import hashlib
import io
import json
import os
import re
import sys
import tempfile
import time
import urllib.parse
import zipfile
from collections.abc import Callable, Iterable, Iterator, Mapping
from dataclasses import dataclass, field, replace
from datetime import UTC, datetime, timedelta
from email.utils import parsedate_to_datetime
from pathlib import Path
from typing import Any

import babysit_classify
import babysit_gh
import babysit_merge_policy as merge_policy
import babysit_postmerge as postmerge
import babysit_run_cache as run_cache
import babysit_util
import babysit_verify_evidence_capped_close as _capped_close
import babysit_verify_evidence_capped_plan as _capped_plan
import babysit_verify_evidence_capped_text as _capped_text
import babysit_verify_evidence_cli as _cli
import babysit_verify_evidence_constants as _constants
import babysit_verify_evidence_exemption as _exemption
import babysit_verify_evidence_incremental as _incremental
import babysit_verify_evidence_index as _index
import babysit_verify_evidence_judge as _judge
import babysit_verify_evidence_lane as _lane
import babysit_verify_evidence_legacy_build as _legacy_build
import babysit_verify_evidence_listing as _listing
import babysit_verify_evidence_models as _models
import babysit_verify_evidence_pacer as _pacer
import babysit_verify_evidence_pass_check as _pass_check
import babysit_verify_evidence_reader as _reader
import babysit_verify_evidence_reader_core as _reader_core
import babysit_verify_evidence_records as _records
import babysit_verify_evidence_siblings as _siblings
import babysit_verify_evidence_spec_read as _spec_read
import babysit_verify_evidence_spec_trust as _spec_trust
import babysit_verify_evidence_split_child as _split_child
import babysit_verify_evidence_supersede as _supersede
import babysit_verify_evidence_trust_admission as _trust_admission
import babysit_verify_evidence_trust_rules as _trust_rules

_EXTERNAL_MODULES = (
    Any,
    Callable,
    Iterable,
    Iterator,
    Mapping,
    Path,
    UTC,
    argparse,
    base64,
    contextlib,
    dataclass,
    datetime,
    field,
    hashlib,
    io,
    json,
    merge_policy,
    os,
    parsedate_to_datetime,
    postmerge,
    re,
    replace,
    run_cache,
    sys,
    tempfile,
    time,
    timedelta,
    urllib,
    zipfile,
)

_REEXPORT_MAP = (
    (
        babysit_classify,
        "is_dependency_author",
    ),
    (
        babysit_gh,
        "READ_FLOOR_REFUSAL READ_FLOOR_WAIT_ENV RUN_SEARCH_CAP fetch_paginated_api "
        "flatten_paginated_items forget_read_floor gh_api_with_headers gh_http_status "
        "pull_request_commits_once read_floor_refusals read_floor_wait_seconds "
        "single_attempt split_created_window",
    ),
    (
        babysit_util,
        "is_json_array is_json_object json_array json_object",
    ),
)

_SLICES = (
    _constants,
    _models,
    _trust_admission,
    _split_child,
    _trust_rules,
    _reader_core,
    _listing,
    _incremental,
    _records,
    _spec_read,
    _spec_trust,
    _index,
    _judge,
    _siblings,
    _supersede,
    _pass_check,
    _reader,
    _lane,
    _capped_text,
    _capped_plan,
    _capped_close,
    _pacer,
    _legacy_build,
    _exemption,
    _cli,
)

for _mod, _names in _REEXPORT_MAP:
    for _name in _names.split():
        globals()[_name] = getattr(_mod, _name)

for _slice in _SLICES:
    for _name in _slice.__all__:
        globals()[_name] = getattr(_slice, _name)


def _capped_close_reader(
    args: argparse.Namespace,
    config: merge_policy.PipelineConfig,
    now: datetime | None,
) -> _reader.Reader:
    return _exemption.configured_reader(
        args.repo, args.branch, config, now=now, listing_max_age=None
    )


def _configure_evidence_reader(
    reader: _reader.Reader, config: merge_policy.PipelineConfig
) -> None:
    reader.configure(config)


if __name__ == "__main__":
    sys.modules.setdefault("babysit_verify_evidence", sys.modules[__name__])
    sys.exit(_cli.main())
