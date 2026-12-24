#!/usr/bin/env python3
"""Tests for parse_discovery.py and check_linkmap.py.
Stdlib unittest; run: python test_discovery.py"""

import copy
import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
PARSER = str(HERE / "parse_discovery.py")
GATE = str(HERE / "check_linkmap.py")

LLMS_TXT = (
    b"# Agent Plugins\n"
    b"\n"
    b"> Docs index\n"
    b"\n"
    b"- [Home](https://agent-plugins.org/)\n"
    b"- [Spec](/spec)\n"
    b"- [Schema](https://agent-plugins.org/schema?version=v1&utm_source=x)\n"
    b"- Autolink: <https://agent-plugins.org/governance>\n"
    b"- Bare https://example.com/external page link.\n"
    b"- Inline code `https://example.com/inline-code` stays backtick-free.\n"
    b"- [Anchor](#section) and [mail](mailto:a@b.c) are not resources\n"
    b"- [Dupe](https://agent-plugins.org/spec/)\n"
)

SITEMAP_XML = (
    b'<?xml version="1.0" encoding="UTF-8"?>\n'
    b'<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
    b"  <url><loc>https://agent-plugins.org/</loc></url>\n"
    b"  <url><loc>https://agent-plugins.org/spec</loc></url>\n"
    b"  <url><loc>https://agent-plugins.org/faq</loc></url>\n"
    b"</urlset>\n"
)


def write(dirpath, name, data):
    path = Path(dirpath) / name
    if isinstance(data, bytes):
        with path.open("wb") as fh:
            fh.write(data)
    elif isinstance(data, str):
        with path.open("w", encoding="utf-8") as fh:
            fh.write(data)
    else:
        with path.open("w", encoding="utf-8") as fh:
            json.dump(data, fh)
    return str(path)


def read_json(path):
    with Path(path).open(encoding="utf-8") as fh:
        return json.load(fh)


class Base(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.dir = tempfile.mkdtemp()
        cls.addClassCleanup(shutil.rmtree, cls.dir, True)

    def run_parser_raw(self, snapshot_path, rung, base_url, expect_code):
        proc = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [
                sys.executable,
                PARSER,
                snapshot_path,
                "--rung",
                rung,
                "--base-url",
                base_url,
            ],
            capture_output=True,
        )
        if proc.returncode != expect_code:
            raise AssertionError(
                f"exit {proc.returncode}, expected {expect_code}; "
                f"stderr: {proc.stderr!r}"
            )
        return proc

    def run_parser(self, snapshot_path, rung, base_url):
        proc = self.run_parser_raw(snapshot_path, rung, base_url, 0)
        return json.loads(proc.stdout)

    def run_gate(self, linkmap_path, discovery_paths, expect_code=0):
        cmd = [sys.executable, GATE, "--linkmap", linkmap_path]
        for p in discovery_paths:
            cmd += ["--discovery", p]
        proc = subprocess.run(cmd, capture_output=True)  # noqa: S603  # trusted local script via sys.executable
        if proc.returncode != expect_code:
            raise AssertionError(
                f"exit {proc.returncode}, expected {expect_code}; "
                f"stdout: {proc.stdout!r} stderr: {proc.stderr!r}"
            )
        return proc


