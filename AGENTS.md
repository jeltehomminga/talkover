# AGENTS.md

TalkOver drives real VoiceOver in the iOS Simulator and real TalkBack on an Android emulator, in an app or on a web page, and prints what they say, as JSON lines. This file is for agents that change TalkOver itself. To use TalkOver, read `skills/talkover/SKILL.md` and `bin/talkover --help`.

## Commands

- `ios/test-run.sh`: the checks, without a simulator, in under a minute. Run it before every commit. It exits 0 when every check says `ok`; a `FAIL` line shows the stderr of what failed. The checks are in groups that run side by side: `ios/test-run.sh a_web_page` runs one of them, and a name that does not exist gives the list. A new group goes into `groups`, and ends with `whole`.
- `android/test-run.sh`: the checks of Android, without a device, in about a minute. Run it before every commit that changes `android/` or `bin/talkover`. It has groups too, as `ios/test-run.sh`: `android/test-run.sh a_page` runs one of them. There `run.sh` reads a clock that only the fakes move, so that a slow Mac gives the same answers; the groups `the_clock_of_the_mac` and `links_by_that_clock` have it as it is.
- `tests/action-test.sh`: the checks of the GitHub Action's script, with a fake talkover, in a second. Run it next to `ios/test-run.sh` before every commit.
- `npm ci`, `npm run build` and `npm test`, with the Node version of `.node-version`: the npm package and its tests, with a fake `run.sh`, in a few seconds. Run them when `src/`, `test/`, `bin/talkover` or the options of `run.sh` change.
- `bin/talkover doctor`: whether this Mac can run a real walk. It changes nothing, except that on Android it puts back what a broken-off run left.
- The site, in `docs/`, with the Node version of `docs/.node-version`: `npm ci`, `npm run build`, `npm run check:a11y`, `npm run check:schema`.
- A real walk on Android installs the helper app and turns TalkBack on. Ask the user before you run one, and use only a device they name. `--silent` leaves the voice out.
- A real walk on iOS needs a booted simulator with iOS 27.2 or later, and VoiceOver speaks aloud on the Mac. Ask the user before you run one, and use only a simulator they name. `npm run test:e2e` and `examples/jest/` are real walks of Settings, only with `TALKOVER_E2E=1` and `TALKOVER_UDID`.

## Layout

```
bin/talkover               the command; decides between iOS and Android; hands diff to lib/diff.zsh, the rest to ios/run.sh or android/run.sh
lib/diff.zsh               talkover diff: compares two walks, with zsh and jq only, nothing of iOS
action.yml                 the GitHub Action, which walks and compares; its steps are lib/action.sh
lib/action.sh              the steps of the action: doctor, the walk, talkover diff, the job summary (bash)
ios/run.sh                 walk, audit, tree, turn, doctor, --help and --version (zsh)
ios/test-run.sh            the checks, with fakes of xcodebuild, xcrun and the others (bash)
ios/tests/main.swift       the checks of the ring, the end of a walk, the lines, the web page (Page.swift) and VoiceOver's log (VoiceLog.swift)
ios/tests/Clock.swift      the time of these checks, which only the waits of the sources move
ios/tests/walk/            the checks of a whole walk: the real Walk.swift, with a stand-in for XCTest
tests/diff/                the lines test-run.sh expects of diff, also checked by check:schema
tests/action-test.sh       the checks of lib/action.sh, with a fake talkover
ios/TalkOver.xcodeproj     the UI-test bundle dev.talkover.runner
ios/TalkOverRunner/        the Swift UI-test runner that drives VoiceOver
android/run.sh             walk and doctor on Android: the Mac's side, with the options and exit codes of ios/run.sh (zsh)
android/device.sh          the device's side, run by Android's own shell: TalkBack on, the swipes, everything back
android/helper/            the helper app (Java, no library, built without Gradle): the speech engine that takes
                           TalkBack's words, and the accessibility service that sees where it goes
android/adb.zsh            finds adb and the SDK, for run.sh and bin/talkover
android/test-run.sh        the checks, with a fake adb that runs the real device.sh (bash)
package.json               the npm package talkover; its version is Run.swift's, and "files" says what is packed
src/                       the npm package (TypeScript): cli.ts the command, index.ts walk() and walkAll(),
                           engine.ts starts bin/talkover, environment.ts the guard for iOS, cache.ts the build folder,
                           root.cts the package folder (CommonJS, so that both builds can load it)
tsconfig.cjs.json          the CommonJS build of the library in dist/cjs, next to the ES module one in dist/
test/                      node:test checks of the npm package, with fake-run.sh in place of both run.sh
examples/jest/             a Jest test that walks Settings through the npm package; not packed
schema/walk.schema.json    the JSON Schema of a walk's lines
schema/diff.schema.json    the JSON Schema of the lines of talkover diff
docs/src/content/docs/     the pages of the site (Astro Starlight)
examples/settings/         a recorded walk of Apple's Settings app, as text and as sound
examples/react-native/     a recorded walk of a small Expo app, with its App.js and app.json; react-native-problems/ and ended-early/ walk it too
examples/react-native-problems-android/  its screen with mistakes, walked with TalkBack; transcript.md says what differs in the app
examples/flutter/          a recorded walk of a small Flutter app, with its main.dart
examples/web/              small web pages to walk in Safari and Chrome; problems.html has the mistakes of the Expo app's screen problems, and two that only the web has
skills/talkover/SKILL.md   the Agent Skill for people who use TalkOver
skills/talkover/references/  its parts for iOS, Android, a web page, a journey and a repair, which an agent opens when it needs them
.claude-plugin/            the Claude Code plugin and marketplace that carry the skill
.github/workflows/         CI, the nightly walk, the site, and release.yml: a GitHub Release and the npm package from a pushed tag v*.*.*
packaging/homebrew/        the source of the formula in the tap jeltehomminga/homebrew-tap
install.sh                 installs a release into ~/.local, for a Mac without Homebrew
RELEASING.md               the steps of a release, in order
```

