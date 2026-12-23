"""Assembled Reader class composing all vertical-slice reader mixins."""

from __future__ import annotations

from dataclasses import dataclass

from babysit_verify_evidence_incremental import _ReaderIncrementalMixin
from babysit_verify_evidence_index import _ReaderIndexMixin
from babysit_verify_evidence_judge import _ReaderJudgeMixin
from babysit_verify_evidence_listing import _ReaderListingMixin
from babysit_verify_evidence_pass_check import _ReaderPassCheckMixin
from babysit_verify_evidence_reader_core import _ReaderCore
from babysit_verify_evidence_records import _ReaderRecordsMixin
from babysit_verify_evidence_siblings import _ReaderSiblingsMixin
from babysit_verify_evidence_spec_read import _ReaderSpecReadMixin
from babysit_verify_evidence_spec_trust import _ReaderSpecTrustMixin
from babysit_verify_evidence_supersede import _ReaderSupersedeMixin


@dataclass
class Reader(
    _ReaderPassCheckMixin,
    _ReaderSupersedeMixin,
    _ReaderSiblingsMixin,
    _ReaderJudgeMixin,
    _ReaderIndexMixin,
    _ReaderSpecTrustMixin,
    _ReaderSpecReadMixin,
    _ReaderRecordsMixin,
    _ReaderIncrementalMixin,
    _ReaderListingMixin,
    _ReaderCore,
):
    """Verifier verdict reader for the pr-merge lane."""


__all__ = ["Reader"]
