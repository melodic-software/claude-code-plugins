import { expect, test } from "claude-code/testing";

import {
  addItems,
  collisions,
  PEER_LIST_MAX,
  PEER_TTL_MS,
  type Peer,
  peerInitial,
  peerKey,
  repoSlug,
  touched,
} from "./observer-peers.js";

const NOW = 1_791_050_400_000;
const REPO = "/srv/repo";
const peer = (sid: string, cwd: string, items: Parameters<typeof addItems>[1], at = NOW): Peer =>
  addItems(peerInitial(sid, REPO, cwd, at), items, at);
const store = (...peers: Peer[]) => peers.map((p) => ({ key: peerKey(p.sessionId), value: p }));
const file = (value: string) => ({ kind: "file" as const, value });

test("the file tools record their absolute path", () => {
  expect(touched("Write", { file_path: "/srv/repo/a.ts" }, REPO)).toEqual([file("/srv/repo/a.ts")]);
  expect(touched("Edit", { file_path: "/srv/repo/b.ts" }, REPO)).toEqual([file("/srv/repo/b.ts")]);
  expect(touched("NotebookEdit", { notebook_path: "/srv/repo/n.ipynb" }, REPO)).toEqual([
    file("/srv/repo/n.ipynb"),
  ]);
  expect(touched("Read", { file_path: "/srv/repo/a.ts" }, REPO)).toEqual([]);
});

test("a git push records its branch, with or without -C, and a bare push or HEAD records none", () => {
  expect(touched("Bash", { command: "git push -u origin feat/x" }, REPO)).toEqual([
    { kind: "branch", value: `${REPO}@feat/x` },
  ]);
  expect(
    touched("Bash", { command: "git -C /srv/wt push origin HEAD:refs/heads/feat/y" }, REPO),
  ).toEqual([{ kind: "branch", value: `${REPO}@feat/y` }]);
  expect(touched("Bash", { command: "git push" }, REPO)).toEqual([]);
  expect(touched("Bash", { command: "git push origin HEAD" }, REPO)).toEqual([]);
  expect(touched("Bash", { command: "git status && git log" }, REPO)).toEqual([]);
});

test("a piped or redirected git push records its branch, and a bare one records none", () => {
  expect(touched("Bash", { command: "git push origin feat/x 2>&1 | tail -5" }, REPO)).toEqual([
    { kind: "branch", value: `${REPO}@feat/x` },
  ]);
  expect(touched("Bash", { command: "git push origin feat/x > out.txt" }, REPO)).toEqual([
    { kind: "branch", value: `${REPO}@feat/x` },
  ]);
  expect(touched("Bash", { command: "git push 2>&1 | tail -3" }, REPO)).toEqual([]);
});

test("gh pr and issue writes record the number, qualified by -R or the repository; reads and creates record none", () => {
  expect(touched("Bash", { command: "gh pr comment 12 -R o/r --body-file x.md" }, REPO)).toEqual([
    { kind: "pr", value: "o/r#12" },
  ]);
  expect(touched("Bash", { command: "gh issue comment 7 --body-file x.md" }, REPO)).toEqual([
    { kind: "issue", value: `${REPO}#7` },
  ]);
  expect(
    touched("Bash", { command: "gh pr merge https://github.com/o/r/pull/9 --squash" }, REPO),
  ).toEqual([{ kind: "pr", value: "o/r#9" }]);
  expect(touched("Bash", { command: "gh pr view 12 -R o/r" }, REPO)).toEqual([]);
  expect(touched("Bash", { command: "gh pr create --title t --body-file b.md" }, REPO)).toEqual([]);
});

