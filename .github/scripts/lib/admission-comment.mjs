export const ADMIT_MARKER = "<!-- intake-triage admission -->";

export const refusalText = (reasons) =>
  `Not admitted to the issue lane: ${reasons}. Admission takes the issue once each of those is met, when intake triages it again (\`.github/scripts/lib/admission-rules.json\`).`;

export async function sayWhy(github, repository, base, ...rest) {
  let comments;
  let text;
  let login;
  if (rest.length === 1 && !Array.isArray(rest[0]) && rest[0] && typeof rest[0] === "object") {
    ({ comments, text, login } = rest[0]);
  } else {
    [comments, text, login] = rest;
  }
  const body = `${ADMIT_MARKER}\n${text}`;
  const own = comments.find(
    (comment) =>
      comment.user?.login === login && String(comment.body ?? "").startsWith(ADMIT_MARKER),
  );
  if (!own) {
    await github("POST", `${base}/comments`, { body });
  } else if (own.body !== body) {
    await github("PATCH", `/repos/${repository}/issues/comments/${own.id}`, { body });
  }
}
