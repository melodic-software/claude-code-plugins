const answer = (pullRequest) => ({ data: { repository: { pullRequest } } });

export const PULL_REQUEST_ANSWERS = {
  queued: answer({ state: "OPEN", isInMergeQueue: true }),
  merged: answer({ state: "MERGED", isInMergeQueue: false }),
  removed: answer({ state: "CLOSED", isInMergeQueue: false }),
  unknown: {
    ...answer(null),
    errors: [
      {
        type: "NOT_FOUND",
        path: ["repository", "pullRequest"],
        message: "Could not resolve to a PullRequest with the number of 20.",
      },
    ],
  },
};
