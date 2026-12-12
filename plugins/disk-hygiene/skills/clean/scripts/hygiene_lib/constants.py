"""Shared constants, error type, and operator notes for the disk-hygiene engine."""

from __future__ import annotations

import re
import sys
from pathlib import Path

_LIB_DIR = Path(__file__).resolve().parents[4] / "lib"
if str(_LIB_DIR) not in sys.path:
    sys.path.insert(0, str(_LIB_DIR))

import engine_grammar  # noqa: E402
import policy_cascade  # noqa: E402

MIN_PYTHON = (3, 11)
SCHEMA_VERSION = 1
ENGINE_ID = "disk-hygiene-python-1"
OVERLAY_VERSIONS = (1, 2)
RULE_MIN_AGE_BASES = ("mtime", "atime", "ctime")
ELEVATION_VALUES = ("never", "uac-prompt")
TEAM_POLICY_NAME = "disk-hygiene.yaml"
PERSONAL_POLICY_NAME = "disk-hygiene.local.yaml"
POLICY_FILE_OPTION = "policy_file"
DEFAULT_CONVENTION_HOME = ("docs", "conventions")
CONVENTION_HOME_MARKERS = (
    "<!-- BEGIN GENERATED: convention-home -->",
    "<!-- END GENERATED: convention-home -->",
)
CONVENTION_HOME_SEGMENT = re.compile(r"[A-Za-z0-9._-]+")
MAX_SNAPSHOT_ENTRIES = 250_000
SCAN_PROGRESS_INTERVAL = 25_000
TEMP_ZONE_ENTRY_CAP = 100_000
TIERS = engine_grammar.TIERS
TIER_RANK = {"low": 0, "medium": 1, "high": 2}
VCS_NAMES = {".git", ".hg", ".svn"}
GIT_METADATA_NAME = ".git"
VCS_EVIDENCE_GATE_NAMES = (
    "git-status-porcelain-empty",
    "all-local-heads-on-remote",
    "all-stashes-duplicated",
    "exact-path-operator-approval",
)
GITHUB_REMOTE_RE = re.compile(
    r"^(?:https?://|ssh://git@|git@)github\.com(?::|/)"
    r"(?P<owner>[A-Za-z0-9_.-]+)/(?P<repo>[A-Za-z0-9_.-]+)/?$",
    re.IGNORECASE,
)
GIT_SHA_RE = re.compile(r"[0-9a-fA-F]{40,64}")
FILE_ATTRIBUTE_REPARSE_POINT = 0x0400
FILE_ATTRIBUTE_HIDDEN = 0x2
FILE_ATTRIBUTE_SYSTEM = 0x4
FILE_ATTRIBUTE_OFFLINE = 0x00001000
FILE_ATTRIBUTE_RECALL_ON_DATA_ACCESS = 0x00400000
FILE_ATTRIBUTE_SPARSE_FILE = 0x00000200
CLOUD_PLACEHOLDER_ATTRIBUTES = (
    FILE_ATTRIBUTE_OFFLINE | FILE_ATTRIBUTE_RECALL_ON_DATA_ACCESS
)
FILE_FLAG_BACKUP_SEMANTICS = 0x02000000
FILE_ATTRIBUTE_NORMAL = 0x00000080
DELETE = 0x00010000
OPEN_EXISTING = 3
ST_BLOCKS_BYTES = 512
BYTES_PER_GIB = 1024**3
NANOSECONDS_PER_DAY = 86_400 * 10**9
APPROVAL_TOKEN_HEX_LENGTH = 24
SUBPROCESS_TIMEOUT_SHORT_SECONDS = 10
SUBPROCESS_TIMEOUT_DEFAULT_SECONDS = 20
STDERR_DETAIL_MAX_CHARS = 200
MAX_PURGE_DEPTH = 64

WINDOWS_OS_DRIVE_MARKERS = {
    "Program Files",
    "Program Files (x86)",
    "ProgramData",
    "Recovery",
    "Windows",
}
WINDOWS_PER_VOLUME_METADATA = {
    "$Recycle.Bin",
    "System Volume Information",
}
WINDOWS_VOLUME_SYSTEM_NAMES = WINDOWS_OS_DRIVE_MARKERS | WINDOWS_PER_VOLUME_METADATA
WINDOWS_OS_ROOT_EXTRA_NAMES = {
    "Users",
    "PerfLogs",
    "inetpub",
    "XboxGames",
    "Windows.old",
}
WINDOWS_OS_ROOT_FILE_NAMES = {
    "bootmgr",
    "bootnxt",
    "hiberfil.sys",
    "pagefile.sys",
    "swapfile.sys",
    "dumpstack.log.tmp",
}
LINUX_OS_ROOT_FILE_NAMES = {
    "swapfile",
    "swap.img",
}
LINUX_OS_ROOT_FILE_GLOBS = (
    "vmlinuz*",
    "initrd.img*",
)
MACOS_OS_ROOT_FILE_NAMES = {
    ".file",
    ".volumeicon.icns",
}
SHELL_FOLDER_NAMES = frozenset(
    ("desktop", "documents", "downloads", "music", "pictures", "videos")
)
_WINDOWS_SHELL_FOLDER_VALUES = (
    "Desktop",
    "Personal",
    "{374DE290-123F-4565-9164-39C4925E467B}",
    "My Music",
    "My Pictures",
    "My Video",
)
_MACOS_SYSTEM_ROOTS: tuple[Path, ...] = tuple(
    Path(value) for value in ("/System", "/Library", "/Applications", "/private")
)
_LINUX_SYSTEM_ROOTS: tuple[Path, ...] = tuple(
    Path(value)
    for value in (
        "/bin",
        "/boot",
        "/dev",
        "/etc",
        "/lib",
        "/proc",
        "/run",
        "/sbin",
        "/sys",
        "/usr",
        "/var",
    )
)

