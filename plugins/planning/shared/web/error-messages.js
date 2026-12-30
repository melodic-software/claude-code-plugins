window.ErrorMessages = (() => {
  const MESSAGES = {
    "bad-json": "The page sent something the session could not read. Reload and try again.",
    empty: "Write something first.",
    "too-long": "That is too long.",
    "no-such-option": "That option is gone. Reload the page.",
    "cannot-vote-own": "You cannot vote for your own answer.",
    "unknown-session": "The session no longer knows this browser. Join again.",
    "merged-into-owner": "This browser was merged into the owner. Open your owner link here.",
    removed: "The host removed you from this session.",
    "no-such-person": "That person is not in this session.",
    waiting: "The host has not let you in yet. This page opens by itself once they do.",
    "reaction-cap": "That message has as many reactions as it takes.",
    "notes-full": "This session holds as many notes as it takes, so this one was not pinned.",
    ended: "This session has ended.",
    "bad-guest-key": "This invite link is no longer valid. Ask the host for the new one.",
    "bad-pair-code": "That code is wrong or has expired. Make a new one on your first device.",
    "no-site-data":
      "This browser is not keeping site data, so it cannot stay signed in as the host. Allow site data for this page, or open your owner link here.",
    "host-device-only": "Do that on the device where you opened your owner link.",
    "devices-full": "As many other devices as a session takes are signed in. Sign one out first.",
    "owner-only": "Only the host can do that.",
    "moderator-only": "Only the host or a leader can do that.",
    "uploads-off": "Uploads are off in this session.",
    "chat-off": "Chat is off in this session.",
    "voting-off": "Voting is off in this session.",
    locked: "This question was locked. Suggest a change instead.",
    "round-sent": "This round went to Claude, so it is read-only now.",
    "round-not-open": "This round has not opened yet.",
    "not-locked": "This question is not locked.",
    "no-votes": "No answer has a vote yet.",
    tie: "Answers are tied.",
    "round-full": "The next round is full.",
    "wrong-status": "That already changed. The page shows where it stands now.",
    "wrong-purpose": "That does not apply to this kind of question.",
    "body-too-large": "That is too large to send.",
    "slow-down": "You sent that a moment ago. Try again in a second.",
    "join-rate":
      "Too many people joined from your network just now. Wait a minute, then try again.",
    "too-many-pending": "You have 10 requests waiting already.",
    "too-many-reports": "This session holds as many problem reports as it takes.",
    "too-many-proposals": "This session holds as many proposals as it takes.",
    "no-such-upload": "That file is gone. The page shows what is there now.",
    "file-type": "Guests can send pictures, PDF, text, CSV and Office files.",
    "upload-too-large":
      "That is more than this session takes. Guests can send up to 100 MB in all.",
    "hash-mismatch": "The file did not arrive intact. Offer it again.",
    "chunk-gap": "A piece went missing on the way. It is sent again.",
    "bytes-required": "The page sent something the session could not read. Reload and try again.",
    "state-invalid": "The session could not save that. Nothing was changed.",
    full: "This session is full right now. Try again later, or ask the host.",
    busy: "The session is busy. Try again in a moment.",
    "bad-action":
      "That does not work on this question. Reload the page to see how it takes answers now.",
    "bad-field": "The page sent something the session does not take. Reload and try again.",
    "bad-request": "The page sent something the session could not read. Reload and try again.",
    "json-required": "The page sent something the session could not read. Reload and try again.",
    "bad-host": "This address does not serve the session. Open the link the host shared.",
    "body-timeout": "That took too long to arrive. Check your connection and try again.",
    "no-such-card": "That answer is gone. The page shows what is there now.",
    "no-such-question": "That question is gone. Reload the page.",
    "no-such-proposal": "That proposal is gone. The page shows what is there now.",
    "no-such-request": "That request is gone. The page shows what is there now.",
    "not-found": "That is gone. The page shows what is there now.",
    "not-agreed": "Not everyone here has voted for that answer yet.",
  };
  const FIELD_MESSAGES = {
    "empty:other": "Write your own option first.",
    "empty:reason": "Say why you disagree first.",
    "too-long:reason": "Keep the reason to 200 characters or fewer.",
    "too-long:other": "Your own option is too long.",
    "too-long:comment": "That comment is too long.",
    "too-many-pending:file": "You have 10 files waiting already.",
    "too-many-pending:text": "You have 10 proposals waiting already.",
    "upload-too-large:accept":
      "This session holds 5 GB of files at most, and this one would pass that. Decline it, or a file still on its way.",
    "too-long:attachments": "An answer carries four files at most.",
    "file-type:file": "That file's contents are not what its name says.",
  };
  const GENERIC = new Set([
    "bad-json",
    "bytes-required",
    "bad-field",
    "bad-request",
    "json-required",
  ]);
  const errorText = (e) =>
    FIELD_MESSAGES[`${e?.error}:${e?.field}`] ||
    (GENERIC.has(e?.error) && e?.status < 500 && e?.message) ||
    MESSAGES[e?.error] ||
    e?.message ||
    (e?.status
      ? "The session refused that."
      : "The session is out of reach. Check your connection.");

  return { errorText };
})();
