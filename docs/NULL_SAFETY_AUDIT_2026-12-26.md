# Null-safety audit — 2026-12-26

## Scope

Postfix `!` assertions in the AI, learning, billing, backup and profile paths
were reviewed separately from logical negation (`!x`, `x is! T`). The goal was
to distinguish assertions backed by a real guard from assertions that merely
assume a nullable value is present.

## Changes applied

| # | Location | Result |
|---|----------|--------|
| 1 | `lib/education/ai_advisor_service.dart` | Read `walletError` into a local and guard it before constructing `LocalDataException`; removed the `ledger!`/`walletError!` chain. |
| 2 | `lib/education/learning_coach_page.dart` | Read the optional coach plan once and guard both the add-step and render paths instead of asserting `snapshot.plan!`. |
| 3 | `lib/education/learning_coach_page.dart` | Format a nullable trend through a local `trendLabel` helper; no `subject.trend!` assertions remain in that label. |
| 4 | `lib/education/learning_coach_page.dart` | Capture `report.adherence` before the sample-size/null guard and use the promoted local value. |
| 5 | `lib/education/learning_coach_page.dart` | Compare optional upcoming-exam dates through local nullable values. |
| 6 | `lib/education/learning_engine.dart` | Make chronology sorting null-safe instead of asserting dates inside the comparator. |
| 7 | `lib/education/learning_engine.dart` | Make daily-suggestion date sorting null-safe; the existing filtered-entry guard remains in place. |
| 8 | `lib/education/family_progress_report.dart` | Make upcoming-deadline sorting null-safe. |
| 9 | `lib/education/mastery_estimator.dart` | Guard `referenceTime` and `review.reviewedAt` before half-life decay; missing required timestamps are skipped as before. |
| 10 | `lib/education/offline_quiz_page.dart` | Use the nullable FormState check (`?.validate() != true`) instead of `currentState!`. |
| 11 | `lib/education_app.dart` | Guard grade/year map lookups and dropdown changes; empty or unknown grade data no longer relies on `gradeYears[...]!`. |
| 12 | `lib/education_app.dart` | Capture `nextExamDate` before the daily-suggestion null guard. |
| 13 | `lib/education_app.dart` | Capture the nullable exam average before formatting it. |

Additional nullable values found during the same pass were also made explicit:
advisor retry applied-request IDs, teaching-session ID/profile snapshots, and
quiz coverage percentage now use locals and guards instead of postfix `!`.

## Assertions intentionally retained

The remaining assertions were checked in context and are supported by an
earlier guard, a successful `RegExp.firstMatch`, insertion into the same map, or
a non-nullable local invariant. Examples include regex capture groups, dates
filtered before `.first`, and wallet/error values read immediately after a
null check. They are not treated as a substitute for input validation.

In particular, the empty `choices`/`candidates` responses are rejected before
`.first`; regression tests cover those parser boundaries. The exam percentage
path explicitly rejects `max <= 0` before division.

## Verification limitation

This sandbox has Python but no Dart/Flutter SDK. These edits were checked
statically and with the available Python tests; `flutter analyze` and the Dart
test suite must still run in CI before release.
