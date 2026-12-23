---
title: Quick start
description: Walk Apple's Settings app with VoiceOver, then your own app, and read what it said.
---

You need a Mac with:

- Xcode 27.2 or 27.3, which need macOS Tahoe 26.6 or later
- a booted iPhone simulator with iOS 27.2
- Node 24 or later, for `npx`. No Node? There are [other ways to install](#other-ways-to-install).

TalkOver accepts newer versions of Xcode and iOS too, but they were not tried.

This page is about iOS. For an Android emulator, which needs no Xcode, go to [Android](/talkover/android/). When no simulator is booted and one Android emulator runs, `walk` and `doctor` take that emulator.

No simulator booted yet? `open -a DeviceHub` opens Device Hub, the app in Xcode 27 where you start one.

## Walk Settings

Open Apple's Settings app in the simulator, and walk it:

```sh
xcrun simctl launch booted com.apple.Preferences
npx talkover walk
```

You hear VoiceOver on your Mac, see its ring move in the simulator, and read what it says:

```text
1. Settings Heading
2. Apple Account , Sign in to access your iCloud data, the App Stor (may be cut off)
3. General Button
4. Accessibility Button
5. Action Button Button
```

The walk goes on to the last element, in about a minute. Then VoiceOver is off again. Ctrl+C stops it sooner. `(may be cut off)` marks a text of exactly 64 characters, where VoiceOver sometimes cuts. A line that starts with `In the same place:` is something new that VoiceOver said without moving on, such as a hint or a second element with the same frame. A note at a stop points out [a character of an icon font](/talkover/limits/#what-the-lines-cannot-tell): VoiceOver says other words there. The first time, npx fetches TalkOver, and TalkOver builds its runner, in 5 to 10 seconds.

- **Too fast to follow?** Add `--pause 2`: the walk then waits 2 seconds after each stop, so that VoiceOver can finish speaking. Any number from 0 to 10 works, and the text stays the same.
- **No sound wanted?** Mute the Mac. A muted walk of Settings gave the same texts, word for word.

## Walk your own app

Open your app in the simulator, on the screen you want to hear, and walk it:

```sh
npx talkover walk
```

TalkOver walks the app in front and does not restart it, so it stays on that screen. The end of the list says why the walk ended. `stayed` means that VoiceOver did not move on: mostly at the last element, but on a screen that scrolls it can also [get stuck before it](/talkover/limits/#what-voiceover-can-get-wrong). All reasons are in [how a walk ends](/talkover/how-it-works/#how-a-walk-ends). When TalkOver sees that VoiceOver was not on some elements above the first stop or below the last one, one more sentence names them.

The recipes for [React Native](/talkover/recipes/react-native/), [Flutter](/talkover/recipes/flutter/), [SwiftUI](/talkover/recipes/swiftui/) and [UIKit](/talkover/recipes/uikit/) go from your code to what VoiceOver says.

## When something does not work

```sh
npx talkover doctor
```

In a second or two it checks macOS, Xcode, the simulator and the tools that TalkOver needs, and says for each problem what to do. It changes nothing, except that on Android it puts back what a broken-off walk left. Its lines are on [JSON output](/talkover/json-output/#doctor).

## More than one simulator

TalkOver uses the one booted simulator with iOS 27.2 or later, so you do not have to name it. When several are booted, it stops and lists them. Then say which one, with the long code from that list:

```sh
npx talkover walk --udid <udid>
```

## JSON lines for scripts

Into a file or another program, TalkOver writes JSON lines, with more about each stop:

```sh
npx talkover walk --out walk.jsonl
```

A walk of Settings on 16 December 2026 began like this. It was run with `--max-steps 12` and `--pictures`; the `picture` field of each line is left out here:

```json
{"type":"start","schemaVersion":1,"runner":"0.6.0","xcode":"27.2","ios":"27.2","bundleId":"com.apple.Preferences"}
{"type":"step","schemaVersion":1,"index":1,"utterance":"Settings Heading","possiblyTruncated":false,"moved":false,"ring":{"x":16,"y":119.67,"width":133,"height":40.67},"seconds":2.29}
{"type":"step","schemaVersion":1,"index":2,"utterance":"Apple Account , Sign in to access your iCloud data, the App Stor","possiblyTruncated":true,"moved":true,"ring":{"x":16,"y":168,"width":370,"height":90.33},"seconds":0.51}
{"type":"step","schemaVersion":1,"index":3,"utterance":"General Button","possiblyTruncated":false,"moved":true,"ring":{"x":16,"y":293.33,"width":370,"height":52},"seconds":0.51}
```

and ended with:

```json
{"type":"end","schemaVersion":1,"reason":"limit","steps":13}
```

### How to read them

- **`schemaVersion`** is on every line, right after `type`. It says which shape the line has, and goes up only when a field is renamed, removed or changes its meaning.
- **`start`** says which runner, Xcode and iOS made the walk, and which app. Keep it with the lines: it is how you know later what was tested.
- **`step`** is one place where VoiceOver stopped. `utterance` is what it said, unchanged. `null` means it said nothing there.
- **`possiblyTruncated`** is `true` when the text is exactly 64 characters long, counted in UTF-16 units. VoiceOver sometimes cuts a text there, as in step 2.
- **`moved`** says whether the ring went somewhere else: `true` or `false`, and `null` when the screenshot cannot show it, as at step 12, where VoiceOver scrolled. **`ring`** is where the ring stood, in points from the top left of the screen.
- **`end`** says why the walk stopped. Here it is `limit`: the twelve moves asked for. Without `--max-steps`, a walk mostly ends with `stayed`: VoiceOver stayed in the same place twice, with the same words.

## Other ways to install

In a project, `npm install --save-dev talkover` keeps the version in `package.json`, and gives tests the [JavaScript API](/talkover/javascript-api/).

The ways below need no Node. With them, write `talkover` where this page says `npx talkover`.

With [Homebrew](https://brew.sh):

```sh
brew trust --formula jeltehomminga/tap/talkover
brew install jeltehomminga/tap/talkover
```

Homebrew 7 installs a formula from a tap outside Homebrew only once you trust it; the first line trusts this one formula and nothing else.

Without Homebrew, `install.sh` puts a release in `~/.local/share/talkover/<version>` and links `~/.local/bin/talkover` to it. It checks the release's sha256 and asks for no sudo. Read it before it runs:

```sh
curl -fsSLO https://raw.githubusercontent.com/jeltehomminga/talkover/main/install.sh
less install.sh
bash install.sh
```

`bash install.sh --version v0.7.0` installs another version.

A clone runs as it is, with `bin/talkover`:

```sh
git clone https://github.com/jeltehomminga/talkover
```

TalkOver was tried on Xcode 27.2 and 27.3, with iOS 27.2; iOS 27.3 not yet. What a run leaves on your Mac: [what stays behind](/talkover/limits/#what-stays-behind).

## Commands

```sh
talkover walk   [--max-steps n] [--max-repeats n] [--max-silent n] [--pause seconds] [--pictures folder] [--out file]
talkover audit  [--kinds contrast,hitRegion] [--out file]
talkover tree   [--out file]
talkover turn   --orientation portrait|landscape
talkover doctor
talkover diff   [--ring] [--words] <before.jsonl> <after.jsonl>
talkover --version
```

- **`walk`** gives what VoiceOver says at each stop: words in a terminal, JSON lines in a file or a pipe. `--max-steps 12` stops it after 12 moves.
- **`audit`** runs Apple's accessibility audit.
- **`tree`** dumps the accessibility tree as XCUITest sees it.
- **`turn`** turns the simulator.
- **`doctor`** checks whether this Mac can run them, and changes nothing.
- **`diff`** compares the stops of two walks, and needs no simulator.
- **`--version`** prints the version of TalkOver.

The first five also take `--udid`, for [more than one simulator](#more-than-one-simulator). `walk`, `audit` and `tree` take the app in front; with `--bundle-id com.example.app`, TalkOver first brings that running app to the front, which is safer in a script. `--out file` writes the lines into that file instead of stdout. `--max-moves` is another name for `--max-steps`.

`talkover --help` prints the commands, examples and the exit codes, and `talkover diff --help` those of `diff`. npm's `talkover` adds `cache clear`, which removes what it built, and `--verbose`, which also shows xcodebuild's output.

The lines of each command are on [JSON output](/talkover/json-output/), with the [exit codes](/talkover/json-output/#exit-codes).
