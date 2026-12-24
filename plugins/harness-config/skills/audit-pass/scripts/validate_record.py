import hashlib
import json
import os
import re
import sys
from typing import Any, NoReturn, cast

US = "\x1f"
ANCHOR_RE = re.compile(r"^(?:s:|e:[0-9a-f]{12}:[0-9a-f]{8})\Z")
CLAIM_ID_RE = re.compile(r"^[a-z0-9][A-Za-z0-9._/-]*\Z")
VALUE_CLAIM_IDS = frozenset(
    [
        "availableModels-wildcard-mix",
        "bare-env-reference",
        "cache-vs-loaded",
        "command-missing",
        "dependency-disabled",
        "disableDeepLinkRegistration",
        "duplicate-hook",
        "effortLevel",
        "hook-path-missing",
        "hook-path-unreadable",
        "manifest-hook-not-inventoried",
        "millisecond-timeout",
        "missing-command",
        "not-on-env-vars-page",
        "orphan-disabled",
        "orphan-enabled",
        "orphan-nonboolean",
        "possible-rename",
        "removed",
        "skill-override-plugin",
        "suppression-age",
        "unanchored-regex-matcher",
        "undocumented-hook-event",
        "undocumented-key",
        "unknown-marketplace",
        "unknown-server",
        "unlisted-server",
        "unquoted-placeholder",
        "url-malformed",
    ]
)
SETTING_VALUE_CHECK = "harness-config/audit/H/enum-value"
MAX_DEPTH = 32
raw = os.environ["FI_RECORD"]


def reject(msg: str) -> NoReturn:
    print("invalid: " + msg)
    sys.exit(4)


def named(value: object) -> bool:
    return isinstance(value, str) and any(
        c.isprintable() and not c.isspace() for c in value
    )


def either(obj: dict[str, Any], name: str, other: str) -> Any:
    if name in obj and other in obj and obj[name] != obj[other]:
        reject(f"{name} and {other} disagree: {obj[name]!r} vs {obj[other]!r}")
    return obj[name] if name in obj else obj.get(other)


if set("\r\n") & set(raw.strip("\r\n")):
    reject("a record must be a single line")
try:
    parsed: Any = json.loads(raw)
except Exception as exc:
    reject(f"not well-formed JSON: {exc}")
if not isinstance(parsed, dict):
    reject("a record must be a JSON object")
rec = cast("dict[str, Any]", parsed)


def values_inside(container: Any) -> list[Any]:
    if isinstance(container, dict):
        return list(cast("dict[str, Any]", container).values())
    return cast("list[Any]", container) if isinstance(container, list) else []


level: list[Any] = [rec]
for _ in range(MAX_DEPTH):
    level = [value for container in level for value in values_inside(container)]
if any(isinstance(v, (dict, list)) for v in level):
    reject(f"a record must not nest more than {MAX_DEPTH} levels")

kind = rec.get("record")
if kind not in ("start", "finding", "note", "supersession", "terminator"):
    reject(f"record must be start, finding, note, supersession or terminator: {kind!r}")
if os.environ["FI_APPEND"] == "1" and kind != "supersession":
    att = rec.get("attempt")
    attempt = cast("dict[str, Any]", att) if isinstance(att, dict) else {}
    lane, ordinal = attempt.get("lane"), attempt.get("ordinal")
    if not named(lane) or type(ordinal) is not int or ordinal < 1:
        reject(f"a {kind} needs attempt: {{lane, ordinal}}, the ordinal 1 or more")
if kind in ("finding", "note"):
    for name in ("lane", "severity"):
        if name in rec and not named(rec[name]):
            reject(f"{name} must be a non-empty string: {rec[name]!r}")
if kind == "finding" and rec.get("tier", "judged") not in (
    "derived",
    "judged",
    "delegated",
):
    reject("tier must be derived, judged or delegated: {!r}".format(rec["tier"]))
if kind == "terminator":
    for name in ("skipped", "suppressed", "inventory"):
        if not isinstance(rec.get(name, []), list):
            reject(f"{name} must be a list: {rec[name]!r}")
try:
    json.dumps(rec, ensure_ascii=False, allow_nan=False).encode("utf-8")
except ValueError:
    reject("a record must hold valid Unicode text and finite numbers")
if kind != "finding":
    if kind == "note":
        if "identity" in rec:
            reject("a note carries no identity block")
        if not rec.get("note_id"):
            reject("a note requires a note_id")
    print("ok")
    sys.exit(0)

if "identity" not in rec or rec["identity"] is None:
    reject("a finding record requires an identity block; identity was absent or null")
if not isinstance(rec["identity"], dict):
    reject("identity must be an object")
identity = cast("dict[str, Any]", rec["identity"])

check = identity.get("check")
claim = identity.get("claim")
if not isinstance(check, str) or not check.strip():
    reject("identity.check is required")
if not isinstance(claim, str) or not claim.strip():
    reject("identity.claim is required")
claim_id, sep, param = claim.strip().partition(":")
bound = bool(sep and CLAIM_ID_RE.match(claim_id))
prose = not claim_id or len(claim_id if bound else claim) > 200
if any(c.isspace() for c in claim.strip()):
    prose = (
        prose
        or not bound
        or not param
        or (
            param[0].isspace()
            and claim_id not in VALUE_CLAIM_IDS
            and check != SETTING_VALUE_CHECK
        )
    )
if prose:
    reject(f"identity.claim looks like free prose rather than a claim id: {claim!r}")

if not isinstance(identity.get("sites"), list) or not identity["sites"]:
    reject("identity.sites must be a non-empty array")
sites = cast("list[Any]", identity["sites"])
if len(sites) > 2:
    reject(
        f"a finding carries one site, or two for a pairwise claim; {len(sites)} sites means "
        "the lane did not split independently correctable occurrences"
    )

pairwise = bool(identity.get("pairwise", False))
if len(sites) == 2 and not pairwise:
    reject("two sites require identity.pairwise true; otherwise split them per site")
if len(sites) == 1 and pairwise:
    reject(
        "identity.pairwise asserts a relation between two sites, but one site was given"
    )

pairs: list[str] = []
for given_site in sites:
    if not isinstance(given_site, dict):
        reject("each site must be an object with surface and anchor")
    site = cast("dict[str, Any]", given_site)
    surface = site.get("surface")
    anchor = either(site, "anchor/v1", "anchor")
    if not isinstance(surface, str) or not surface:
        reject("each site requires a surface")
    if not isinstance(anchor, str) or not anchor:
        reject("each site requires an anchor")
    if anchor.startswith("s:") and len(sites) == 2:
        reject("an s: anchor in a two-site finding is a hard error (1.6)")
    if not ANCHOR_RE.match(anchor):
        reject(f"an anchor is `s:` or `e:<12hex>:<8hex>`: {anchor!r}")
    pairs.append(surface + US + anchor)

body = US.join([check, claim, *sorted(pairs)])
derived = hashlib.sha256(body.encode("utf-8")).hexdigest()[:16]

stored = either(rec, "finding_id/v1", "finding_id")
if not stored:
    reject("a finding record requires finding_id/v1")
if stored != derived:
    reject(
        f"finding_id/v1 disagrees with its own constituents: stored {stored!r}, derived {derived}"
    )

group = rec.get("group")
if group is not None:
    gbody = check + US + claim
    gderived = "g:" + hashlib.sha256(gbody.encode("utf-8")).hexdigest()[:16]
    if group != gderived:
        reject(
            f"group disagrees with group/v1 over check and claim: {group!r} vs {gderived}"
        )

print("ok")