## Rules

- `ios/run.sh` and `android/run.sh` stay the only engines. Only `bin/talkover` decides between iOS and Android. The npm package asks it, with `TALKOVER_GOES`, checks the Mac (for Android only that it is one; `run.sh` does the rest), sets `TALKOVER_BUILD_DIR` and starts `bin/talkover`; a new option goes into `run.sh`. The package has no runtime dependency and no install script.
- `run.sh` is zsh on purpose: bash cannot trap a signal that was ignored at its start. Use only what macOS ships (zsh, bash 3.2, jq, lockf, perl). Add no dependencies. `android/run.sh` also needs the Android SDK and a JDK, and nothing more.
- stdout carries only JSON lines, except the text of `--help` and `--version`, the words of a walk when stdout is a terminal or with `--text`, and the list of `doctor` when stdout is a terminal; every message goes to stderr.
- Every line starts with `type`, then `schemaVersion`, then its fields in the order of `json-output.md`. Raise `schemaVersion` when a field is renamed or removed, or changes its type or meaning; a new field does not raise it.
- A change to the lines also changes `docs/src/content/docs/json-output.md`, and `schema/walk.schema.json` for a walk's lines or `schema/diff.schema.json` for those of `diff`. A change to what a command prints also goes into the docs and under `[Unreleased]` in `CHANGELOG.md`.
- Xcode 27.2 or later and iOS 27.2 or later, compared as numbers (27.10 is later than 27.9); a later major version passes too. The oldest is one variable at the top of `ios/run.sh`; the npm package reads it from there. Tried on Xcode 27.2 and 27.3, with iOS 27.2 and 27.3. The recorded walks of Settings in `examples/` and `docs/src/data/` ran on Xcode 27.2, those of the Expo app on 27.3: keep them as they were recorded.
- Android has the same JSON lines (`docs/src/content/docs/android.md`), and was tried on Android 17 only, on an emulator and on no phone. The texts for people speak of Android as much as of iOS, and of web pages (Safari on iOS, Chrome on Android) as much as of apps: no text says "your app" alone where a page is meant too. Where a name or a field can be neutral, keep it free of iOS. On the device, whatever `device.sh` changes it writes down first and puts back: a new setting goes the same way, with a check in `android/test-run.sh`.
- Every source file starts with the two SPDX lines of its neighbours.
- Sign off every commit: `git commit -s` (see `CONTRIBUTING.md`).
- TalkOver reports and does not judge. No text may say that an app "is accessible" or "conforms".
- Docs: alt text on every picture, real headings, links that say where they go, plain words.
- No private data from a real app in examples, tests or issues: names, labels, screenshots.
