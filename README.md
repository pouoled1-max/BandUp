# BandUp

A personal IELTS Academic trainer for iPhone (iOS 17+), installed with SideStore.

## Install on the iPhone
1. Open the latest release on the iPhone: **Releases › BandUp build N › BandUp.ipa**.
2. Choose **Open in SideStore** (or download it, then add it from SideStore with the **+** button).
3. SideStore re-signs the app with your Apple ID. Refresh it in SideStore at least once every 7 days.

Updates install over the old version, and your progress stays.

## What's inside
- **Today**: a daily session built from your weak spots (Words, Listening or Reading, Speaking, Writing every third day).
- **Listening**: 4 parts, 40 questions, British / Australian / American / Irish voices, Practice and Test modes, transcript with answer locations, Dictation.
- **Reading**: 3 passages, 40 questions, all main question types, highlighting, Look Up, add words, evidence for every answer.
- **Writing**: Task 1 charts and Task 2 essays, timer, word count, no spell-check (like the computer test), one-tap prompt to get marked by Claude.
- **Speaking**: Part 1, Part 2 (1-minute preparation, 2-minute talk) and Part 3, recording, on-device transcript, feedback prompt for Claude.
- **Driving mode**: audio-only playlists that keep playing with the screen locked.
- **Words**: 119 academic and topic words with Arabic meanings, spaced repetition.
- **Progress**: band estimates, accuracy by question type, mistakes to review, streak and history.

## How it is built
Every push to `main` runs GitHub Actions on a Mac:
- `tools/validate_content.py` checks every question (evidence is in the text, answers are valid, numbering 1–40).
- XcodeGen creates the Xcode project from `project.yml`.
- An unsigned IPA is built and published as a GitHub release.
- Simulator screenshots of every screen are saved as a build artifact for design review.

Content lives in `BandUp/Resources/Content/*.json`. All practice material is original, written in the style of the IELTS Academic test; it is not official IELTS material.
