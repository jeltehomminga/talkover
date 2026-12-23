---
title: FAQ
description: Short answers to the first questions people ask about TalkOver.
---

## Does it work on a real iPhone?

No. On iOS, TalkOver runs in the Simulator only.

## Does it work on Android?

Yes, but it is early. TalkOver walks an Android emulator with real TalkBack, from a clone of the repo. We tried Android 17 only, and no phone. The npm package does not have it. [How to walk on Android](/talkover/android/).

## Do I need the source code of my app?

No. You need the app installed and running in a booted simulator, on the screen you want to hear. TalkOver walks the app in front and leaves it on that screen. It does not build your app or start it again.

## Which frameworks does it work with?

A walk does not look inside your app: it listens to VoiceOver and looks at the screen, so it does not depend on a framework, and your app needs no library or change for it. What VoiceOver can say does depend on what the framework tells iOS about each element. The tree and the audit, and the check for elements that a walk missed, read what XCUITest gives of the app.

Tried so far: Apple's Settings, React Native with Expo, and Flutter 3.50.4, which draws its own controls. On Flutter a few things are [different](/talkover/recipes/flutter/#what-is-different-on-flutter). Other frameworks were not tried yet. If you walk an app made with one, tell us in [Discussions](https://github.com/jeltehomminga/talkover/discussions) what came out. There are recipes for [React Native](/talkover/recipes/react-native/), [Flutter](/talkover/recipes/flutter/), [SwiftUI](/talkover/recipes/swiftui/) and [UIKit](/talkover/recipes/uikit/).

## Will it tell me whether my app is accessible?

No. It gives you evidence, never a verdict: what VoiceOver said at each element and in which order, where its ring was, Apple's audit in Apple's own words, and the accessibility tree. What that means for the people who use your app is for you to decide, or for the tool that reads the lines.

## Does it make sound? Can I mute the Mac?

VoiceOver speaks aloud during a walk. You can mute the Mac: a walk of Settings with the sound muted gave the same 13 texts, word for word.

## Can it run in CI?

Yes. TalkOver's own walk job runs on GitHub's hosted macOS runners, and the [CI recipe](/talkover/recipes/ci/) has a whole workflow with the GitHub Action, which walks and compares with a known-good walk. On another CI, it needs a Mac with Xcode 27.2 or 27.3 and the simulator runtime of iOS 27.2 (newer versions were not tried), a booted simulator, and your app running on the right screen. Let your script wait for `run.sh`: a run stops when the process that started it ends. The exit code and the `end` line tell the script how it went.

## Why does a text end in the middle of a word?

VoiceOver sometimes cuts a text at 64 characters, counted in UTF-16 units. In Settings, the Apple Account row comes back as `"Apple Account , Sign in to access your iCloud data, the App Stor"`. TalkOver cannot tell a cut text from one that is exactly that long, so it marks every text of 64 units with `"possiblyTruncated":true`. Not every long text is cut. The space before the comma is VoiceOver's too.

## Why is `moved` null?

The screenshot could not show whether VoiceOver moved. Often VoiceOver scrolled the screen to reach the next element, as on the step to Screen Time in the walk of Settings. It also happens when the ring cannot be seen, for instance under the Caption Panel, or on a screen that does not have 3 pixels per point. Then TalkOver goes by the words: the same text again gets a `repeat` field. The details are in [did VoiceOver move?](/talkover/how-it-works/#did-voiceover-move)

## How long does a walk take?

In the walk of Settings, each move to a new element took about half a second. A move after which VoiceOver stays takes about 2.3 seconds, and a walk usually has two at the start, to find the first element, and two at the end, at the last one. A silent element takes about 9 seconds. Add the time to start and end xcodebuild, and to turn VoiceOver on and off. The first run also builds the runner, in 5 to 10 seconds.

A tree dump takes 4 to 6 seconds and a turn 4 to 7, nearly all of it to start and end xcodebuild.

## Can I run two at once?

On two simulators, yes. On one simulator, no: a second run waits up to 5 seconds for the first, then is refused.

## What does a run leave behind?

VoiceOver is off afterwards, also when it was on before. The runner app and a few files stay: see [what stays behind](/talkover/limits/#what-stays-behind).