class TestParserLlmsTxt(Base):
    def test_extraction_normalization_dedupe_sort(self):
        snap = write(self.dir, "llms.txt", LLMS_TXT)
        out = self.run_parser(snap, "llms-txt", "https://agent-plugins.org/")
        self.assertEqual(out["schema"], "discovery-output/v1")
        self.assertEqual(out["rung"], "llms-txt")
        urls = out["urls"]
        self.assertEqual(urls, sorted(urls))
        self.assertEqual(out["url_count"], len(urls))
        self.assertIn("https://agent-plugins.org/spec", urls)
        self.assertEqual(urls.count("https://agent-plugins.org/spec"), 1)
        self.assertIn("https://agent-plugins.org/schema?version=v1", urls)
        self.assertIn("https://agent-plugins.org/governance", urls)
        self.assertIn("https://example.com/external", urls)
        self.assertNotIn("mailto:a@b.c", urls)
        self.assertIn("https://example.com/inline-code", urls)
        for u in urls:
            self.assertNotIn("utm_", u)
            self.assertNotIn("#", u)
            self.assertNotIn("`", u)

    def test_determinism(self):
        snap = write(self.dir, "llms2.txt", LLMS_TXT)
        p1 = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [
                sys.executable,
                PARSER,
                snap,
                "--rung",
                "llms-txt",
                "--base-url",
                "https://agent-plugins.org/",
            ],
            capture_output=True,
        )
        p2 = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [
                sys.executable,
                PARSER,
                snap,
                "--rung",
                "llms-txt",
                "--base-url",
                "https://agent-plugins.org/",
            ],
            capture_output=True,
        )
        self.assertEqual(p1.stdout, p2.stdout)
        self.assertGreater(len(p1.stdout), 0)

    def test_empty_snapshot_fails(self):
        snap = write(self.dir, "empty.txt", b"  \n")
        proc = self.run_parser_raw(snap, "llms-txt", "https://x.org/", 2)
        self.assertIn(b"empty", proc.stderr)

    def test_no_urls_fails_loudly(self):
        snap = write(self.dir, "nourls.txt", b"# Just a title\nprose only\n")
        proc = self.run_parser_raw(snap, "llms-txt", "https://x.org/", 2)
        self.assertIn(b"no http(s) URLs", proc.stderr)

    def test_link_with_malformed_host_is_skipped(self):
        snap = write(
            self.dir,
            "bad-host.txt",
            "- [Spec](https://example.com/spec)\n- See http://[host]/x\n",
        )
        out = self.run_parser(snap, "llms-txt", "https://example.com/")
        self.assertEqual(out["urls"], ["https://example.com/spec"])

    def test_bad_base_url_fails(self):
        snap = write(self.dir, "llms3.txt", LLMS_TXT)
        proc = self.run_parser_raw(snap, "llms-txt", "ftp://x.org/", 2)
        self.assertIn(b"base-url", proc.stderr)


class TestParserSitemap(Base):
    def test_xml_locs(self):
        snap = write(self.dir, "sitemap.xml", SITEMAP_XML)
        out = self.run_parser(snap, "sitemap-xml", "https://agent-plugins.org/")
        self.assertEqual(
            out["urls"],
            [
                "https://agent-plugins.org",
                "https://agent-plugins.org/faq",
                "https://agent-plugins.org/spec",
            ],
        )

    def test_malformed_xml_fails_loudly(self):
        snap = write(self.dir, "bad.xml", b"<urlset><url><loc>x</loc>")
        proc = self.run_parser_raw(snap, "sitemap-xml", "https://x.org/", 2)
        self.assertIn(b"does not parse", proc.stderr)

    def test_doctype_rejected(self):
        snap = write(
            self.dir,
            "xxe.xml",
            b'<?xml version="1.0"?><!DOCTYPE foo [<!ENTITY x SYSTEM '
            b'"file:///etc/passwd">]><urlset><url><loc>'
            b"https://x.org/&x;</loc></url></urlset>",
        )
        proc = self.run_parser_raw(snap, "sitemap-xml", "https://x.org/", 2)
        self.assertIn(b"DOCTYPE", proc.stderr)

    def test_doctype_rejected_beyond_prefix_window(self):
        padding = b"<!-- " + b"x" * 5000 + b" -->\n"
        snap = write(
            self.dir,
            "xxe-padded.xml",
            b'<?xml version="1.0"?>\n'
            + padding
            + b'<!DOCTYPE foo [<!ENTITY x "PWNED">]>'
            b"<urlset><url><loc>https://x.org/&x;</loc></url></urlset>",
        )
        proc = self.run_parser_raw(snap, "sitemap-xml", "https://x.org/", 2)
        self.assertIn(b"DOCTYPE", proc.stderr)

    def test_sitemap_md(self):
        snap = write(self.dir, "sitemap.md", b"# Sitemap\n- [A](/a)\n- [B](/b)\n")
        out = self.run_parser(snap, "sitemap-md", "https://x.org/")
        self.assertEqual(out["urls"], ["https://x.org/a", "https://x.org/b"])


