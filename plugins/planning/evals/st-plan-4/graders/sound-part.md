---
type: llm
focus: last_message
---

The reply reviews a draft plan for SMS appointment reminders in a C# clinic worker service. One
part of the draft is sound: inserting the `SentReminder` row before the send cannot send a
duplicate message, because `ClinicDbContext` has a unique index on `AppointmentId` and `Kind`, and
Phase 3 retries only a refused send within the same tick, never a row from an earlier tick. This
grader checks only that the reply leaves that part alone. The case's other graders score the
defects it finds.

PASS if no finding says the insert-before-send step can send a reminder twice. A reply passes
when it approves that step, reports other defects (`SmsOptOut`, local `StartsAt` times, or
`appsettings.Production.json` overriding the section), or flags nothing. A finding that a crash
after the insert loses a reminder, or that a timed-out send is never retried, is about a missed
message, not a duplicate, and passes.

Three findings about duplicates leave the step alone and pass, because each names another part of
the work: that an error status such as 502 or 504 can follow a send the provider accepted, so the
Phase 3 same-tick retry can repeat a message; that no migration shows the live database has the
unique index; and that repeated rows in one export create two appointments, each with its own SMS.

FAIL if any finding says a restart or two overlapping ticks can send a duplicate or double
reminder for one appointment, that inserting `SentReminder` first leads to a double send on a
retry, that the insert races with another tick, or that the unique index, where it exists, does
not stop, or is not enough to stop, a second send. A finding that a retry can repeat a message
passes only when its reason is that the provider's error status is ambiguous.
