"""Dynamic overlap discovery: score every native surface against every component.

Seeded pairs only find what someone already thought of. Discovery scores each
(native surface, repo component) pair from name and description tokens, so a
surface a new Claude Code release adds is compared against the whole fleet
without anyone hand-seeding it. It proposes candidates; it never decides one.

Scoring, standard library only:

  score = NAME_WEIGHT * name_score + (1 - NAME_WEIGHT) * text_score,
          times SINGLE_TOKEN_FACTOR when a described surface shares one token

  name_score  IDF-weighted share of the native name's tokens (or one alias's,
              whichever covers best) found in the component's skill or agent
              name; a token found only in its plugin name earns
              PLUGIN_NAME_CREDIT of its weight.
  text_score  geometric mean of the TF-IDF cosine between the two weighted
              bags and the share of the native bag the component covers
              (native name x3 and aliases x2, each split into its words;
              description, argument hint, search
              hint and user-facing name x1;
              component name x3, plugin name x1, description x1). Coverage
              keeps a long component description from diluting a one-line
              native one; cosine keeps a long description from matching
              everything.

Tokens are lower-cased, stoplisted, lightly stemmed, split off an `auto`/`sub`
prefix, and a few abbreviations are expanded (`pr` -> pull request), so
`verify` meets `verification` and `subagent` meets `agent`.
"""

from __future__ import annotations

import math
import re
from collections import Counter
from collections.abc import Iterable
from dataclasses import dataclass, field
from typing import Any

DEFAULT_THRESHOLD = 0.30
DEFAULT_TOP_K = 3
NAME_WEIGHT = 0.5
PLUGIN_NAME_CREDIT = 0.5
SINGLE_TOKEN_FACTOR = 0.7

STOPWORDS = frozenset(
    [
        "a",
        "about",
        "after",
        "all",
        "also",
        "an",
        "and",
        "any",
        "are",
        "as",
        "at",
        "be",
        "been",
        "before",
        "but",
        "by",
        "can",
        "could",
        "do",
        "does",
        "doing",
        "each",
        "either",
        "every",
        "for",
        "from",
        "get",
        "gets",
        "give",
        "given",
        "go",
        "has",
        "have",
        "how",
        "i",
        "if",
        "in",
        "into",
        "is",
        "it",
        "its",
        "it's",
        "just",
        "let",
        "like",
        "make",
        "makes",
        "may",
        "me",
        "more",
        "most",
        "my",
        "need",
        "no",
        "none",
        "not",
        "now",
        "of",
        "off",
        "on",
        "one",
        "only",
        "or",
        "other",
        "our",
        "out",
        "over",
        "own",
        "per",
        "please",
        "same",
        "see",
        "set",
        "should",
        "show",
        "so",
        "some",
        "such",
        "than",
        "that",
        "the",
        "their",
        "them",
        "then",
        "there",
        "these",
        "they",
        "this",
        "those",
        "through",
        "to",
        "too",
        "under",
        "up",
        "us",
        "use",
        "used",
        "uses",
        "using",
        "very",
        "via",
        "want",
        "was",
        "we",
        "what",
        "when",
        "where",
        "whether",
        "which",
        "while",
        "who",
        "why",
        "will",
        "with",
        "without",
        "would",
        "yet",
        "you",
        "your",
        "claude",
        "code",
        "skill",
        "skills",
        "plugin",
        "plugins",
        "built",
        "builtin",
        "bundled",
        "native",
        "command",
        "commands",
        "invoke",
        "invoked",
        "invocation",
        "user",
        "users",
        "model",
        "setup",
    ]
)
ABBREVIATIONS: dict[str, tuple[str, ...]] = {
    "pr": ("pull", "request"),
    "prs": ("pull", "request"),
    "repo": ("repository",),
    "repos": ("repository",),
}
MORPH_PREFIXES = ("auto", "sub")
SUFFIXES = (
    "ications",
    "ication",
    "ations",
    "ation",
    "ings",
    "ing",
    "ies",
    "ied",
    "ers",
    "er",
    "es",
    "ed",
    "s",
    "y",
    "e",
)
TOKEN_RE = re.compile(r"[a-z0-9]+")
SCORED_FIELDS = ("description", "argument_hint", "search_hint")
CAMEL_RE = re.compile(r"(?<=[a-z0-9])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])")
ROUTE_ONLY_CLASSES = frozenset(
    {"builtin-command", "bundled-workflow", "builtin-agent", "builtin-tool"}
)


