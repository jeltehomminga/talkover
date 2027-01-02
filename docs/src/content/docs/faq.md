---
title: FAQ
description: Short answers to the first questions people ask about TalkOver.
---

## Does it work on web pages?

Yes. `npx talkover walk https://example.com`, with your own address, opens the page in Safari in the iOS Simulator, or in Chrome on an Android emulator, and walks it from the first to the last element with VoiceOver or TalkBack. A page on your own Mac works too, such as `localhost:3000`. [How to walk a web page](/talkover/web-pages/).

## Does it walk a browser on the desktop?

No. Only Safari on iOS and Chrome on Android, so nothing of VoiceOver on the Mac, NVDA or JAWS. For those, [Guidepup](https://www.guidepup.dev/) has an API.

## Does it work on Android?

Yes, for apps and for web pages in Chrome. TalkOver walks an Android emulator with real TalkBack, with the same command and the same JSON lines, and needs no Xcode for that. It was tried on Android 17 only. [How to walk on Android](/talkover/android/).

## Does it work on a real iPhone?

No. On iOS, TalkOver runs in the Simulator only.

## Does it work on an Android phone?

It may, but we did not try one. TalkOver never takes a phone by itself: [name it with `--udid`](/talkover/android/#when-more-is-running).

## I have a simulator and an emulator open. Which one does it walk?

The simulator. For the emulator, shut the simulator down, or add `--udid emulator-5554`, with the serial that `adb devices` shows, or set `TALKOVER_UDID` to it for every command. Without `--udid`, stderr says which device a walk took.

## Do I need the source code?

No. For a web page, its address is enough. For an app, you need it installed in a booted simulator or an emulator, and open on the screen you want to hear. TalkOver walks the app in front and leaves it on that screen. With `--open`, it opens a link of your app first, which also starts an app that does not run. It does not build your app, and does not stop it.

## Which frameworks does it work with?

A walk takes what the screen reader says and where it is, so it does not depend on a framework, and your app or page needs no library or change for it. The words come from the screen reader alone. TalkOver also reads the accessibility tree, to know where the screen reader is and to find elements that the walk missed. What the screen reader can say does depend on what the framework tells iOS or Android about each element. So do the check for elements that a walk missed and, on iOS, the tree and the audit.

Tried so far on iOS: Apple's Settings, React Native with Expo, and Flutter 3.50.4, which draws its own controls. On Flutter a few things are [different](/talkover/recipes/flutter/#what-is-different-on-flutter). On Android: Android's Settings, React Native with Expo, and one screen of Flutter 3.50.4. Apps made with SwiftUI, UIKit, Jetpack Compose or Android's own views were not tried yet. For web pages the framework makes no difference that we know of: what counts is the HTML that reaches the browser. [Which pages were tried](/talkover/web-pages/#what-was-tried). If you walk an app made with another framework, tell us in [Discussions](https://github.com/jeltehomminga/talkover/discussions) what came out. There are recipes for [React Native](/talkover/recipes/react-native/) and [Flutter](/talkover/recipes/flutter/), and, not walked by us yet, for iOS alone [SwiftUI](/talkover/recipes/swiftui/) and [UIKit](/talkover/recipes/uikit/).

## Does it work with Bun?

Yes: `bunx talkover` runs the command and `bun add --dev talkover` installs the package, also on a Mac without Node; tried with Bun 1.4.4, with a walk on iOS and one on Android.

## Another package has a command `talkover` too. Which one runs?

[`mweb-talkover`](https://github.com/msr2604/mweb-talkover), by another maker, installs a command with the same name. In a project that has both, npm gives the command to only one of them, without a warning: to the one that you installed last, and after a fresh `npm install` or `npm ci` to `mweb-talkover`. A version, as in `npx talkover@latest`, does not change that. This always runs ours:

```sh
node node_modules/talkover/dist/cli.js walk
```

In a folder without that package, `npx talkover` is ours.

## Will it tell me whether my app or page is accessible?

No. It gives you evidence, never a verdict: what VoiceOver or TalkBack said at each element and in which order, and where it was; on iOS also Apple's audit in Apple's own words, and the accessibility tree. What that means for the people who use it is for you to decide, or for the tool that reads the lines.

## Does it make sound? Can I mute the Mac?

The screen reader speaks aloud during a walk. You can mute the Mac: a walk of Apple's Settings with the sound muted gave the same 13 texts, word for word. On Android, `--silent` leaves TalkBack's voice out, and the lines are the same.

## Can it run in CI?

On iOS, yes. TalkOver's own walk job runs on GitHub's hosted macOS runners, and the [CI recipe](/talkover/recipes/ci/) has a whole workflow with the GitHub Action, which walks and compares with a known-good walk. On another CI, it needs a Mac with Xcode 27.2 or 27.3 and the simulator runtime of iOS 27.2 or 27.3 (newer versions were not tried), a booted simulator, and your app running on the right screen. The Action walks an app, and does not take the address of a web page. Let your script wait for `run.sh`: a run stops when the process that started it ends. The exit code and the `end` line tell the script how it went.

For Android there is no GitHub Action: GitHub's Apple silicon Macs cannot run an Android emulator, and a walk needs a Mac. What you can do is walk on your own Mac, keep the lines in the app's repo, and [compare a later walk with them](/talkover/recipes/ci/#walk-on-android-and-compare). `talkover diff` needs no emulator and no simulator.

## Why does a text end in the middle of a word?

This happens on iOS only, and rarely now: Apple's call cuts a text at 64 characters, counted in UTF-16 units, and TalkOver takes the whole text from [VoiceOver's own log](/talkover/how-it-works/#voiceovers-own-log). Only when that log has no answer, a text can still be cut, as in the recorded walk of Settings, which is from before TalkOver read the log: there the Apple Account row comes back as `"Apple Account , Sign in to access your iCloud data, the App Stor"`. TalkOver cannot tell a cut text from one that is exactly that long, so it marks every text of 64 units with `"possiblyTruncated":true`. Not every long text is cut. The space before the comma is VoiceOver's too.

## Why is `moved` null?

This happens on iOS only: neither the screenshot nor VoiceOver's own log could tell whether VoiceOver moved. The screenshot often cannot when VoiceOver scrolled the screen to reach the next element, as on the step to Screen Time in the recorded walk of Settings. It also cannot when the ring cannot be seen, for instance under the Caption Panel, or on a screen that does not have 3 pixels per point. Then TalkOver goes by the words: the same text again gets a `repeat` field. The details are in [did VoiceOver move?](/talkover/how-it-works/#did-voiceover-move)

## How long does a walk take?

On iOS, in the walk of Settings, each move to a new element took about half a second. A move after which VoiceOver stays takes about 2.3 seconds, and a walk usually has two at the start, to find the first element, and two at the end, at the last one. A silent element takes about 9 seconds. Add the time to start and end xcodebuild, and to turn VoiceOver on and off. The first run also builds the runner, in 5 to 10 seconds.

A web page of 14 stops took 35 to 55 seconds on iOS, with the time to open it.

On Android, each move in the React Native basket took 1.1 to 1.3 seconds. The first walk also builds a small helper app and installs it, in a few seconds.

On iOS, a tree dump takes 4 to 6 seconds and a turn 4 to 7, nearly all of it to start and end xcodebuild.

## Can I run two at once?

On two simulators, yes. On one simulator or one Android device, no: a second run waits up to 5 seconds for the first, then is refused.

## What does a run leave behind?

VoiceOver is off afterwards, also when it was on before. On Android, TalkBack and the speech engine go back to what they were. A small app and a few files stay: see [what stays behind](/talkover/limits/#what-stays-behind).
