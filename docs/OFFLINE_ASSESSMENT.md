# Offline assessment data

The offline assessment feature stores multiple-choice questions and completed
attempt summaries on the device.

## Question record

Each question has a stable unique ID, grade, subject, chapter, topic,
difficulty, prompt, 2–8 options, a zero-based correct option index,
explanation, source attribution, tags, and an optional ISO-8601 update time.
The application validates records before saving or restoring them.

## Attempt record

An attempt has a stable ID, creation time, grade, subject, question IDs,
selected answer indexes, and a percentage when at least one answer was
submitted. An unanswered quiz must not be represented as a zero-percent
attempt.

## Privacy and backup

Question records and attempt history are encrypted in local workspace
storage. They are part of the user-controlled workspace backup. AI credits,
wallet balances, and purchase transactions remain excluded from backups and
are not modified by assessment operations.

## Current scope

The data model and persistence layer do not constitute a complete student quiz
experience. The question runner, navigation, result review, and curated
curriculum-aligned content are separate follow-up work.
