"""Assembled _Context class composing all vertical-slice context mixins."""

from __future__ import annotations

from dataclasses import dataclass

from babysit_postmerge_ctx_checks import _ContextChecksMixin
from babysit_postmerge_ctx_core import _ContextCore
from babysit_postmerge_ctx_lane import _ContextLaneMixin
from babysit_postmerge_ctx_quarantine import _ContextQuarantineMixin
from babysit_postmerge_ctx_runs import _ContextRunsMixin


@dataclass
class _Context(
    _ContextLaneMixin,
    _ContextQuarantineMixin,
    _ContextChecksMixin,
    _ContextRunsMixin,
    _ContextCore,
):
    """Per-check cache and GitHub/git evaluation context for post-merge checks."""


__all__ = ["_Context"]