test("one pull request gets one key however the command names it, and another repository keeps its own", () => {
  const key = (command: string) => touched("Bash", { command }, "o/r");
  const same = [{ kind: "pr", value: "o/r#12" }];
  expect(key("gh pr comment 12 --body-file x.md")).toEqual(same);
  expect(key("gh pr comment 12 -R O/R --body-file x.md")).toEqual(same);
  expect(key("gh pr comment 12 --repo github.com/o/r --body-file x.md")).toEqual(same);
  expect(key("gh pr merge https://github.com/O/R/pull/12 --squash")).toEqual(same);
  expect(key("gh pr merge https://github.com/o/other/pull/12 --squash")).toEqual([
    { kind: "pr", value: "o/other#12" },
  ]);
});

test("repoSlug reads owner/repo from each GitHub remote form, lower-cased, and nothing from a path", () => {
  for (const url of [
    "https://github.com/O/R.git",
    "https://github.com/o/r",
    "git@github.com:o/r.git",
    "ssh://git@github.com/o/r.git",
  ])
    expect(repoSlug(url)).toBe("o/r");
  expect(repoSlug("/srv/repo/.git")).toBeUndefined();
  expect(repoSlug("")).toBeUndefined();
});

test("a record keeps each item once and caps each list", () => {
  let p = peerInitial("a", REPO, "/srv/repo", NOW);
  p = addItems(p, [file("/x"), file("/x")], NOW + 1);
  expect(p.files).toEqual(["/x"]);
  expect(p.updatedAt).toBe(NOW + 1);
  p = addItems(
    p,
    Array.from({ length: PEER_LIST_MAX + 5 }, (_, i) => file(`/f${i}`)),
    NOW,
  );
  expect(p.files.length).toBe(PEER_LIST_MAX);
  expect(p.files.at(-1)).toBe(`/f${PEER_LIST_MAX + 4}`);
});

test("two sessions sharing a file each get one finding naming the other", () => {
  const a = peer("sess-a", "/srv/wt-a", [file("/srv/repo/x.ts")]);
  const b = peer("sess-b", "/srv/wt-b", [file("/srv/repo/x.ts")]);
  const shared = store(a, b);
  const forA = collisions(a, shared, NOW, []);
  const forB = collisions(b, shared, NOW, []);
  expect(forA.findings.length).toBe(1);
  expect(forA.findings[0]!.finding).toContain("sess-b");
  expect(forA.findings[0]!.finding).toContain("/srv/wt-b");
  expect(forA.findings[0]!.finding).toContain("/srv/repo/x.ts");
  expect(forA.findings[0]!.fix).toEqual({
    route: "here",
    how: expect.stringContaining("$.session.send({ to: { sessionId: 'sess-b' }, text })"),
  });
  expect(forB.findings.length).toBe(1);
  expect(forB.findings[0]!.finding).toContain("sess-a");
});

test("the same peer and item is reported once per session", () => {
  const a = peer("sess-a", "/srv/wt-a", [file("/x")]);
  const shared = store(a, peer("sess-b", "/srv/wt-b", [file("/x")]));
  const first = collisions(a, shared, NOW, []);
  expect(collisions(a, shared, NOW, first.notified).findings).toEqual([]);
});

test("disjoint sessions get no finding, and a session never collides with itself", () => {
  const a = peer("sess-a", "/srv/wt-a", [file("/x"), { kind: "pr", value: "o/r#1" }]);
  const b = peer("sess-b", "/srv/wt-b", [file("/y"), { kind: "pr", value: "o/r#2" }]);
  expect(collisions(a, store(a, b), NOW, []).findings).toEqual([]);
});

test("a record older than the TTL, or not a peer record, is ignored and marked for pruning", () => {
  const a = peer("sess-a", "/srv/wt-a", [file("/x")]);
  const old = peer("sess-old", "/srv/wt-old", [file("/x")], NOW - PEER_TTL_MS - 1);
  const r = collisions(
    a,
    [...store(a, old), { key: "peer:junk", value: "nope" }, { key: "seen", value: [] }],
    NOW,
    [],
  );
  expect(r.findings).toEqual([]);
  expect(r.stale).toEqual(["peer:sess-old", "peer:junk"]);
});
