# Offline assessment data

The offline assessment feature stores multiple-choice questions and completed
attempt summaries on the device.

## Question record

Each question has a stable unique ID, grade, subject, chapter, topic,
difficulty, prompt, 2–8 options, a zero-based correct option index,
explanation, source attribution, tags, and an optional ISO-8601 update time.
The application validates records before saving or restoring them.

Question IDs must remain stable when content is edited so that historical
attempts can continue to refer to the same learning item. Content imports
should reject malformed records rather than silently changing the correct
answer or option order.

## Attempt record

An attempt has a stable ID, creation time, grade, subject, question IDs,
selected answer indexes, and a percentage when at least one answer was
submitted. An unanswered quiz must not be represented as a zero-percent
attempt.

Attempts are historical evidence: changing or deleting a question must not
rewrite a previously completed attempt. The quiz runner should persist an
attempt only after the learner explicitly submits or confirms completion.

## Privacy and backup

Question records and attempt history are encrypted in local workspace
storage. They are part of the user-controlled workspace backup. AI credits,
wallet balances, and purchase transactions remain excluded from backups and
are not modified by assessment operations.

## Release acceptance criteria

- Invalid question records and malformed backup entries are rejected.
- Question bank and attempt history remain encrypted at rest.
- Backup and restore preserve valid assessment data without importing wallet
  balances or purchase transactions.
- An empty or unanswered assessment is not reported as a zero-percent result.
- The student-facing runner must provide clear progress, answer selection,
  review, explicit submission, and an accessible result summary.
- Question content must have a verified educational source or an explicit
  original-author attribution before it is distributed.

## Current scope

The data model and persistence layer do not constitute a complete student quiz
experience. The question runner, navigation, result review, and curated
curriculum-aligned content are separate follow-up work.
