"""Export table populating the session.py compatibility facade."""

from __future__ import annotations

import hashlib
import zipfile
from typing import Any

from session_lib import constants, inputs, media, runtime, text, validation

_PUBLIC_RUNTIME_NAMES = (
    "HERE",
    "SCHEMA_DIR",
    "detached",
    "liveserve",
    "question_shape",
    "replace_into",
    "schema",
    "write_private",
)

_PUBLIC_MEDIA_NAMES = (
    "ARCHIVE_KINDS",
    "GUEST_KINDS",
    "OOXML_KINDS",
    "OPENDOC_KINDS",
    "UPLOAD_KINDS",
    "_archive_ok",
    "_mark_from_internet",
)

_PUBLIC_TEXT_NAMES = (
    "_visible",
    "card_ref",
    "clip",
    "initials",
    "iso",
    "mention_texts",
    "one_line",
    "ref_author",
    "sha256",
    "tokenize",
)

_PUBLIC_INPUT_NAMES = (
    "_guest_questions",
    "_settings_patch",
    "prototype_tiers",
)

_PUBLIC_VALIDATION_NAMES = (
    "_attaching",
    "_live_folder",
    "_live_path_error",
    "_shows_as_image",
    "cross_field_errors",
    "document_error",
    "ops_error",
    "state_error",
    "wire_error",
)


def build_public_exports() -> dict[str, Any]:
    """Assemble every constant, helper, and module reference re-exported by session.py."""
    exports: dict[str, Any] = {
        "hashlib": hashlib,
        "zipfile": zipfile,
        "DomainError": constants.DomainError,
        "Ids": constants.Ids,
    }
    exports.update(
        {
            name: value
            for name, value in vars(constants).items()
            if name.isupper() or name == "_WINDOWS"
        }
    )
    for module, names in (
        (runtime, _PUBLIC_RUNTIME_NAMES),
        (media, _PUBLIC_MEDIA_NAMES),
        (text, _PUBLIC_TEXT_NAMES),
        (inputs, _PUBLIC_INPUT_NAMES),
        (validation, _PUBLIC_VALIDATION_NAMES),
    ):
        for name in names:
            exports[name] = getattr(module, name)
    return exports
