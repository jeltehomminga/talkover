---
title: Related tools
description: How TalkOver compares with VOFocus, aloud, Guidepup, mweb-talkover and mobilecli, other tools that drive screen readers in tests, in apps or on web pages, and what TalkOver does not do.
---

Each of these tools goes its own way with screen readers in tests, and each does things that TalkOver does not. Thanks to the people who make them. What this page says about them comes from their own READMEs, and for mweb-talkover also its docs, read on 2 January 2027. We did not run them for it. They say more there, and it may have changed since.

## At a glance

| Subject | TalkOver | [VOFocus](https://github.com/marybm-dev/vofocus) | [aloud](https://github.com/IRS-Public/aloud) | [Guidepup](https://www.guidepup.dev/) | [mweb-talkover](https://github.com/msr2604/mweb-talkover) |
|---|---|---|---|---|---|
| What it does | Writes down what real VoiceOver or real TalkBack says at each stop, in an app or on a web page | Checks what real VoiceOver does: focus order, focus that the app moves, announcements, adjustable controls, the rotor, also with the device turned or folded. Its `vo_walk` gives what VoiceOver says at each stop of a screen, without a scenario | Collects accessibility evidence: screen reader transcripts, checks, screenshots, reports and a draft OpenACR | Drives screen readers on the desktop from tests and scripts, with one API | Writes down what real VoiceOver or real TalkBack says on a web page, item by item. It is also a server for the W3C AT Driver protocol, walks pages several times and reports whether the walks agree, and films a walk with captions |
| Where | The iOS Simulator, with real VoiceOver, and [an Android emulator](/talkover/android/), with real TalkBack. Apps, and [web pages](/talkover/web-pages/) in Safari and Chrome there. Tried on Android 17 only, and on no phone | The iOS Simulator and devices | Android, with real TalkBack. iOS, computed, with real VoiceOver as an option that it marks as partial. The web, as an experiment | VoiceOver on macOS, NVDA on Windows, Orca on Linux | Web pages only: Safari in the iOS Simulator, and Chrome on an Android emulator. Tested, its docs say, with VoiceOver on iOS 27.2 and TalkBack 17 on Android 17 |
| How | From the `talkover` command and a JavaScript API, and for iOS a GitHub Action. On iOS through Apple's `XCUIVoiceOverService`; on Android with swipes, and a speech engine that takes TalkBack's words | Apple's `XCUIVoiceOverService`, from the `vofocus` command and an MCP server. `vo_walk` is a tool of the MCP server | A command, a library, and a GitHub Action that drafts an OpenACR. Its real VoiceOver on iOS goes through Apple's `XCUIVoiceOverService` | A library, from Jest, Playwright or a plain script | From a command, which is also called `talkover`, a library, or any client of AT Driver. On iOS through Apple's `XCUIDevice.shared.voiceOverService`; on Android with touches through the emulator's console, and TalkBack's own log |
| CI | For an iOS app, a GitHub Action walks and compares with a known-good walk, also on GitHub's hosted macOS runners. For Android, no Action: [what works there](/talkover/recipes/ci/#walk-on-android-and-compare) | Its README: a workflow in its repo "runs the demo scenarios on a GitHub-hosted macOS runner's Simulator". With `--video-sound`, the permission to record system audio stalls there, and "the run goes on without sound" | Its README: "aloud runs fine on GitHub-hosted runners", and its iOS template "boots a simulator on a macOS runner" and runs the audit, which on iOS computes the VoiceOver transcripts by default | Its setup command has a `--ci` flag "to prevent prompts for manual interaction", and `--macos-record` for "errors in CI for macOS" | Its README: `report --strict` "makes it a CI check", over the walks of `repeat`. We found nothing in its docs about walking on GitHub's runners |
| Output | JSON lines with `schemaVersion` and a published JSON Schema. A screenshot per stop, and the frame of the screen reader's ring, on iOS when it can be found. VoiceOver's texts that may be cut at 64 characters are marked | What VoiceOver says at each stop. Pass or fail per YAML scenario, JUnit XML, screenshots, videos with captions of what VoiceOver said. Speech cut at 64 characters on a device is marked | HTML reports, transcripts, screenshots, a draft OpenACR in YAML | The spoken phrases, in your code | A transcript, a JSON file per walk, a Markdown report, a video and a GIF with captions. VoiceOver's texts that were cut at 64 characters are marked |
| Needs | A Mac. For iOS, Xcode 27.2 or 27.3 and a simulator with iOS 27.2 or 27.3; newer versions were not tried. For Android, the Android SDK, a JDK 17 or later and an emulator, and no Xcode. `zsh`, `jq`, `lockf` and `perl` come with macOS | Xcode 27 or later and iOS 27 or later; its README advises iOS 27.2 or later. Installs with Homebrew or a script; XcodeGen only to build from a checkout | Node.js 22 or later. For iOS, `idb`, and Xcode 27 for real VoiceOver. For Android, a TalkBack build that aloud makes from Google's source | Node, and a setup step for the screen reader | Node.js 22 or later. For iOS, Xcode 27 or later and a simulator with iOS 27 or later. For Android, `adb` and an emulator with Google Play, where you set TalkBack's log to Verbose once, by hand |
| License | Apache-2.0 | Apache-2.0 | CC0-1.0 | MIT | MIT |

[mobilecli](https://github.com/mobile-next/mobilecli) is a command-line tool for iOS and Android devices, simulators and emulators. One of its many commands turns VoiceOver on, moves it to the next or previous element and prints what it says there, on iOS 27 or later, on a simulator or a device. It does one move at a time, and leaves VoiceOver on until you turn it off.

**Two commands with one name.** mweb-talkover installs a command `talkover` too. A project that has both gets only one of them: [which one, and how to start ours](/talkover/faq/#another-package-has-a-command-talkover-too-which-one-runs).

## What TalkOver does well

- **Lines that a program can trust.** Every line has a `schemaVersion`, and the lines of a walk are described in a published JSON Schema, `schema/walk.schema.json`. A script, a CI job or an AI agent can read them, and can tell when their form changes. See [JSON output](/talkover/json-output/).
- **A picture of each stop.** With `--pictures`, a walk keeps a screenshot after every move, and the line says where the screen reader's ring was.
- **Whole texts.** Apple's call cuts a text at 64 characters. TalkOver takes the whole text from VoiceOver's own log. When that log has no answer, every text of exactly that length gets `"possiblyTruncated":true`.
- **Little to install.** Xcode for iOS, the Android SDK and a JDK for Android, and `zsh`, `jq`, `lockf` and `perl`, which come with macOS. Only npm's `talkover` needs Node.
- **Made to run without a person watching.** `doctor` says what is missing and changes nothing, except that on Android it puts back what a broken-off walk left. A lock per simulator or device keeps two runs apart. A stop ends a walk cleanly. After every run VoiceOver is off, and the settings of an Android device are as they were.
- **You can listen along.** `--pause` lets the screen reader finish each stop, and the home page has [a clip of a walk of Settings](/talkover/#what-voiceover-said-in-settings) with VoiceOver's voice.
- **Apps and web pages with one command.** `talkover walk` walks the app that is open, and `talkover walk` with an address [a web page](/talkover/web-pages/), with the same lines.
- **Recipes** for [React Native](/talkover/recipes/react-native/), [Flutter](/talkover/recipes/flutter/), [SwiftUI](/talkover/recipes/swiftui/), [UIKit](/talkover/recipes/uikit/), [AI agents](/talkover/recipes/ai-agent/) and [CI](/talkover/recipes/ci/), and an Agent Skill.
- **It reports and does not judge.** It writes down what the screen reader said. What that means for the people who use the app or the page is for a person to decide.

## What TalkOver does not do

- **No scenarios.** You cannot write down what the screen reader should say: `talkover diff` compares a walk with an earlier walk and says which stops differ. VOFocus does both. It walks a screen without a scenario, and it runs YAML scenarios that fail when VoiceOver does something else; `vofocus record` can fill in what they expect.
- **No real devices.** Simulators and emulators only. VOFocus runs on devices too.
- **Less on Android than on iOS.** Apple's audit, the tree dump and the GitHub Action are for iOS only, and [Android](/talkover/android/#what-was-tried) was tried on version 17 only. aloud has worked with real TalkBack for longer.
- **No rotor and no adjustable controls.** VOFocus checks the rotor and adjustable controls.
- **No screen readers on the desktop.** Guidepup drives VoiceOver on macOS, NVDA and Orca.
- **No AT Driver, no report of repeated walks, no video.** mweb-talkover is a server for the W3C AT Driver protocol, walks pages several times and reports where the walks differ, and films a walk with captions.
- **Nothing is pressed.** Through mweb-talkover's protocol, TalkBack can also double-tap.
- **No conformance report.** aloud drafts an OpenACR. TalkOver's [EN 301 549 page](/talkover/en-301-549/) says what a walk is evidence for.

More of what TalkOver cannot do is on [Limits](/talkover/limits/).
