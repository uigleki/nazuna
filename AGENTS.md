# AGENTS.md

A Flutter music player for Linux, Windows, and Android.

## Commands

- Format: `dart format <file>`
- Analyze: `flutter analyze [file]`
- Tests: `flutter test [file]`

## Git

- Make atomic commits as you go, without asking.
- After the whole task is committed, run `/code-review medium` once (never for docs or tests) and fix the real problems.
- If a change is a two-way door, open its PR with auto-merge on.

## Conventions

- Write comments, documentation, and commit messages in English.
- Only write a code comment to state a constraint the code itself can't show - never to say what the next line does, or why your change is correct; that's you talking to the reviewer, not the next reader.
- Don't use feature flags or backwards-compatibility shims when you can just change the code.
