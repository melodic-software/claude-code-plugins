# test-scope: plugins/session-flow/schemas/session-flow.schema.json plugins/session-flow/reference/config.md
# test-scope: plugins/session-flow/skills/*/SKILL.md plugins/session-flow/skills/*/reference/*.md plugins/session-flow/prerequisites.json
"""The setup skill, the config reference and prerequisites.json agree with the schema and the skills."""

import json
import re
from collections.abc import Callable
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SKILLS = ROOT / "skills"
WRITER_OWNED = {"$schema", "written_against", "provenance"}
REPORTS_OTHERS_TOOLS = {"setup"}
PY_SCRIPTS = {p.name for p in ROOT.rglob("*.py") if "tests" not in p.parts}
GH_CALL = re.compile(r"`gh(?:`| [a-z])")


def _schema_keys() -> set[str]:
    schema = json.loads(
        (ROOT / "schemas" / "session-flow.schema.json").read_text(encoding="utf-8")
    )
    return set(schema["properties"]) - WRITER_OWNED


def _scopes(tool_id: str) -> set[str]:
    manifest = json.loads((ROOT / "prerequisites.json").read_text(encoding="utf-8"))
    (entry,) = [e for e in manifest["requires"] if e["id"] == tool_id]
    return set(entry["for"])


def _skill_text(skill: Path) -> str:
    docs = [skill / "SKILL.md", *sorted((skill / "reference").glob("*.md"))]
    return "\n".join(p.read_text(encoding="utf-8") for p in docs if p.is_file())


def _consumers(uses: Callable[[str], bool]) -> set[str]:
    return {
        f"skill:{d.name}"
        for d in SKILLS.iterdir()
        if (d / "SKILL.md").is_file()
        and d.name not in REPORTS_OTHERS_TOOLS
        and uses(_skill_text(d))
    }


def test_config_reference_and_setup_name_every_schema_key():
    config = (ROOT / "reference" / "config.md").read_text(encoding="utf-8")
    setup = (SKILLS / "setup" / "SKILL.md").read_text(encoding="utf-8")
    for key in sorted(_schema_keys()):
        assert f"`{key}" in config, f"reference/config.md does not list {key}"
        assert f"`{key}`" in setup, f"skills/setup/SKILL.md does not name {key}"


def test_python3_scopes_cover_every_skill_running_a_plugin_script():
    def runs_a_plugin_script(text: str) -> bool:
        return any(n in PY_SCRIPTS for n in re.findall(r"[\w-]+\.py\b", text))

    runs_python = _consumers(runs_a_plugin_script)
    assert runs_python <= _scopes("python3"), sorted(runs_python - _scopes("python3"))


def test_gh_scopes_match_the_skills_that_call_gh():
    calls_gh = _consumers(lambda text: GH_CALL.search(text) is not None)
    assert {s for s in _scopes("gh") if s.startswith("skill:")} == calls_gh


def test_every_declared_skill_scope_exists():
    manifest = json.loads((ROOT / "prerequisites.json").read_text(encoding="utf-8"))
    targets: dict[str, Callable[[str], Path]] = {
        "skill": lambda n: SKILLS / n / "SKILL.md",
        "hook": lambda n: ROOT / "hooks" / n,
    }
    declared: list[tuple[str, str, Path]] = [
        (entry["id"], scope, targets[kind](name))
        for entry in manifest["requires"]
        for scope in entry["for"]
        for kind, _, name in [scope.partition(":")]
        if kind in targets
    ]
    assert declared, "prerequisites.json declares no skill: or hook: scope"
    missing = [
        f"{tool}: {scope}" for tool, scope, path in declared if not path.is_file()
    ]
    assert missing == [], missing