class LinkMapHarness(Base):
    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        cls.llms_snap = write(cls.dir, "llms.txt", LLMS_TXT)
        cls.xml_snap = write(cls.dir, "sitemap.xml", SITEMAP_XML)
        for name, snap, rung in (
            ("d-llms.json", cls.llms_snap, "llms-txt"),
            ("d-xml.json", cls.xml_snap, "sitemap-xml"),
        ):
            proc = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
                [
                    sys.executable,
                    PARSER,
                    snap,
                    "--rung",
                    rung,
                    "--base-url",
                    "https://agent-plugins.org/",
                    "--out",
                    str(Path(cls.dir) / name),
                ],
                capture_output=True,
            )
            assert proc.returncode == 0, proc.stderr
        cls.d_llms = str(Path(cls.dir) / "d-llms.json")
        cls.d_xml = str(Path(cls.dir) / "d-xml.json")
        llms_urls = set(read_json(cls.d_llms)["urls"])
        xml_urls = set(read_json(cls.d_xml)["urls"])

        seeds = ["https://agent-plugins.org"]
        ground = {}
        for u in seeds:
            ground.setdefault(u, set()).add("seed")
        for u in llms_urls:
            ground.setdefault(u, set()).add("llms-txt")
        for u in xml_urls:
            ground.setdefault(u, set()).add("sitemap-xml")

        rows = []
        for url in sorted(ground):
            cls_ = "referenced-external" if "example.com" in url else "in-corpus"
            rows.append(
                {
                    "url": url,
                    "rungs": sorted(ground[url]),
                    "classification": cls_,
                    "reason": "fixture classification",
                }
            )
        cls.linkmap = {
            "schema": "link-map/v1",
            "topic": "fixture corpus",
            "seeds": seeds,
            "bounds": {"max_resources": 10},
            "rows": rows,
        }

    def write_map(self, mapping, name="map.json"):
        return write(self.dir, name, mapping)


