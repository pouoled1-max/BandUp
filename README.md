# BandUp

A personal IELTS Academic coach for iPhone (iOS 17+), installed with SideStore. It tells you what to do today, trains all four skills, tracks weak areas and works offline.

## Install on the iPhone
1. On the iPhone, open **Releases › latest › BandUp.ipa**.
2. Open it in SideStore. If SideStore asks about app extensions, **keep** them: that is the widget.
3. Refresh the app in SideStore at least once every 7 days.

Updates install over the old version and keep your progress. Version 2 imports version 1 progress on first launch and keeps the old file as `progress-version1.json`.

## What's inside
| Area | Content |
|---|---|
| Listening | 3 full tests: 12 recordings, 120 questions (form, notes, multiple choice, matching, map labelling). Audio is iPhone text-to-speech with British, Australian, American, Irish and Indian voices. |
| Reading | 6 passages, 80 questions (T/F/NG, Y/N/NG, headings, multiple choice, completion). Every answer points to its evidence sentence. |
| Writing | 8 Task 1 (bar, line, pie, table, 2 processes, 2 maps) and 8 Task 2, each with a model answer. |
| Speaking | 16 Part 1 topics and 16 cue cards with Part 3 questions. |
| Words | 233 academic words with Arabic meanings and examples, plus your own. SM-2 spaced repetition and a quick quiz. |

All material was written for this app in the style of the test. It is not official IELTS material, and band estimates are rough.

## Architecture
```
BandUp/
  App/          entry point, navigation, demo data for screenshots
  Models/       plain value types: content, progress, plan, rubrics
  Storage/      SwiftData entities and the ProgressStorage protocol
  Services/     ProgressStore, Planner, SM2, Grading, WeeklyReport, EssayChecker,
                Reminders, SpeechPlayer, Recorder, AIClient, Keychain, WidgetBridge
  ViewModels/   setup, writing, speaking, quiz, feedback, answer sheet
  Views/        one folder per screen group, shared components
  Resources/    content JSON and assets
BandUpWidget/   Home Screen and Lock Screen widget
Shared/         code used by both the app and the widget
BandUpTests/    unit tests
tools/          content sources, builder, validator, screenshots, bundle check
```
Views read `ProgressStore` (observable, in memory). It saves changed rows through `ProgressStorage`, so the database can be replaced in tests.

## Build
On GitHub: every push to `main` runs **Build IPA** (`.github/workflows/build.yml`):
1. validates all content, then runs the unit tests in a simulator
2. builds an unsigned Release IPA and checks its name, executable and bundle ids
3. publishes it as a release, only if both passed
4. saves screenshots of every screen in light, dark and large text

On a Mac: `brew install xcodegen && xcodegen generate && open BandUp.xcodeproj`, choose your team, run. Tests: ⌘U.

The only entitlement is one app group, which lets the widget read your progress. A free Apple ID supports it.

## Adding content
Edit the text files in `tools/content_src/`, then run `python3 tools/build_content.py && python3 tools/validate_content.py`. The validator fails on a missing evidence sentence, a broken answer key, wrong numbering or a word-limit error.

## AI feedback (optional)
Settings › AI feedback accepts an Anthropic key or any OpenAI-compatible service. The key is stored only in the iOS Keychain. Without a key you still get offline checks, a self-rating rubric, model answers and a copy-and-paste marking prompt.
