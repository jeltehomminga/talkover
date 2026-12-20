---
title: Quick start
description: Walk Apple's Settings app with VoiceOver in three lines, and read what it said.
---

You need a Mac with Xcode 27.2 or later and a booted iPhone simulator with iOS 27.2 or later. Tried on Xcode 27.2 and 27.3, with iOS 27.2; iOS 27.3 not yet. Nothing else: TalkOver uses only what comes with macOS and Xcode. The tools it needs, `zsh`, `jq`, `lockf` and `perl`, come with macOS. Only npm's `talkover` needs Node, 24 or later.

## Install

With npm, nothing to install first: `npx talkover` fetches the package `talkover` and runs it.

```sh
npx talkover walk --bundle-id com.apple.Preferences --max-steps 12
```

In a project, `npm install --save-dev talkover` keeps the version in `package.json`, and gives tests the [JavaScript API](/talkover/javascript-api/). npm's `talkover` builds the runner in `~/Library/Caches/talkover`, one folder for each Xcode and TalkOver version; `npx talkover cache clear` removes it. Before it starts a command, it checks macOS, Xcode and the iOS runtime, and says in one sentence what is missing.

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

`bash install.sh --version v0.7.0` installs another version. A clone of TalkOver runs as it is: use `bin/talkover` where this page says `talkover`.

```sh
git clone https://github.com/jeltehomminga/talkover
```

## Three lines

```sh
UDID=$(xcrun simctl list devices booted -j | jq -r '[.devices[][] | select(.state == "Booted")][0].udid')
xcrun simctl launch "$UDID" com.apple.Preferences
talkover walk --udid "$UDID" --bundle-id com.apple.Preferences --max-steps 12
```

With npm, the third line is `npx talkover walk …`. The first line takes the first booted simulator. With more than one booted simulator, set `UDID` to the one with iOS 27.2 or later. Without `--udid`, `talkover` walks the one booted simulator with iOS 27.2 or later, and with none or several it says so and exits 2. The second line opens Settings on it. The third walks Settings with VoiceOver: twelve moves forward, from the first element. The walk takes about a minute; [how long a walk takes](/talkover/faq/#how-long-does-a-walk-take) says where the time goes.

The first run builds TalkOver's runner, which takes 5 to 10 seconds: in a clone in `ios/build`, with npm in `~/Library/Caches/talkover`, in another install in a folder under `$(getconf DARWIN_USER_CACHE_DIR)talkover`, one for each installed version. Then you hear VoiceOver on your Mac, and you see its ring move in the simulator. VoiceOver is off again when the walk ends.

With the Mac's sound muted you hear nothing, and the walk gives the same text: a walk of Settings with the sound muted gave the same 13 texts, word for word.

The walk moves on as soon as it has VoiceOver's text, often while VoiceOver is still speaking, so you hear each stop cut off by the next. To hear them to their end, add `--pause 2`: the walk then waits 2 seconds after each stop, before the next move. Any number of seconds from 0 to 10 works; 0 is the default. The text is the same with or without a pause, and so is `seconds` in each line, which leaves the pause out.

## When something does not work

Run `talkover doctor --udid "$UDID"` first. In a second or two it checks macOS, Xcode and the iOS runtime (27.2 or later), the simulator, the tools that `run.sh` needs and the simulator's lock, and says for each problem what to do. It changes nothing, and exits 2 when a check failed. Its lines are on [JSON output](/talkover/json-output/#doctor).

## What you get

Every line on stdout is one JSON object. Messages, such as the path of the build log, go to stderr. A walk of Settings on 16 December 2026 began like this. It was run with `--pictures`, so its lines also had a `picture` field; that is left out here, because the command above writes no pictures:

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

## How to read it

- **`schemaVersion`** is on every line, right after `type`. It says which shape the line has, and goes up only when a field is renamed, removed or changes its meaning.
- **`start`** says which runner, Xcode and iOS made the walk, and which app. Keep it with the lines: it is how you know later what was tested.
- **`step`** is one place where VoiceOver stopped. `utterance` is what it said, unchanged. `null` means it said nothing there.
- **`possiblyTruncated`** is `true` when the text is exactly 64 characters long, counted in UTF-16 units. VoiceOver sometimes cuts a text there, as in step 2.
- **`moved`** says whether the ring went somewhere else: `true` or `false`, and `null` when the screenshot cannot show it, as at step 12, where VoiceOver scrolled. **`ring`** is where the ring stood, in points from the top left of the screen.
- **`end`** says why the walk stopped. Here it is `limit`: the twelve moves asked for. Without `--max-steps 12`, the walk goes on until VoiceOver stays in the same place twice with the same words, or until it meets one of the other ends in [how a walk ends](/talkover/how-it-works/#how-a-walk-ends).

To read only the words, in order:

```sh
talkover walk --udid "$UDID" --bundle-id com.apple.Preferences --max-steps 12 \
  | jq -r 'select(.type == "step") | "\(.index). \(.utterance // "(no speech)")"'
```

```text
1. Settings Heading
2. Apple Account , Sign in to access your iCloud data, the App Stor
3. General Button
4. Accessibility Button
5. Action Button Button
6. Appearance Button
7. Camera Button
8. Home Screen & App Library Button
9. Search Button
10. Siri Button
11. StandBy Button
12. Screen Time Button
13. Passcode Button
```

To walk your own app, start it in the simulator on the screen you want to hear, and give its bundle id: see the recipes for [React Native](/talkover/recipes/react-native/), [SwiftUI](/talkover/recipes/swiftui/) and [UIKit](/talkover/recipes/uikit/).

## Commands

```sh
ios/run.sh walk  [--udid <udid>] --bundle-id <id> [--max-repeats n] [--max-silent n] [--max-steps n] [--pause seconds] [--pictures folder] [--out file]
ios/run.sh audit [--udid <udid>] --bundle-id <id> [--kinds contrast,hitRegion] [--out file]
ios/run.sh tree  [--udid <udid>] --bundle-id <id> [--out file]
ios/run.sh turn  [--udid <udid>] --orientation portrait|landscape
ios/run.sh doctor [--udid <udid>]
ios/run.sh --version
bin/talkover diff [--ring] [--words] <before.jsonl> <after.jsonl>
```

`bin/talkover`, which is `talkover` in an install, takes the same commands: `bin/talkover walk …`, `bin/talkover doctor`. `bin/talkover --help` prints the commands of `run.sh` with three examples and the exit codes. `bin/talkover diff --help` prints the options of `diff`, an example and its exit codes. npm's `talkover` takes the same commands too, and adds `cache clear` and `--verbose`, which also shows xcodebuild's output; its `--help` lists them.

`--max-moves` is another name for `--max-steps`. `--out file` writes the lines into that file instead of stdout.

- **`walk`** gives what VoiceOver says at each stop.
- **`audit`** runs Apple's accessibility audit.
- **`tree`** dumps the accessibility tree as XCUITest sees it.
- **`turn`** turns the simulator.
- **`doctor`** checks whether this Mac can run them, and changes nothing.
- **`diff`** compares the stops of two walks, and needs no simulator.
- **`--version`** prints the version of TalkOver. New after 0.8.0; npm's `talkover` 0.8.0 has it already.

The lines of each command are on [JSON output](/talkover/json-output/), with the [exit codes](/talkover/json-output/#exit-codes).
