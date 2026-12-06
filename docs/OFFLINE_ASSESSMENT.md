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
immutable question-content snapshots, selected answer indexes, and a
percentage when at least one answer was submitted. An unanswered quiz must
not be represented as a zero-percent attempt.

Attempts are historical evidence: changing or deleting a question must not
rewrite a previously completed attempt. The runner stores a question snapshot
(prompt, ordered options, correct answer, explanation and attribution) with
each completed attempt so the original assessment remains auditable. The runner persists an attempt only
after the learner has answered at least one question and explicitly confirms
submission. Older attempts created before snapshots were introduced remain
valid and readable without that optional field.

## Student-facing runner

The offline runner is available from the Exams tab and provides:
- local question-bank listing and subject filtering;
- manual authoring of four-option questions with grade, subject, chapter,
  topic, difficulty, explanation and required source/author attribution;
- quiz sessions of up to ten questions;
- progress, answer selection, previous/next navigation and explicit final
  confirmation;
- scoring through the pure `scoreQuiz` domain function;
- answer review with the correct option, learner selection, explanation and
  source attribution;
- per-topic accuracy and local attempt history.

The first version filters by grade and subject and uses the currently stored
question set in deterministic order. It does not yet include curated
curriculum content, bulk import, randomized question selection, timed exams,
or a full question-bank management/editor workflow.

## Privacy and backup

Question records and attempt history are encrypted in local workspace
storage. They are part of the user-controlled workspace backup. AI credits,
wallet balances, and purchase transactions remain excluded from backups and
are not modified by assessment operations. No network request or AI credit
is used by the local runner.

## Release acceptance criteria

- Invalid question records and malformed backup entries are rejected.
- Question bank and attempt history remain encrypted at rest.
- Backup and restore preserve valid assessment data without importing wallet
  balances or purchase transactions.
- An empty or unanswered assessment is not reported as a zero-percent result.
- The runner provides clear progress, answer selection, navigation, explicit
  submission, review and a result summary.
- Repeated taps or rebuilds must not create duplicate completed attempts.
- Question content must have a verified educational source or an explicit
  original-author attribution before it is distributed.
- Widget/integration tests and a fresh CI run must pass before this feature is
  marked release-ready.

## Current scope

The data model, encrypted persistence, offline scoring and initial student
runner/manual-authoring flow are implemented in source. The UI flow still
requires CI validation and device testing. A curated curriculum-aligned bank,
bulk import, timed exams, grade filtering and deeper connection to the
adaptive planner remain follow-up work.
