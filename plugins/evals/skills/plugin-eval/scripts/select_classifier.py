"""Diff-entry classification and case-selection state for select-cases.py."""

from __future__ import annotations

import collections
import re
from pathlib import Path
from typing import TYPE_CHECKING, Any, NamedTuple

if TYPE_CHECKING:
    CutGroups = list[tuple[str, frozenset[str]]] | None

_INSTRUCTION_FILE_RE = re.compile(
    r"plugins/[^/]+/(?:skills/[^/]+/|reference/|context/|agents/)[^/]"
)


class SelectionDeps(NamedTuple):
    load_all_suites: Any
    select_mapping: Any
    case_covers: Any
    eval_visibility: Any
    arms: int
    plugin_script_dirs: frozenset[str]
    plugin_doc_files: frozenset[str]


class SelectionContext(NamedTuple):
    repo_root: str
    diff_base: str
    merge_base: str
    deps: SelectionDeps


class SelectionState:
    """Tracks git diff entries and maps them to affected eval cases per plugin."""

    def __init__(
        self,
        ctx: SelectionContext,
        entries: list[tuple[str, str, str | None]],
    ) -> None:
        self.repo_root = ctx.repo_root
        self.diff_base = ctx.diff_base
        self.merge_base = ctx.merge_base
        self.deps = ctx.deps
        eval_dirs: dict[str, str]
        cases_by_plugin: dict[str, list[Any]]
        eval_dirs, cases_by_plugin = self.deps.load_all_suites(self.repo_root)
        self.eval_dirs = eval_dirs
        self.cases_by_plugin = cases_by_plugin
        covers_file: str = self.deps.case_covers.COVERS_FILE
        edited_covers: set[str] = set()
        for entry in entries:
            edited_covers.update(
                path
                for path in entry[1:]
                if path is not None and path.endswith("/" + covers_file)
            )
        for cases in self.cases_by_plugin.values():
            for index, case in enumerate(cases):
                if case.rel_dir + "/" + covers_file in edited_covers:
                    cases[index] = case._replace(covers=None)
        self.all_cases: list[Any] = [
            c for cases in self.cases_by_plugin.values() for c in cases
        ]
        self.fixture_ref_cache: dict[str, Any] = {}
        self.run_cases: collections.defaultdict[str, set[Any]] = (
            collections.defaultdict(set)
        )
        self.after_merge_cases: collections.defaultdict[str, set[Any]] = (
            collections.defaultdict(set)
        )
        self.no_run_cases: collections.defaultdict[str, set[Any]] = (
            collections.defaultdict(set)
        )
        self.no_run_exempt: collections.defaultdict[str, set[str]] = (
            collections.defaultdict(set)
        )
        self.uncovered: collections.defaultdict[str, set[str]] = (
            collections.defaultdict(set)
        )
        self.plugin_wide: collections.defaultdict[str, set[str]] = (
            collections.defaultdict(set)
        )
        self.unmapped: collections.defaultdict[str, set[str]] = collections.defaultdict(
            set
        )
        self.unread_graders: collections.defaultdict[str, set[str]] = (
            collections.defaultdict(set)
        )
        self.changed_skills: collections.defaultdict[tuple[str, str], set[str]] = (
            collections.defaultdict(set)
        )
        self.cut_groups: collections.defaultdict[
            tuple[str, str], dict[str, CutGroups]
        ] = collections.defaultdict(dict)
        self.flag_cuts: collections.defaultdict[tuple[str, str], set[str]] = (
            collections.defaultdict(set)
        )
        self.script_only_skills: set[tuple[str, str]] = set()
        self.changed_agents: dict[tuple[str, str], str] = {}
        self.deleted_agents: list[tuple[tuple[str, str], str]] = []
        self.added_agents: list[tuple[tuple[str, str], str]] = []
        self.modified_dispatchers: list[str] = []
        self.skill_or_agent_plugins: set[str] = set()
        self.no_run_paths: set[str] = set()
        self.renamed_from: dict[str, str] = {}
        self.added_text: collections.defaultdict[str, set[str]] = (
            collections.defaultdict(set)
        )

    def _note_added_text(self, plugin: str, rel_path: str, owner: str) -> None:
        """Record a file that gains instruction text, unless `owner`, the skill or agent file it
        belongs to, is new: a new one ships with its own case. A renamed file or owner is not new,
        and a rename adds only new words. A file moved in from where no skill loads it is all new.
        """
        select_mapping = self.deps.select_mapping
        if rel_path in self.no_run_paths:
            return
        old_path = self.renamed_from.get(rel_path)
        if old_path and not _INSTRUCTION_FILE_RE.match(old_path):
            old_path = None
        if select_mapping.git_show(
            self.repo_root, self.merge_base, self.renamed_from.get(owner, owner)
        ) is not None and select_mapping.adds_instruction_text(
            self.repo_root,
            self.diff_base,
            self.merge_base,
            rel_path,
            old_path,
        ):
            self.added_text[plugin].add(rel_path)

    def no_run_edit(
        self,
        code: str,
        rel_path: str,
        eval_abs: str | None = None,
        cases: Any = (),
        owning_case: Any = None,
    ) -> bool:
        if rel_path in self.no_run_paths:
            return True
        if code != "M":
            return False
        deleted: Any = ()
        if owning_case is not None and rel_path.endswith("/case.yaml"):
            deleted = self.deps.eval_visibility.deleted_lines(
                self.repo_root, self.merge_base, rel_path
            )
        hidden = bool(cases) and self.deps.eval_visibility.hidden_from_agent(
            eval_abs,
            str(Path(self.repo_root) / rel_path),
            cases,
            owning_case,
            deleted,
        )
        return bool(
            self.deps.select_mapping.is_no_run_file_change(
                self.repo_root, self.merge_base, rel_path, rel_path, hidden
            )
        )

    def expand_entries(
        self, entries: list[tuple[str, str, str | None]]
    ) -> list[tuple[str, str]]:
        select_mapping = self.deps.select_mapping
        expanded: list[tuple[str, str]] = []
        for code, path_a, path_b in entries:
            if code == "R" and path_b is not None:
                self.renamed_from[path_b] = path_a
                if self._handle_agent_rename(path_a, path_b):
                    continue
                if select_mapping.is_no_run_file_change(
                    self.repo_root, self.merge_base, path_a, path_b
                ):
                    self.no_run_paths.add(path_b)
                    expanded.append(("M", path_b))
                    continue
                expanded.append(("D", path_a))
                expanded.append(("A", path_b))
            elif code == "C" and path_b is not None:
                expanded.append(("A", path_b))
            else:
                expanded.append((code, path_a))
        for old_path, new_path in select_mapping.swap_rename_pairs(
            self.repo_root,
            self.merge_base,
            [p for c, p in expanded if c == "D" and p.startswith("plugins/")],
            [p for c, p in expanded if c == "A" and p.startswith("plugins/")],
        ):
            expanded.remove(("D", old_path))
            expanded[expanded.index(("A", new_path))] = ("M", new_path)
            self.no_run_paths.add(new_path)
            self.renamed_from[new_path] = old_path
        return expanded

    def _handle_agent_rename(self, path_a: str, path_b: str) -> bool:
        select_mapping = self.deps.select_mapping
        old_agent: tuple[str, str] | None = select_mapping._agent_key_from_path(path_a)
        new_agent: tuple[str, str] | None = select_mapping._agent_key_from_path(path_b)
        if not (old_agent and new_agent):
            return False
        self._note_added_text(new_agent[0], path_b, path_b)
        kind = (
            "cut"
            if select_mapping.diff_blobs_has_cut(
                self.repo_root, self.merge_base, path_a, path_b
            )
            else "additive"
        )
        if self.changed_agents.get(new_agent) != "cut":
            self.changed_agents[new_agent] = kind
        self.skill_or_agent_plugins.add(new_agent[0])
        if select_mapping.skills_for_agent(self.repo_root, *old_agent) or any(
            select_mapping._case_covers_agent(c, old_agent) for c in self.all_cases
        ):
            self.changed_agents[old_agent] = "cut"
            self.skill_or_agent_plugins.add(old_agent[0])
        return True

    def _classify_skill_md(
        self, plugin: str, skill: str, rel_path: str, rel_in_plugin: str
    ) -> None:
        select_mapping = self.deps.select_mapping
        body_cls, desc_cls, cut_flags = select_mapping.classify_skill_md(
            self.repo_root, self.diff_base, self.merge_base, rel_path
        )
        if cut_flags or body_cls == "cut":
            self.cut_groups[(plugin, skill)][rel_in_plugin] = (
                select_mapping.skill_md_cut_groups(
                    self.repo_root, self.diff_base, self.merge_base, rel_path
                )
            )
        if cut_flags:
            self.changed_skills[(plugin, skill)].add("flag_cut")
            self.flag_cuts[(plugin, skill)].update(cut_flags)
        elif body_cls in ("cut", "additive"):
            self.changed_skills[(plugin, skill)].add(f"body_{body_cls}")
        if desc_cls in ("cut", "additive", "exempt"):
            self.changed_skills[(plugin, skill)].add(f"desc_{desc_cls}")
        self.skill_or_agent_plugins.add(plugin)

    def _classify_skill_path(
        self, code: str, plugin: str, parts: list[str], rel_path: str
    ) -> None:
        select_mapping = self.deps.select_mapping
        if code == "M":
            self.modified_dispatchers.append(rel_path)
        skill = parts[3]
        inner_parts = parts[4:]
        rel_in_plugin = "/".join(parts[2:])
        if not inner_parts:
            self.unmapped[plugin].add(rel_path)
            return
        self._note_added_text(plugin, rel_path, "/".join([*parts[:4], "SKILL.md"]))
        if inner_parts == ["SKILL.md"]:
            self._classify_skill_md(plugin, skill, rel_path, rel_in_plugin)
        elif select_mapping._is_script_path(inner_parts):
            self.script_only_skills.add((plugin, skill))
        else:
            reason = (
                "body_cut"
                if select_mapping.diff_has_cut(self.repo_root, self.diff_base, rel_path)
                else "body_additive"
            )
            self.changed_skills[(plugin, skill)].add(reason)
            if reason == "body_cut":
                self.cut_groups[(plugin, skill)][rel_in_plugin] = (
                    select_mapping.file_cut_groups(
                        self.repo_root, self.diff_base, self.merge_base, rel_path
                    )
                )
            self.skill_or_agent_plugins.add(plugin)

    def _classify_reference_path(
        self, plugin: str, rel_path: str, rel_in_plugin: str
    ) -> None:
        select_mapping = self.deps.select_mapping
        citing = select_mapping.skills_citing_plugin_file(
            self.repo_root, plugin, rel_in_plugin
        )
        if not citing:
            self.unmapped[plugin].add(rel_path)
            return
        self._note_added_text(
            plugin, rel_path, f"plugins/{plugin}/.claude-plugin/plugin.json"
        )
        reason = (
            "body_cut"
            if select_mapping.diff_has_cut(self.repo_root, self.diff_base, rel_path)
            else "body_additive"
        )
        groups = (
            select_mapping.file_cut_groups(
                self.repo_root, self.diff_base, self.merge_base, rel_path
            )
            if reason == "body_cut"
            else None
        )
        for skill_key in citing:
            self.changed_skills[skill_key].add(reason)
            if reason == "body_cut":
                self.cut_groups[skill_key][rel_in_plugin] = groups
            self.skill_or_agent_plugins.add(skill_key[0])

    def _classify_eval_path(
        self, code: str, plugin: str, parts: list[str], rel_path: str
    ) -> None:
        select_mapping = self.deps.select_mapping
        ed_name = self.eval_dirs.get(plugin, "evals")
        suite_cases = self.cases_by_plugin.get(plugin, [])
        owning_case = next(
            (case for case in suite_cases if rel_path.startswith(case.rel_dir + "/")),
            None,
        )
        eval_abs = str(Path(self.repo_root) / "plugins" / plugin / ed_name)
        if owning_case is not None:
            inner = rel_path[len(owning_case.rel_dir) + 1 :]
            sharing = [
                owning_case,
                *select_mapping.cases_citing_suite_file(
                    eval_abs,
                    str(Path(self.repo_root).joinpath(*parts)),
                    suite_cases,
                    ref_cache=self.fixture_ref_cache,
                ),
            ]
            if (
                inner.startswith("samples/")
                or inner == self.deps.case_covers.COVERS_FILE
                or self.no_run_edit(code, rel_path, eval_abs, sharing, owning_case)
                or (
                    inner in ("case.yaml", "prompt.md")
                    and select_mapping.is_description_only_case_edit(
                        self.repo_root, self.merge_base, rel_path, inner
                    )
                )
            ):
                self.no_run_cases[plugin].add(owning_case)
            else:
                self.run_cases[plugin].update(sharing)
            self.unread_graders[plugin].update(owning_case.unread_graders)
            return
        if parts[3] == "results" or select_mapping._is_test_script(parts[-1]):
            return
        target_abs = str(Path(self.repo_root).joinpath(*parts))
        cited_cases = select_mapping.cases_citing_suite_file(
            eval_abs, target_abs, suite_cases, ref_cache=self.fixture_ref_cache
        )
        if cited_cases:
            no_run = self.no_run_edit(code, rel_path, eval_abs, cited_cases)
            target = self.no_run_cases if no_run else self.run_cases
            for case in cited_cases:
                target[plugin].add(case)
        elif Path(target_abs).exists():
            self.unmapped[plugin].add(rel_path)

    def _classify_agent_path(
        self, code: str, plugin: str, parts: list[str], rel_path: str
    ) -> None:
        agent_key = (plugin, parts[3][:-3])
        self._note_added_text(plugin, rel_path, rel_path)
        kind = (
            "cut"
            if self.deps.select_mapping.diff_has_cut(
                self.repo_root, self.diff_base, rel_path
            )
            else "additive"
        )
        if self.changed_agents.get(agent_key) != "cut":
            self.changed_agents[agent_key] = kind
        if code == "D":
            self.deleted_agents.append((agent_key, rel_path))
        elif code == "A":
            self.added_agents.append((agent_key, rel_path))
        self.skill_or_agent_plugins.add(plugin)

    def classify_entry(self, code: str, rel_path: str) -> None:
        select_mapping = self.deps.select_mapping
        parts = rel_path.split("/")
        if len(parts) < 3 or parts[0] != "plugins":
            return
        plugin = parts[1]
        rel_in_plugin = "/".join(parts[2:])
        ed_name = self.eval_dirs.get(plugin, "evals")
        if select_mapping._is_plugin_wide(rel_in_plugin):
            self.plugin_wide[plugin].add(rel_path)
        elif parts[2] == "skills" and len(parts) >= 4:
            self._classify_skill_path(code, plugin, parts, rel_path)
        elif parts[2] in ("reference", "context") and len(parts) >= 4:
            self._classify_reference_path(plugin, rel_path, rel_in_plugin)
        elif parts[2] == "agents" and len(parts) == 4 and parts[3].endswith(".md"):
            self._classify_agent_path(code, plugin, parts, rel_path)
        elif parts[2] == "workflows" and len(parts) == 4 and parts[3].endswith(".js"):
            if code == "M":
                self.modified_dispatchers.append(rel_path)
            self.script_only_skills.update(
                select_mapping.skills_for_workflow(
                    self.repo_root, plugin, parts[3][:-3]
                )
            )
        elif parts[2] == ed_name and len(parts) >= 4:
            self._classify_eval_path(code, plugin, parts, rel_path)
        elif (
            parts[2] not in self.deps.plugin_script_dirs
            and rel_in_plugin not in self.deps.plugin_doc_files
        ):
            self.unmapped[plugin].add(rel_path)

    def apply_skill_changes(self) -> None:
        select_mapping = self.deps.select_mapping
        for skill_key in self.script_only_skills:
            for case in self.all_cases:
                if select_mapping._case_covers_skill(case, skill_key):
                    self.no_run_cases[case.plugin].add(case)
        for skill_key, reasons in sorted(self.changed_skills.items()):
            self._apply_one_skill_change(skill_key, reasons)

    def _apply_one_skill_change(
        self, skill_key: tuple[str, str], reasons: set[str]
    ) -> None:
        select_mapping = self.deps.select_mapping
        case_covers = self.deps.case_covers
        plugin, skill = skill_key
        skill_cases = [
            c for c in self.all_cases if select_mapping._case_covers_skill(c, skill_key)
        ]
        trigger_cases = [
            c
            for c in self.all_cases
            if c.is_trigger_or_no_fire and (c.plugin == plugin or plugin in c.siblings)
        ]
        changes = {
            path: case_covers.merge_groups(groups)
            for path, groups in self.cut_groups.get(skill_key, {}).items()
        }
        uncovering = {
            c
            for c in skill_cases
            if c.plugin == plugin
            and not case_covers.covers_change(c.covers, skill, changes)
        }
        if "body_cut" in reasons:
            if skill_cases:
                self.uncovered[plugin].update(
                    select_mapping.uncovered_cuts(
                        plugin, skill, skill_cases, self.cut_groups.get(skill_key, {})
                    )
                )
            for case in skill_cases:
                (self.no_run_cases if case in uncovering else self.run_cases)[
                    case.plugin
                ].add(case)
        elif "flag_cut" in reasons:
            flags = self.flag_cuts[skill_key]
            passing = [
                c for c in skill_cases if select_mapping.case_passes_flag(c, flags)
            ]
            reached = [c for c in passing if c not in uncovering]
            for case in skill_cases:
                (self.run_cases if case in reached else self.no_run_cases)[
                    case.plugin
                ].add(case)
            if skill_cases and not reached:
                why = "covers" if passing else ",".join(sorted(flags))
                self.uncovered[plugin].add(f"{plugin}:{skill}({why})")
        elif "body_additive" in reasons:
            for case in skill_cases:
                self.no_run_cases[case.plugin].add(case)
        self._apply_desc_reasons(plugin, skill, reasons, skill_cases, trigger_cases)

    def _apply_desc_reasons(
        self,
        plugin: str,
        skill: str,
        reasons: set[str],
        skill_cases: list[Any],
        trigger_cases: list[Any],
    ) -> None:
        if "desc_cut" in reasons:
            for case in (*trigger_cases, *skill_cases):
                self.run_cases[case.plugin].add(case)
        elif "desc_additive" in reasons:
            for case in trigger_cases:
                self.after_merge_cases[case.plugin].add(case)
        elif "desc_exempt" in reasons:
            self.no_run_exempt[plugin].add(f"{plugin}:{skill}")
            for case in trigger_cases:
                self.no_run_cases[case.plugin].add(case)
        desc_only = reasons <= {"desc_cut", "desc_additive"}
        if not skill_cases or (desc_only and not trigger_cases):
            self.uncovered[plugin].add(f"{plugin}:{skill}")

    def apply_agent_changes(self) -> None:
        select_mapping = self.deps.select_mapping
        for (plugin, agent_name), kind in sorted(self.changed_agents.items()):
            agent_key = (plugin, agent_name)
            dispatched_by = select_mapping.skills_for_agent(
                self.repo_root, plugin, agent_name
            )
            for skill_key in dispatched_by:
                self.skill_or_agent_plugins.add(skill_key[0])
            agent_cases = [
                c
                for c in self.all_cases
                if any(select_mapping._case_covers_skill(c, sk) for sk in dispatched_by)
                or select_mapping._case_covers_agent(c, agent_key)
            ]
            if not agent_cases:
                self.uncovered[plugin].add(f"{plugin}:{agent_name}")
            else:
                target = self.run_cases if kind == "cut" else self.no_run_cases
                for case in agent_cases:
                    target[case.plugin].add(case)
        for case in self.all_cases:
            if (
                case.plugin in self.skill_or_agent_plugins
                or not case.siblings.isdisjoint(self.skill_or_agent_plugins)
            ):
                self.unread_graders[case.plugin].update(case.unread_graders)

    def build_result(
        self, comparable: set[str] | None, refused: dict[str, list[str]]
    ) -> dict[str, dict[str, Any]]:
        affected_plugins = sorted(
            set(self.run_cases)
            | set(self.after_merge_cases)
            | set(self.no_run_cases)
            | set(self.no_run_exempt)
            | set(self.uncovered)
            | set(self.plugin_wide)
            | set(self.unmapped)
            | set(self.unread_graders)
            | set(self.added_text)
            | set(refused)
        )
        result: dict[str, dict[str, Any]] = {}
        for plugin in affected_plugins:
            block = self._plugin_result(plugin, comparable, refused)
            if block is not None:
                result["plugins/" + plugin] = block
        return result

    def _plugin_result(
        self,
        plugin: str,
        comparable: set[str] | None,
        refused: dict[str, list[str]],
    ) -> dict[str, Any] | None:
        run_set = self.run_cases.get(plugin, set())
        det_cases = sorted({c.name for c in run_set if not c.judged_only})
        judged = sorted({c.name for c in run_set if c.judged_only})
        run_names = set(det_cases) | set(judged)
        suite_only: list[str] = []
        if comparable is not None and plugin not in comparable:
            suite_only, det_cases = det_cases, []
        ram_names = sorted(
            {
                c.name
                for c in self.after_merge_cases.get(plugin, set())
                if c.name not in run_names
            }
        )
        scheduled_names = run_names | set(ram_names)
        no_run_names = sorted(
            {
                c.name
                for c in self.no_run_cases.get(plugin, set())
                if c.name not in scheduled_names
            }
        )
        block_lists = (
            det_cases,
            suite_only,
            judged,
            no_run_names,
            sorted(self.no_run_exempt.get(plugin, set())),
            sorted(self.uncovered.get(plugin, set())),
            ram_names,
            sorted(self.plugin_wide.get(plugin, set())),
            sorted(self.unmapped.get(plugin, set())),
            sorted(self.unread_graders.get(plugin, set())),
            refused.get(plugin, []),
            sorted(self.added_text.get(plugin, set())),
        )
        if not any(block_lists):
            return None
        scheduled_cases = [
            c for c in self.cases_by_plugin.get(plugin, []) if c.name in scheduled_names
        ]
        return {
            "cases": det_cases,
            "suite-only": suite_only,
            "judged": judged,
            "affected-no-run": no_run_names,
            "no-run-exempt": block_lists[4],
            "uncovered": block_lists[5],
            "run-after-merge": ram_names,
            "plugin-wide": block_lists[7],
            "unmapped": block_lists[8],
            "unread-graders": block_lists[9],
            "compare-refused": block_lists[10],
            "added-text": block_lists[11],
            "agent-runs": sum(case.runs * self.deps.arms for case in scheduled_cases),
        }
