export default {
  id: "terminal",
  reportName: "terminal",
  aliases: ["inline", "prose", "conversation"],
  where: "here",
  available: () => ({ ok: true, reason: "needs no tool" }),
  start: () => ({
    read: [
      "skills/interview/context/lane-terminal.md",
      "skills/interview/context/question-shape.md",
    ],
    rules:
      'Ask each round as inline prose per lane-terminal.md "Question surface: inline prose by default"; ' +
      "AskUserQuestion cards apply only here, when the user opted in and the round qualifies. " +
      "On a dense round, offer the alternatives this resolution lists.",
  }),
};