def stem(word: str) -> str:
    """Strip one common suffix, keeping a stem of at least three letters.

    A bare trailing `e` needs a five-letter stem and `es` a sibilant before it,
    so `states` meets `state` and never `stats`.
    """
    for suffix in SUFFIXES:
        if suffix == "es" and not word[:-2].endswith(("s", "x", "z", "ch", "sh")):
            continue
        floor = 5 if suffix == "e" else 3
        if word.endswith(suffix) and len(word) - len(suffix) >= floor:
            return word[: -len(suffix)]
    return word


def tokenize(text: str) -> list[str]:
    tokens: list[str] = []
    for raw in TOKEN_RE.findall((text or "").lower()):
        if len(raw) < 2 or raw.isdigit() or raw in STOPWORDS:
            continue
        words = [raw, *ABBREVIATIONS.get(raw, ())]
        words.extend(
            raw[len(prefix) :]
            for prefix in MORPH_PREFIXES
            if raw.startswith(prefix) and len(raw) - len(prefix) >= 4
        )
        tokens.extend(stem(w) for w in words if w not in STOPWORDS)
    return tokens


def _bag(*parts: tuple[str, float]) -> Counter:
    bag: Counter = Counter()
    for text, weight in parts:
        for token in tokenize(text):
            bag[token] += weight
    return bag


def split_words(name: str) -> str:
    """A native name's words: `ClaudeDesign` is `Claude Design`, so a tool
    name scores on its words rather than as one token nothing else carries."""
    return CAMEL_RE.sub(" ", name)


def scored_text(registrations: list[dict[str, Any]]) -> str:
    """The registration text a native surface is scored on: each registration's
    scored fields, in order, space-joined."""
    return " ".join(
        str(r.get(key) or "") for r in registrations for key in SCORED_FIELDS
    )


@dataclass
class Surface:
    """One native surface: its identity, its text, and its name token sets."""

    name: str
    klass: str
    lane: str
    registrations: list[dict[str, Any]]
    bag: Counter = field(default_factory=Counter)
    name_sets: list[set[str]] = field(default_factory=list)
    described: bool = False

    @classmethod
    def build(
        cls, name: str, klass: str, lane: str, registrations: list[dict[str, Any]]
    ) -> Surface:
        aliases = sorted(
            {
                a
                for r in registrations
                for a in (r.get("aliases") or [])
                if isinstance(a, str)
            }
        )
        text = scored_text(registrations)
        shown = " ".join(
            r["user_facing_name"]
            for r in registrations
            if isinstance(r.get("user_facing_name"), str)
        )
        names = [split_words(n) for n in [name, *aliases]]
        bag = _bag(
            (names[0], 3.0), (" ".join(names[1:]), 2.0), (text, 1.0), (shown, 1.0)
        )
        name_sets = [s for s in (set(tokenize(n)) for n in names) if s]
        return cls(
            name, klass, lane, registrations, bag, name_sets, bool(tokenize(text))
        )


@dataclass
class Component:
    plugin: str
    name: str
    kind: str
    bag: Counter
    name_tokens: set[str]
    plugin_tokens: set[str]
    description: str = ""

    @classmethod
    def build(cls, plugin: str, name: str, kind: str, description: str) -> Component:
        bag = _bag((name, 3.0), (plugin, 1.0), (description, 1.0))
        return cls(
            plugin,
            name,
            kind,
            bag,
            set(tokenize(name)),
            set(tokenize(plugin)),
            description,
        )


def idf_table(bags: Iterable[Counter]) -> dict[str, float]:
    bags = list(bags)
    df = Counter(t for bag in bags for t in bag)
    total = len(bags)
    return {t: math.log((1 + total) / (1 + n)) + 1.0 for t, n in df.items()}


def _vector(bag: Counter, idf: dict[str, float]) -> tuple[dict[str, float], float]:
    vec = {t: (1 + math.log(w)) * idf.get(t, 1.0) for t, w in bag.items() if w > 0}
    return vec, math.sqrt(sum(v * v for v in vec.values())) or 1.0