PLUGIN_ROOT = Path(__file__).resolve().parents[4]
BASELINE_POLICY = (
    Path(__file__).resolve().parents[2] / "reference" / "baseline-policy.json"
)
HINT_ENTRY_TYPES = policy_cascade.HINT_ENTRY_TYPES
HINT_CLASSES = policy_cascade.HINT_CLASSES
MAX_EMPTY_DIRECTORY_PATHS = 200
INLINE_PLAN_NOTE = "recorded in the audit report for this path"
PLATFORM_BLOCKER = "execution-platform-unsupported"
HANDOFF_REMOVAL_UNLINK = "unlink"
HANDOFF_REMOVAL_RECYCLE = "recycle-bin"
INVENTORY_REPORT_KIND = "deep-inventory-report"
MAX_SUMMARY_BOUNDED_ROWS = 50
INVENTORY_VALIDATION_FAILED = 5
INVENTORY_REPORTS_KEPT = 3
INVENTORY_STEM = re.compile(r"inventory-\d{8}T\d{12}Z")
INVENTORY_PARTIAL = re.compile(
    r"inventory-\d{8}T\d{12}Z\.jsonl\.(\d+)\.[0-9a-f]{8}\.tmp"
)


class HygieneError(Exception):
    """Expected invalid input or a blocked safety precondition."""


QUIET_SCAN_NOTE = (
    "Quiet output: children_rollup is omitted from stdout only, and "
    "truncated_paths is the count of truncated paths rather than the list and "
    "truncation_reasons is a per-reason tally rather than a path map. The "
    'snapshot file named by "snapshot" carries every row, every truncated '
    "path and its reason in full, in this mode exactly as in the default one; "
    "read per-child detail and the coverage gaps there. Re-run without --quiet for the rollup "
    "and the full interpretation note. Hints are discovery signals, never "
    "cleanup verdicts."
)

QUIET_ROOT_CHILDREN_SCAN_NOTE = (
    "Quiet output: children_rollup is omitted from stdout only, and "
    "truncated_paths is the count of truncated paths rather than the list and "
    "truncation_reasons is a per-reason tally; the "
    'snapshot file named by "snapshot" carries every row, every truncated '
    "path and its reason in full. Coverage limit, "
    "unchanged by --quiet: root-children mode inventoried only the selected "
    "immediate children, so the scan target itself and every skipped "
    "OS-owned/hidden/system/reparse or unselected sibling were never walked, and "
    "children_rollup covers the selected children only. The skipped entries "
    'are listed as "root_children_skipped" in the snapshot and are not '
    "represented in truncated_paths. Re-run without --quiet for the rollup "
    "and the full interpretation note. Hints are discovery signals, never "
    "cleanup verdicts."
)

PROTECTED_TARGET_HINT = (
    "The refusal covers a protected shell folder or profile hive and everything beneath it, "
    "so a child directory of Documents, Desktop or Downloads is refused too. Allowed targets "
    "have no protected name anywhere in their path: a directory outside the shell folders "
    "(for example a project or data directory), or the home directory itself."
)

MOUNT_POINT_TARGET_HINT = (
    "Pass --root-children to list a mount point's immediate children read-only (a tmpfs /tmp, "
    "for example). The mount is never walked; scan an admitted child directory as its own target."
)

MOUNT_POINT_CHILDREN_NOTE = (
    "This target is a mount point, so the engine only lists its immediate children and never "
    "walks it. Scan an admitted child directory as its own target; loose files are reported "
    "here only. A mount-point target never yields a snapshot, so nothing under it can reach "
    "preview or removal through this listing."
)

WINDOWS_DISK_IMAGE_PROBE = r"""
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$image = Get-DiskImage -ImagePath $env:DISK_HYGIENE_IMAGE
if (-not $image.Attached) { 'detached'; exit 0 }
'attached'
if ($image.DevicePath -match '^\\\\\.\\PHYSICALDRIVE(\d+)$') {
  Get-Partition -DiskNumber $Matches[1] -ErrorAction SilentlyContinue |
    ForEach-Object AccessPaths
} else {
  Get-Volume -DiskImage $image -ErrorAction SilentlyContinue |
    Where-Object DriveLetter | ForEach-Object { "$($_.DriveLetter):" }
}
"""
