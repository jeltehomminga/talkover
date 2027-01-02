---
title: Quick start
description: Walk your app or your web page with VoiceOver on iOS or TalkBack on Android, or the Settings app when you have nothing of your own yet, and read what was said.
---

You need a Mac, Node 24 or later for `npx` (no Node? There are [other ways to install](#other-ways-to-install)), and one of these:

- **For iOS:** Xcode 27.2 or 27.3, which need macOS Tahoe 26.6 or later, and a booted iPhone simulator with iOS 27.2 or 27.3. TalkOver accepts newer versions too, but they were not tried. Web pages open in Safari, which is on every simulator.
- **For Android:** the Android SDK, a JDK 17 or later, and a running emulator with Google's TalkBack, which an image with Google Play has, with Chrome for web pages. No Xcode. Tried on Android 17 only, and on no phone. More: [what you need on Android](/talkover/android/#what-you-need).

**When a simulator and an emulator both run, TalkOver walks the simulator.** To walk the emulator, shut the simulator down, or name the emulator: `npx talkover walk --udid emulator-5554`. To name it once for every command, set `TALKOVER_UDID`.

## Start a simulator or an emulator

Nothing running yet? For iOS, `open -a DeviceHub` opens Device Hub, the app in Xcode 27 where you choose an iPhone and start it. For Android, this names the emulators that you have, and the second line starts one:

```sh
~/Library/Android/sdk/emulator/emulator -list-avds
~/Library/Android/sdk/emulator/emulator -avd <name>
```

No emulator yet? Make one in the Device Manager of Android Studio, with an image that has Google Play. The emulator runs until you close it, so walk from another terminal.

On a new simulator, VoiceOver can take minutes to load, once. The first walk waits for it, for at most 5 minutes.

**The screen reader speaks aloud.** Mute the Mac if you do not want that: the list is the same. On Android, `--silent` leaves the voice out.

## Walk your own app

Open your app in the simulator or the emulator, on the screen you want to hear, and walk it:

```sh
npx talkover walk
```

TalkOver walks the app in front and does not restart it, so it stays on that screen.

Does the screen have a link? Then TalkOver can open it first, and walk when it stands still:

```sh
npx talkover walk --open 'basket://orders'
```

`basket://orders` stands for a link of your own app: put yours there. No link yet? [Add one to a React Native app](/talkover/recipes/customer-journey/#add-a-link-to-a-react-native-app). On iOS, the first link of an app asks "Open in …?", and no walk is made. Tap **Open** on the simulator, once for each app, and walk again. Android does not ask that.

More than one screen? [A customer journey](/talkover/recipes/customer-journey/) shows how to get to each screen of a flow, walk it, keep the walks and compare them later.

The recipes go from your code to the words you hear: [React Native](/talkover/recipes/react-native/) and [Flutter](/talkover/recipes/flutter/). There are also two for iOS that we have not tried on an app yet: [SwiftUI](/talkover/recipes/swiftui/) and [UIKit](/talkover/recipes/uikit/).

## Walk a web page

Give the address, with your own in place of this one:

```sh
npx talkover walk https://example.com
```

The page opens in Safari on iOS, or in Chrome on Android, and the walk goes from its first to its last element, without the buttons of the browser. A page on your own Mac works as you type it:

```sh
npx talkover walk localhost:3000
```

Put quotes around an address with `?` or `&`. On Android, a page that gets its data from a second port, such as `localhost:4000`, needs [one command more](/talkover/web-pages/#a-page-on-your-own-mac). On a new emulator, the first walk stops at Chrome's first screen: tap "Stay signed out" there, and walk again. More about pages: [Web pages](/talkover/web-pages/), and from the HTML to the words: [the recipe](/talkover/recipes/web-page/).

## Walk Settings

Nothing of your own yet? Walk the Settings app. On iOS:

```sh
xcrun simctl launch booted com.apple.Preferences
npx talkover walk
```

On Android, with `adb` from `~/Library/Android/sdk/platform-tools`:

```sh
adb shell am start -a android.settings.SETTINGS
npx talkover walk
```

## Read the list

You hear the screen reader, see its ring move from element to element, and read what it says. In Settings, VoiceOver on iOS:

```text
1. Settings Heading
2. Apple Account , Sign in to access your iCloud data, the App Store, Apple services, and more. Button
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

[The list of a web page](/talkover/web-pages/#the-first-walk) looks the same.

- The walk goes on to the last element, on iOS in about a minute. Ctrl+C stops it sooner.
- After it, the screen reader is off again. If TalkBack was on before, it stays on.
- The first time, npx fetches TalkOver, and TalkOver builds a small helper: the runner for iOS in 5 to 10 seconds, or the helper app for Android in a few.
- When the first stop takes longer than 20 seconds, a message says that the walk is still busy.
- A line that starts with `In the same place:` is something that was said without moving on, such as a hint, or in an app on iOS a second element that fills the same rectangle. On a web page, that one is a step.
- One that starts with `Said by itself:` is something that the app or the page said without a move, such as a message that came up.

Four marks can come up in the list. `(icon U+F5F2)` is [a character of an icon font](/talkover/limits/#what-the-lines-cannot-tell), written out because most terminals show nothing there: mostly a button without a name. `(may be cut off)`, only on iOS, is a text of exactly 64 characters, where Apple's call cuts: you see it only when [VoiceOver's own log](/talkover/how-it-works/#voiceovers-own-log) had no answer. `(the same again: maybe the same element)`, only on iOS, has the words of the stop before, and the screen did not show whether VoiceOver moved. `(name not heard: walk again)`, only on Android, is an element whose name TalkBack did not say in time.

- **Too fast to follow?** Add `--pause 2`: the walk then waits 2 seconds after each stop, so that the screen reader can finish speaking. Any number from 0 to 10 works, and the text stays the same.
- **No sound wanted?** Mute the Mac. A muted walk of Settings on iOS gave the same texts, word for word. On Android, `--silent` leaves the voice out.
- **Want to read along?** `--captions` shows on the device's screen what the screen reader says, also in the pictures of `--pictures`. On iOS, the words of the stop before stay there when VoiceOver says nothing, so go by the list.

The last lines of the list say how it went:

- **`The walk is done: VoiceOver is at the last element of the page (page-end).`** The walk got to the end of the web page. When the screen reader got stuck before that, the list says so, and the exit code is 1: [how a walk of a page ends](/talkover/web-pages/#how-a-walk-of-a-page-ends).
- **`The walk is done: VoiceOver is at the last element (stayed).`** In an app, TalkOver saw nothing that was missed. It can be wrong, so when it matters, compare your screen with the list. On Android it says TalkBack, which has [cases of its own](/talkover/android/#what-can-go-wrong).
- **`The walk is done: VoiceOver went no further (stayed).`** This is only on iOS, when the screen may have scrolled or TalkOver could not see everything. VoiceOver can now and then [get stuck](/talkover/limits/#what-voiceover-can-get-wrong) before the last element, so compare your screen with the list, and walk again when something is missing.
- **`The walk ended, and VoiceOver did not get everywhere (stayed).`** The next line says how many elements the screen reader was not on, above the first stop or below the last one, and names some. On Android it also names elements between or beside the stops, when it is sure of them. Walk again, unless your app hides them on purpose.

All other ends are in [how a walk ends](/talkover/how-it-works/#how-a-walk-ends).

## When something does not work

```sh
npx talkover doctor
```

In a second or two it checks macOS and the tools that TalkOver needs, with Xcode and the simulator for iOS, or the Android SDK and the emulator, and says for each problem what to do. It changes nothing, except that on Android it puts back what a broken-off walk left. Its lines are on [JSON output](/talkover/json-output/#doctor).

**On Android,** it can talk about Xcode when a simulator is booted, no emulator runs, or `adb` was not found: `npx talkover doctor --android` looks at Android only. With more than one emulator, add `--udid <serial>`.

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

A walk of Settings on iOS, on 2 January 2027, with `--max-steps 12`, began like this:

```json
{"type":"start","schemaVersion":1,"runner":"0.16.0","xcode":"27.3","ios":"27.2","bundleId":"com.apple.Preferences"}
{"type":"step","schemaVersion":1,"index":1,"utterance":"Settings Heading","possiblyTruncated":false,"moved":false,"ring":{"x":16,"y":119.67,"width":133,"height":40.67},"seconds":2.3}
{"type":"step","schemaVersion":1,"index":2,"utterance":"Apple Account , Sign in to access your iCloud data, the App Store, Apple services, and more. Button","possiblyTruncated":false,"moved":true,"ring":{"x":16,"y":168,"width":370,"height":90.33},"seconds":0.51}
{"type":"step","schemaVersion":1,"index":3,"utterance":"General Button","possiblyTruncated":false,"moved":true,"ring":{"x":16,"y":293.33,"width":370,"height":52},"seconds":0.51}
```

and ended with:

```json
{"type":"end","schemaVersion":1,"reason":"limit","steps":13}
```

On Android the lines are the same, with a few differences: [a walk there](/talkover/android/#walk-the-screen), and [what is different](/talkover/android/#what-is-different-from-ios).

### How to read them

- **`schemaVersion`** is on every line, right after `type`. It says which shape the line has, and goes up only when a field is renamed, removed or changes its meaning.
- **`start`** says which runner made the walk, with which Xcode and iOS, or which Android and TalkBack, and which app or browser. It does not have the address of a web page. Keep it with the lines: it is how you know later what was tested.
- **`step`** is one place where the screen reader stopped. `utterance` is what it said, unchanged. `null` means it said nothing there.
- **`possiblyTruncated`** is `true` when the text is exactly 64 characters long, counted in UTF-16 units. Apple's call cuts a text there. TalkOver mostly has the whole text, as in step 2, and then this is `false`. On Android it always is.
- **`moved`** says whether the ring went somewhere else: `true` or `false`, and `null` when it cannot be told, as after some scrolls. **`ring`** is where the ring stood, in points, or dp on Android, from the top left of the screen.
- **`end`** says why the walk stopped. Here it is `limit`: the twelve moves asked for. Without `--max-steps`, a walk of an app mostly ends with `stayed`: the screen reader went no further. On iOS, `stayed` means twice the same place and the same words. A walk that got to the end of a web page ends with `page-end`.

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

TalkOver was tried on Xcode 27.2 and 27.3, with iOS 27.2, and on Xcode 27.3 with iOS 27.3. What a run leaves on your Mac: [what stays behind](/talkover/limits/#what-stays-behind).

## Commands

```sh
talkover walk   [address] [--open link] [--max-steps n] [--max-repeats n] [--max-silent n] [--pause seconds] [--pictures folder] [--captions] [--silent] [--text] [--out file]
talkover audit  [--kinds contrast,hitRegion] [--out file]
talkover tree   [--out file]
talkover turn   --orientation portrait|landscape
talkover doctor
talkover diff   [--ring] [--words] <before.jsonl> <after.jsonl>
talkover --version
```

- **`walk`** gives what the screen reader says at each stop: words in a terminal or with `--text`, JSON lines in a file or a pipe. With the address of a web page, it opens and walks that page. `--open` opens a link of an app first. `--max-steps 12`, or `--max-moves 12`, which is the same, stops it after 12 moves. `--max-repeats` and `--max-silent` are only for iOS, `--silent` only for Android.
- **`audit`** runs Apple's accessibility audit.
- **`tree`** dumps the accessibility tree as XCUITest sees it.
- **`turn`** turns the simulator. `audit`, `tree` and `turn` are only for iOS.
- **`doctor`** checks whether this Mac can run them.
- **`diff`** compares the stops of two walks, and needs no simulator and no emulator.
- **`--version`** prints the version of TalkOver.

The first five also take `--udid`, or the device in `TALKOVER_UDID`, for [more than one simulator](#more-than-one-simulator). `walk`, `audit` and `tree` take the app in front; with `--bundle-id com.example.app`, TalkOver first brings that running app to the front, which is safer in a script. On Android it is the package name, and the walk does not start when another app is in front. `--out file` writes the lines into that file instead of stdout; with `--text`, the list then goes to stdout.

`talkover --help` prints the commands, examples and the exit codes, `talkover help --android` those for Android, and `talkover diff --help` those of `diff`. After `npx`, `talkover` alone is not found: write `npx talkover` there too. npm's `talkover` adds `cache clear`, which removes what it built, and `--verbose`, which also shows xcodebuild's output.

The lines of each command are on [JSON output](/talkover/json-output/), with the [exit codes](/talkover/json-output/#exit-codes).