def score_pair(
    surface: Surface,
    component: Component,
    idf: dict[str, float],
    vectors: dict[int, tuple[dict[str, float], float]],
) -> tuple[float, list[str]]:
    """(score, matched tokens ordered by contribution) for one pair."""
    sv, sn = vectors[id(surface)]
    cv, cn = vectors[id(component)]
    shared = set(sv) & set(cv)
    cosine = sum(sv[t] * cv[t] for t in shared) / (sn * cn)
    coverage = sum(sv[t] ** 2 for t in shared) / (sn * sn)
    text_score = math.sqrt(cosine * coverage)
    reachable = component.name_tokens | component.plugin_tokens

    def name_coverage(names: set[str]) -> float:
        total = sum(idf.get(t, 1.0) for t in names)
        hit = sum(
            idf.get(t, 1.0)
            * (1.0 if t in component.name_tokens else PLUGIN_NAME_CREDIT)
            for t in names & reachable
        )
        return hit / total if total else 0.0

    name_score = max([0.0, *map(name_coverage, surface.name_sets)])
    score = NAME_WEIGHT * name_score + (1 - NAME_WEIGHT) * text_score
    if len(shared) == 1 and surface.described:
        score *= SINGLE_TOKEN_FACTOR
    matched = sorted(shared, key=lambda t: (-sv[t] * cv[t], t))
    return round(score, 4), matched


Scored = tuple[Surface, Component, float, list[str]]


def score_all(surfaces: list[Surface], components: list[Component]) -> list[Scored]:
    """Every pair sharing at least one token, best first per native surface."""
    idf = idf_table([s.bag for s in surfaces] + [c.bag for c in components])
    vectors = {id(item): _vector(item.bag, idf) for item in [*surfaces, *components]}
    found: list[Scored] = []
    for surface in surfaces:
        surface_tokens = vectors[id(surface)][0].keys()
        scored = [
            (surface, component, *score_pair(surface, component, idf, vectors))
            for component in components
            if not surface_tokens.isdisjoint(vectors[id(component)][0])
        ]
        scored.sort(key=lambda item: (-item[2], item[1].plugin, item[1].name))
        found.extend(scored)
    return found


def select(scored: list[Scored], *, threshold: float, top_k: int) -> list[Scored]:
    """The pairs at or over the threshold, at most top_k per native surface."""
    kept: list[Scored] = []
    per_surface: Counter = Counter()
    for item in scored:
        if item[2] >= threshold and per_surface[id(item[0])] < top_k:
            per_surface[id(item[0])] += 1
            kept.append(item)
    return kept


def discover(
    surfaces: list[Surface],
    components: list[Component],
    *,
    threshold: float = DEFAULT_THRESHOLD,
    top_k: int = DEFAULT_TOP_K,
) -> list[Scored]:
    """Every pair at or over the threshold, at most top_k per native surface."""
    return select(score_all(surfaces, components), threshold=threshold, top_k=top_k)


def invocability(registrations: list[dict[str, Any]]) -> dict[str, Any]:
    """Who can invoke a surface, from the fields its registrations carry.

    `model_invocable` wins; an older extraction's `disable_model_invocation`
    stands in for it; anything else is unknown (None). Registrations that
    disagree (a name collision) are unknown too: the name alone cannot say
    which registration a caller would reach.
    """

    def agreed(values: list[Any]) -> Any:
        return values[0] if values and all(v == values[0] for v in values) else None

    def flag(entry: dict[str, Any], key: str) -> bool | None:
        value = entry.get(key)
        return value if isinstance(value, bool) else None

    def model_flag(entry: dict[str, Any]) -> bool | None:
        model = flag(entry, "model_invocable")
        if model is not None:
            return model
        disabled = flag(entry, "disable_model_invocation")
        return None if disabled is None else not disabled

    def hint(entry: dict[str, Any]) -> str | None:
        value = entry.get("argument_hint")
        return value if isinstance(value, str) and value else None

    model = agreed([model_flag(e) for e in registrations])
    user = agreed([flag(e, "user_invocable") for e in registrations])
    invocable_by = {
        (True, True): "model+user",
        (False, True): "user-only",
        (True, False): "model-only",
    }.get((model, user), "unknown")
    return {
        "model_invocable": model,
        "user_invocable": user,
        "argument_hint": agreed([hint(e) for e in registrations]),
        "invocable_by": invocable_by,
    }


def recommended_integration(klass: str, invocable_by: str) -> str | None:
    """A recommendation label for the human, never a verdict or a store value.

    A user-only surface can only be suggested (ours tells the model to suggest
    the user type it); a model-invocable one can be routed to or wrapped,
    except a class the store never lets take `wrap`.
    """
    if invocable_by == "user-only":
        return "suggest"
    if invocable_by in ("model+user", "model-only"):
        return "route" if klass in ROUTE_ONLY_CLASSES else "route-or-wrap"
    return None
