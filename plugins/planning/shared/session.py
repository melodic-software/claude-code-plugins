"""Domain rules of one shared interview session, over schema/state.schema.json.

Facade composing vertical-slice modules under session_lib/ while preserving every
public and tested module symbol on ``session``.
"""

from __future__ import annotations

from session_lib.admin import AdminMixin
from session_lib.answers import AnswersMixin
from session_lib.cards import CardsMixin
from session_lib.constants import DomainError, Ids
from session_lib.core import SessionCoreMixin
from session_lib.decisions import DecisionsMixin
from session_lib.digest import DigestMixin
from session_lib.digest_outcomes import DigestOutcomesMixin
from session_lib.discussions import DiscussionsMixin
from session_lib.facade_exports import build_public_exports
from session_lib.live import LivePrototypesMixin
from session_lib.merge import MergeMixin
from session_lib.notifications import NotificationsMixin
from session_lib.ops import OpsMixin
from session_lib.ops_rounds import OpsRoundsMixin
from session_lib.people import PeopleMixin
from session_lib.people_profiles import PeopleProfilesMixin
from session_lib.people_proposals import PeopleProposalsMixin
from session_lib.proposals_chat import ProposalsChatMixin
from session_lib.question_parse import QuestionParseMixin
from session_lib.reports import ReportsMixin
from session_lib.requests import RequestsMixin
from session_lib.results import ResultsMixin
from session_lib.rounds import RoundsMixin
from session_lib.runtime import bind_facade
from session_lib.uploads import UploadsMixin
from session_lib.uploads_transfer import UploadsTransferMixin
from session_lib.views import ViewsMixin
from session_lib.views_presence import ViewsPresenceMixin
from session_lib.views_snapshot import ViewsSnapshotMixin
from session_lib.voting import VotingMixin


class Session(
    SessionCoreMixin,
    PeopleMixin,
    PeopleProfilesMixin,
    MergeMixin,
    PeopleProposalsMixin,
    RoundsMixin,
    QuestionParseMixin,
    CardsMixin,
    AnswersMixin,
    VotingMixin,
    DecisionsMixin,
    ProposalsChatMixin,
    LivePrototypesMixin,
    DiscussionsMixin,
    RequestsMixin,
    ResultsMixin,
    UploadsMixin,
    UploadsTransferMixin,
    ReportsMixin,
    AdminMixin,
    NotificationsMixin,
    DigestMixin,
    DigestOutcomesMixin,
    OpsMixin,
    OpsRoundsMixin,
    ViewsMixin,
    ViewsSnapshotMixin,
    ViewsPresenceMixin,
):
    """One shared interview session: parsed state under one lock with injected clock and ids."""


_EXPORTS = build_public_exports()
globals().update(_EXPORTS)
__all__ = ["DomainError", "Ids", "Session"]
__all__.extend(name for name in sorted(_EXPORTS) if name not in __all__)

bind_facade(globals())
