---
title: Quick start
description: Walk the Settings app of iOS with VoiceOver or of Android with TalkBack, then your own app, and read what it said.
---

You need a Mac, Node 24 or later for `npx` (no Node? There are [other ways to install](#other-ways-to-install)), and one of these:

- **For iOS:** Xcode 27.2 or 27.3, which need macOS Tahoe 26.6 or later, and a booted iPhone simulator with iOS 27.2. TalkOver accepts newer versions too, but they were not tried. No simulator booted yet? `open -a DeviceHub` opens Device Hub, the app in Xcode 27 where you start one.
- **For Android:** the Android SDK, a JDK 17 or later, and a running emulator with Google's TalkBack, which an image with Google Play has. No Xcode. Tried on Android 17 only, and on no phone. More: [what you need on Android](/talkover/android/#what-you-need).

**When a simulator and an emulator both run, TalkOver walks the simulator.** To walk the emulator, shut the simulator down, or name the emulator: `npx talkover walk --udid emulator-5554`. To name it once for every command, set `TALKOVER_UDID`.

## Walk Settings

Open the Settings app and walk it. On iOS:

```sh
xcrun simctl launch booted com.apple.Preferences
npx talkover walk
```

On Android, with `adb` from `~/Library/Android/sdk/platform-tools`:

```sh
adb shell am start -a android.settings.SETTINGS
npx talkover walk
```

You hear the screen reader, see its ring move from element to element, and read what it says. VoiceOver on iOS:

```text
1. Settings Heading
2. Apple Account , Sign in to access your iCloud data, the App Stor (may be cut off)
3. General Button
4. Accessibility Button
5. Action Button Button
```

TalkBack on Android:

```text
1. Search Settings. Out of list. Double-tap to activate
2. Google. Services & preferences. 2 of 28. In list. 28 items. Double-tap to select
3. Network & internet. Mobile, Wi‑Fi, hotspot. Double-tap to activate
4. Connected devices. Bluetooth, pairing. Double-tap to activate
5. Apps. Assistant, recent apps, default apps. Double-tap to activate
```

The walk goes on to the last element, on iOS in about a minute. Then the screen reader is off again; only TalkBack that was on before stays on. Ctrl+C stops it sooner. A line that starts with `In the same place:` is something that was said without moving on, such as a hint, or on iOS a second element with the same frame. The first time, npx fetches TalkOver, and TalkOver builds a small helper: the runner for iOS in 5 to 10 seconds, or the helper app for Android in a few.

Four marks can come up in the list. `(icon U+F5F2)` is [a character of an icon font](/talkover/limits/#what-the-lines-cannot-tell), written out because most terminals show nothing there: mostly a button without a name. `(may be cut off)`, only on iOS, is a text of exactly 64 characters, where VoiceOver sometimes cuts. `(the same again: maybe the same element)`, only on iOS, has the words of the stop before, and the screen did not show whether VoiceOver moved. `(name not heard: walk again)`, only on Android, is an element whose name TalkBack did not say in time.

- **Too fast to follow?** Add `--pause 2`: the walk then waits 2 seconds after each stop, so that the screen reader can finish speaking. Any number from 0 to 10 works, and the text stays the same.
- **No sound wanted?** Mute the Mac. A muted walk of Settings on iOS gave the same texts, word for word. On Android, `--silent` leaves the voice out.

## Walk your own app

Open your app in the simulator or the emulator, on the screen you want to hear, and walk it:

```sh
npx talkover walk
```

TalkOver walks the app in front and does not restart it, so it stays on that screen. The end of the list says why the walk ended. `stayed` means that the screen reader did not move on: mostly at the last element, but on iOS, on a screen that scrolls, it can also [get stuck before it](/talkover/limits/#what-voiceover-can-get-wrong), and Android has [cases of its own](/talkover/android/#what-can-go-wrong). All reasons are in [how a walk ends](/talkover/how-it-works/#how-a-walk-ends). When TalkOver sees that the screen reader was not on some elements above the first stop or below the last one, one more sentence names them. On Android it also names elements between or beside the stops, when it is sure of them. It can miss some, so compare the list with the screen.

Does the screen have a link? Then TalkOver can open it first, and walk when it stands still:

```sh
npx talkover walk --open 'basket://orders'
```

`basket://orders` stands for a link of your own app: put yours there. No link yet? [Add one to a React Native app](/talkover/recipes/customer-journey/#add-a-link-to-a-react-native-app). On iOS, the first link of an app asks "Open in …?", and no walk is made. Tap **Open** on the simulator, once for each app, and walk again. Android does not ask that.

More than one screen? [A customer journey](/talkover/recipes/customer-journey/) shows how to get to each screen of a flow, walk it, keep the walks and compare them later.

The recipes go from your code to the words you hear: [React Native](/talkover/recipes/react-native/) and [Flutter](/talkover/recipes/flutter/), and for iOS [SwiftUI](/talkover/recipes/swiftui/) and [UIKit](/talkover/recipes/uikit/).

## When something does not work

```sh
npx talkover doctor
```

In a second or two it checks macOS and the tools that TalkOver needs, with Xcode and the simulator for iOS, or the Android SDK and the emulator, and says for each problem what to do. It changes nothing, except that on Android it puts back what a broken-off walk left. Its lines are on [JSON output](/talkover/json-output/#doctor).

**On Android,** it can talk about Xcode when a simulator is booted, no emulator runs, or `adb` was not found: `npx talkover doctor --android` says which. With more than one emulator, add `--udid <serial>`.

## More than one simulator

TalkOver uses the one booted simulator with iOS 27.2 or later, so you do not have to name it. When several are booted, it stops and lists them. Then say which one, with the long code from that list:

```sh
npx talkover walk --udid <udid>
```

For several emulators it is the same, with the serial that `adb devices` shows. `export TALKOVER_UDID=<udid>` names the device for every command in that terminal, a simulator or an Android device; `--udid` wins over it, and stderr says when the variable was used. TalkOver never takes a phone by itself: [when more is running](/talkover/android/#when-more-is-running).

## JSON lines for scripts

Into a file or another program, TalkOver writes JSON lines, with more about each stop:

```sh
npx talkover walk --out walk.jsonl
```

Add `--text` to also read the list while it walks. Without `--out`, `--text` gives that list in place of the JSON lines, also in a pipe.

A walk of Settings on iOS, on 16 December 2026, began like this. It was run with `--max-steps 12` and `--pictures`; the `picture` field of each line is left out here:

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

On Android the lines are the same, with a few differences: [a walk there](/talkover/android/#walk-the-screen), and [what is different](/talkover/android/#what-is-different-from-ios).

### How to read them

- **`schemaVersion`** is on every line, right after `type`. It says which shape the line has, and goes up only when a field is renamed, removed or changes its meaning.
- **`start`** says which runner made the walk, with which Xcode and iOS, or which Android and TalkBack, and which app. Keep it with the lines: it is how you know later what was tested.
- **`step`** is one place where the screen reader stopped. `utterance` is what it said, unchanged. `null` means it said nothing there.
- **`possiblyTruncated`** is `true` when the text is exactly 64 characters long, counted in UTF-16 units. VoiceOver sometimes cuts a text there, as in step 2. On Android it is always `false`.
- **`moved`** says whether the ring went somewhere else: `true` or `false`, and `null` when the screenshot cannot show it, as at step 12, where VoiceOver scrolled. **`ring`** is where the ring stood, in points, or dp on Android, from the top left of the screen.
- **`end`** says why the walk stopped. Here it is `limit`: the twelve moves asked for. Without `--max-steps`, a walk mostly ends with `stayed`: the screen reader went no further. On iOS that means that VoiceOver stayed in the same place twice, with the same words.

## Other ways to install

In a project, `npm install --save-dev talkover` keeps the version in `package.json`, and gives tests the [JavaScript API](/talkover/javascript-api/). With Bun, write `bunx talkover` for `npx talkover`, and `bun add --dev talkover` to install it in a project, also on a Mac without Node; tried with Bun 1.4.4, with a walk on iOS and one on Android.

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
talkover walk   [--open link] [--max-steps n] [--max-repeats n] [--max-silent n] [--pause seconds] [--pictures folder] [--silent] [--text] [--out file]
talkover audit  [--kinds contrast,hitRegion] [--out file]
talkover tree   [--out file]
talkover turn   --orientation portrait|landscape
talkover doctor
talkover diff   [--ring] [--words] <before.jsonl> <after.jsonl>
talkover --version
```

- **`walk`** gives what the screen reader says at each stop: words in a terminal or with `--text`, JSON lines in a file or a pipe. `--open` opens a link first. `--max-steps 12` stops it after 12 moves. `--max-repeats` and `--max-silent` are only for iOS, `--silent` only for Android.
- **`audit`** runs Apple's accessibility audit.
- **`tree`** dumps the accessibility tree as XCUITest sees it.
- **`turn`** turns the simulator. `audit`, `tree` and `turn` are only for iOS.
- **`doctor`** checks whether this Mac can run them.
- **`diff`** compares the stops of two walks, and needs no simulator and no emulator.
- **`--version`** prints the version of TalkOver.

The first five also take `--udid`, or the device in `TALKOVER_UDID`, for [more than one simulator](#more-than-one-simulator). `walk`, `audit` and `tree` take the app in front; with `--bundle-id com.example.app`, TalkOver first brings that running app to the front, which is safer in a script. On Android it is the package name, and the walk does not start when another app is in front. `--out file` writes the lines into that file instead of stdout; with `--text`, the list then goes to stdout. `--max-moves` is another name for `--max-steps`.

`talkover --help` prints the commands, examples and the exit codes, `talkover help --android` those for Android, and `talkover diff --help` those of `diff`. npm's `talkover` adds `cache clear`, which removes what it built, and `--verbose`, which also shows xcodebuild's output.

The lines of each command are on [JSON output](/talkover/json-output/), with the [exit codes](/talkover/json-output/#exit-codes).