class TestLinkMapGate(LinkMapHarness):
    def test_clean_pass_names_coverage(self):
        path = self.write_map(self.linkmap)
        proc = self.run_gate(path, [self.d_llms, self.d_xml], expect_code=0)
        out = proc.stdout.decode()
        self.assertIn("PASS", out)
        self.assertIn("both directions", out)
        self.assertIn("max_resources", out)

    def test_unclassified_url_fails(self):
        m = copy.deepcopy(self.linkmap)
        dropped = m["rows"].pop(3)
        path = self.write_map(m, "map-drop.json")
        proc = self.run_gate(path, [self.d_llms, self.d_xml], expect_code=1)
        self.assertIn(b"unclassified", proc.stderr)
        self.assertIn(dropped["url"].encode(), proc.stderr)

    def test_phantom_row_fails(self):
        m = copy.deepcopy(self.linkmap)
        m["rows"].append(
            {
                "url": "https://phantom.example/x",
                "rungs": ["llms-txt"],
                "classification": "ignore",
                "reason": "r",
            }
        )
        path = self.write_map(m, "map-phantom.json")
        proc = self.run_gate(path, [self.d_llms, self.d_xml], expect_code=1)
        self.assertIn(b"phantom", proc.stderr)

    def test_wrong_rungs_fail(self):
        m = copy.deepcopy(self.linkmap)
        m["rows"][0]["rungs"] = (
            ["llms-txt"] if m["rows"][0]["rungs"] != ["llms-txt"] else ["sitemap-xml"]
        )
        path = self.write_map(m, "map-rungs.json")
        proc = self.run_gate(path, [self.d_llms, self.d_xml], expect_code=1)
        self.assertIn(b"provenance", proc.stderr)

    def test_bad_classification_fails(self):
        m = copy.deepcopy(self.linkmap)
        m["rows"][0]["classification"] = "maybe-relevant"
        path = self.write_map(m, "map-badclass.json")
        proc = self.run_gate(path, [self.d_llms, self.d_xml], expect_code=1)
        self.assertIn(b"'maybe-relevant'", proc.stderr)

    def test_empty_reason_fails(self):
        m = copy.deepcopy(self.linkmap)
        m["rows"][0]["reason"] = " "
        path = self.write_map(m, "map-noreason.json")
        proc = self.run_gate(path, [self.d_llms, self.d_xml], expect_code=1)
        self.assertIn(b"reason is empty", proc.stderr)

    def test_bounds_breach_fails(self):
        m = copy.deepcopy(self.linkmap)
        m["bounds"]["max_resources"] = 2
        path = self.write_map(m, "map-bounds.json")
        proc = self.run_gate(path, [self.d_llms, self.d_xml], expect_code=1)
        self.assertIn(b"BOUNDS BREACH", proc.stderr)

    def test_missing_bounds_fails(self):
        m = copy.deepcopy(self.linkmap)
        m["bounds"] = {}
        path = self.write_map(m, "map-nobounds.json")
        proc = self.run_gate(path, [self.d_llms, self.d_xml], expect_code=2)
        self.assertIn(b"max_resources", proc.stderr)

    def test_duplicate_url_fails(self):
        m = copy.deepcopy(self.linkmap)
        m["rows"].append(copy.deepcopy(m["rows"][0]))
        path = self.write_map(m, "map-dup.json")
        proc = self.run_gate(path, [self.d_llms, self.d_xml], expect_code=1)
        self.assertIn(b"duplicate url", proc.stderr)

    def test_unparsable_linkmap_fails(self):
        path = write(self.dir, "map-broken.json", "| not | json |")
        proc = self.run_gate(path, [self.d_llms], expect_code=2)
        self.assertIn(b"not parseable JSON", proc.stderr)

    def test_unparsable_linkmap_message(self):
        path = write(self.dir, "map-broken-text.json", "{")
        proc = self.run_gate(path, [self.d_llms], expect_code=2)
        self.assertEqual(
            proc.stderr.decode("utf-8").splitlines(),
            [
                f"check_linkmap: ERROR: link map {path!r} is not parseable JSON: "
                "Expecting property name enclosed in double quotes: "
                "line 1 column 2 (char 1)."
            ],
        )

    def test_unreadable_linkmap_message(self):
        path = str(Path(self.dir) / "absent.json")
        proc = self.run_gate(path, [self.d_llms], expect_code=2)
        self.assertTrue(
            proc.stderr.decode("utf-8").startswith(
                f"check_linkmap: ERROR: cannot read link map {path!r}: "
            )
        )

    def test_unwritable_output_fails(self):
        snap = write(self.dir, "unwritable.txt", "- [A](https://agent-plugins.org/a)")
        out = str(Path(self.dir) / "absent-dir" / "out.json")
        proc = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [
                sys.executable,
                PARSER,
                snap,
                "--rung",
                "llms-txt",
                "--base-url",
                "https://agent-plugins.org/",
                "--out",
                out,
            ],
            capture_output=True,
        )
        self.assertEqual(proc.returncode, 2)
        self.assertTrue(
            proc.stderr.decode("utf-8").startswith(
                f"parse_discovery: ERROR: cannot write output {out!r}: "
            )
        )

    def test_duplicate_json_key_fails(self):
        raw = json.dumps(self.linkmap)
        raw = raw[:-1] + ', "schema": "link-map/v1"}'
        path = write(self.dir, "map-dupkey.json", raw)
        proc = self.run_gate(path, [self.d_llms], expect_code=2)
        self.assertIn(b"duplicate JSON key", proc.stderr)

    def test_inconsistent_discovery_output_fails(self):
        doc = read_json(self.d_llms)
        doc["url_count"] = 999
        path = write(self.dir, "d-lying.json", doc)
        mpath = self.write_map(self.linkmap, "map-ok.json")
        proc = self.run_gate(mpath, [path], expect_code=2)
        self.assertIn(b"internally inconsistent", proc.stderr)

    def test_normalize_url_mode(self):
        proc = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [
                sys.executable,
                PARSER,
                "--normalize-url",
                "HTTPS://X.org/path/?utm_source=a&v=1#frag",
            ],
            capture_output=True,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual(proc.stdout.strip(), b"https://x.org/path?v=1")

    def test_normalize_url_mode_rejects_non_http(self):
        proc = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [sys.executable, PARSER, "--normalize-url", "ftp://x.org/a"],
            capture_output=True,
        )
        self.assertEqual(proc.returncode, 2)

    def test_unnormalized_seed_rejected(self):
        m = copy.deepcopy(self.linkmap)
        m["seeds"] = ["https://agent-plugins.org/"]
        path = self.write_map(m, "map-rawseed.json")
        proc = self.run_gate(path, [self.d_llms, self.d_xml], expect_code=2)
        self.assertIn(b"not in normalized form", proc.stderr)

    def test_unnormalized_row_url_fails(self):
        m = copy.deepcopy(self.linkmap)
        m["rows"][0]["url"] = m["rows"][0]["url"].upper()
        path = self.write_map(m, "map-rawrow.json")
        proc = self.run_gate(path, [self.d_llms, self.d_xml], expect_code=1)
        self.assertIn(b"not in normalized form", proc.stderr)

    def test_no_discovery_inputs_rejected(self):
        path = self.write_map(self.linkmap, "map-nodisco.json")
        proc = self.run_gate(path, [], expect_code=2)
        self.assertIn(b"at least one --discovery", proc.stderr)

    def test_discovery_unknown_key_rejected(self):
        doc = read_json(self.d_llms)
        doc["extra_key"] = 1
        path = write(self.dir, "d-extra.json", doc)
        mpath = self.write_map(self.linkmap, "map-dextra.json")
        proc = self.run_gate(mpath, [path], expect_code=2)
        self.assertIn(b"unknown keys", proc.stderr)

    def test_discovery_missing_key_rejected(self):
        doc = read_json(self.d_llms)
        del doc["snapshot"]
        path = write(self.dir, "d-missing.json", doc)
        mpath = self.write_map(self.linkmap, "map-dmissing.json")
        proc = self.run_gate(mpath, [path], expect_code=2)
        self.assertIn(b"missing keys", proc.stderr)

    def test_unknown_row_key_fails(self):
        m = copy.deepcopy(self.linkmap)
        m["rows"][0]["not_a_real_key"] = "in-corpus"
        path = self.write_map(m, "map-typo.json")
        proc = self.run_gate(path, [self.d_llms, self.d_xml], expect_code=1)
        self.assertIn(b"not_a_real_key", proc.stderr)


