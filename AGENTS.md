# AGENTS.md

A Flutter music player for Linux, Windows, and Android.

## Commands

- Format: `dart format <file>`
- Analyze: `flutter analyze [file]`
- Tests: `flutter test [file]`

## Tests

- Test what a user or a caller can see, through what the app itself uses - never private state, and not what only repeats the code.
- Give each test one behavior, name it after that, and have it set up all it needs; tests share nothing and pass in any order.
- Take the cheapest kind that can fail: a plain `test`, then a part of the interface (`showPart`), then the whole app (`start`), and `integration_test` only for what needs the real mpv or system.
- Use the fakes and helpers in `test/support` instead of mocks.
- Never wait for a length of time, but for what is to happen (`until`, `pumpUntil`).
- Keep the path of the file under test: `lib/data/stats.dart` has `test/data/stats_test.dart`.
- Fix a bug together with a test that fails without the fix.

## Git

- Make atomic commits as you go, without asking.
- After the whole task is committed, run `/code-review medium` once (never for docs or tests) and fix the real problems.
- If a change is a two-way door, open its PR with auto-merge on.

## Conventions

- Write comments, documentation, and commit messages in English.
- Only write a code comment to state a constraint the code itself can't show - never to say what the next line does, or why your change is correct; that's you talking to the reviewer, not the next reader.
- Don't use feature flags or backwards-compatibility shims when you can just change the code.