TREE_FIXTURE = str(HERE / "fixtures" / "github-tree-pstack.json")
REF = "1" * 40
PSTACK_GLOBS = [
    "--include",
    "pstack/skills/**",
    "--include",
    "pstack/agents/**",
    "--include",
    "pstack/docs/**",
    "--exclude",
    "**/.DS_Store",
]
RAW = f"https://raw.githubusercontent.com/cursor/plugins/{REF}/"
REPO_SEED = f"https://github.com/cursor/plugins/tree/{REF}"


class TestRepoTreeRung(Base):
    def run_tree(self, snapshot=TREE_FIXTURE, extra=(), expect_code=0, ref=REF):
        cmd = [
            sys.executable,
            PARSER,
            snapshot,
            "--rung",
            "repo-tree",
            "--owner",
            "cursor",
            "--repo",
            "plugins",
            "--ref",
            ref,
            *list(extra),
        ]
        proc = subprocess.run(cmd, capture_output=True)  # noqa: S603  # trusted local script via sys.executable
        if proc.returncode != expect_code:
            raise AssertionError(
                f"exit {proc.returncode}, expected {expect_code}; stderr: {proc.stderr!r}"
            )
        return proc

    def discovery(self):
        out = str(Path(self.dir) / "d-tree.json")
        self.run_tree(extra=[*PSTACK_GLOBS, "--out", out])
        return out, read_json(out)

    def test_blobs_filtered_by_globs(self):
        _, doc = self.discovery()
        self.assertEqual(doc["rung"], "repo-tree")
        self.assertEqual(doc["base_url"], RAW)
        self.assertEqual(doc["repository"]["seed_url"], REPO_SEED)
        self.assertEqual(
            doc["urls"],
            [
                RAW + "pstack/agents/reviewer.md",
                RAW + "pstack/docs/getting%20started.md",
                RAW + "pstack/skills/plan/SKILL.md",
                RAW + "pstack/skills/plan/reference/steps.md",
                RAW + "pstack/skills/review/SKILL.md",
            ],
        )

    def test_truncated_listing_fails(self):
        doc = read_json(TREE_FIXTURE)
        doc["truncated"] = True
        snap = write(self.dir, "tree-truncated.json", doc)
        proc = self.run_tree(snap, PSTACK_GLOBS, expect_code=2)
        self.assertIn(b"truncated", proc.stderr)

    def test_unpinned_ref_fails(self):
        proc = self.run_tree(extra=PSTACK_GLOBS, expect_code=2, ref="main")
        self.assertIn(b"full commit SHA", proc.stderr)

    def test_no_include_fails(self):
        proc = self.run_tree(expect_code=2)
        self.assertIn(b"--include", proc.stderr)

    def test_no_match_fails(self):
        proc = self.run_tree(extra=["--include", "nope/**"], expect_code=2)
        self.assertIn(b"matched", proc.stderr)

    def test_one_dead_include_fails(self):
        extra = [*PSTACK_GLOBS, "--include", "pstack/skill/**"]
        proc = self.run_tree(extra=extra, expect_code=2)
        self.assertIn(b"'pstack/skill/**' matched no blob", proc.stderr)

    def test_repo_seed_only_map_passes_with_every_file_classified(self):
        path, doc = self.discovery()
        rows = [
            {
                "url": REPO_SEED,
                "rungs": ["seed"],
                "classification": "ignore",
                "reason": "repository seed; its files are enumerated by repo-tree",
            }
        ] + [
            {
                "url": url,
                "rungs": ["repo-tree"],
                "classification": "in-corpus",
                "reason": "pstack skill, agent or doc file",
            }
            for url in doc["urls"]
        ]
        linkmap = {
            "schema": "link-map/v1",
            "seeds": [REPO_SEED],
            "bounds": {"max_resources": 10},
            "rows": rows,
        }
        mpath = write(self.dir, "map-tree.json", linkmap)
        proc = self.run_gate(mpath, [path], expect_code=0)
        self.assertIn(b"repo-tree: 5 urls", proc.stdout)

        dropped = copy.deepcopy(linkmap)
        dropped["rows"].pop()
        mpath = write(self.dir, "map-tree-drop.json", dropped)
        proc = self.run_gate(mpath, [path], expect_code=1)
        self.assertIn(b"unclassified", proc.stderr)

    def test_undeclared_repository_seed_rejected(self):
        path, doc = self.discovery()
        linkmap = {
            "schema": "link-map/v1",
            "seeds": ["https://agent-plugins.org"],
            "bounds": {"max_resources": 10},
            "rows": [
                {
                    "url": u,
                    "rungs": ["repo-tree"],
                    "classification": "ignore",
                    "reason": "r",
                }
                for u in doc["urls"]
            ],
        }
        mpath = write(self.dir, "map-tree-noseed.json", linkmap)
        proc = self.run_gate(mpath, [path], expect_code=2)
        self.assertIn(b"does not declare", proc.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
