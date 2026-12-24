---
title: Flutter
description: Walk a Flutter app with VoiceOver on iOS or TalkBack on Android, read what they say at each element, and know what is different on Flutter.
---

This recipe takes you from a Flutter app in the iOS Simulator or an Android emulator to the words that VoiceOver or TalkBack says in it. A walk works on Flutter, and a few things are [different there](#what-is-different-on-flutter).

Tried with Flutter 3.50.4 on one small app: on 22 December 2026 with Xcode 27.3 and an iPhone 18 Pro simulator with iOS 27.2, and on 24 December 2026, one screen of it, on an emulator of a Pixel 9 with Android 17. The outputs on this page were recorded then.

## Start the app

**On iOS** you need Xcode 27.2 or 27.3 and a simulator with iOS 27.2. Use Flutter 3.50.3 or later: its [changelog](https://github.com/flutter/flutter/blob/stable/CHANGELOG.md) lists a fix for VoiceOver on iOS 27, which could not get past the visible items of a list. Older versions were not tried here.

Build the app, install it on the booted simulator and start it, with your own bundle identifier:

```sh
flutter build ios --simulator --debug
xcrun simctl install booted build/ios/iphonesimulator/Runner.app
xcrun simctl launch booted com.example.basket
```

`flutter run` starts the app too; a walk of an app started that way was not tried.

Flutter runs only debug builds in the simulator. A debug build shows a banner in the corner: set `debugShowCheckedModeBanner: false` in your `MaterialApp` to take it away. With that, nothing extra was on the screen or in the walk.

**On Android** you need the Android SDK, a JDK 17 or later and a running emulator with TalkBack: [what you need there](/talkover/android/#what-you-need). Build a release, install it and start it, with your own package name:

```sh
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb shell am start -n com.example.basket/.MainActivity
```

Then go to the screen you want to hear. TalkOver walks the app in front and does not restart it, so the app stays on that screen.

## Walk the screen

With TalkOver installed, as in the [quick start](/talkover/quick-start/):

```sh
talkover walk
```

TalkOver finds the booted simulator by itself, and when none is booted, the emulator that runs. Is more than one running, or one of each? Then say which: [simulators](/talkover/quick-start/#more-than-one-simulator), [emulators](/talkover/android/#when-more-is-running).

The screen reader comes on and moves forward from element to element. At the end VoiceOver is off, and TalkBack is as it was before. The terminal shows what it said at every stop.

## From widgets to speech

```dart
Column(
  children: [
    Semantics(header: true, headingLevel: 1, child: const Text('Basket')),
    IconButton(
      tooltip: 'Remove milk',
      icon: const Icon(Icons.delete),
      onPressed: removeMilk,
    ),
  ],
)
```

These were heard with VoiceOver:

- **A heading needs `headingLevel`.** With `header: true` alone, VoiceOver said "Basket" in the walk. With the level, it said "Basket Heading".
- **The `tooltip` of an `IconButton` is its label.** The button's role comes by itself.
- **A `GestureDetector` has no role.** Around the text "Add to basket", VoiceOver said "Add to basket", and nothing that tells the listener it can be tapped. A button widget has the role.

## Read what VoiceOver said

The stops of a basket screen with these widgets, and the words of each. VoiceOver on iOS:

```text
1. Basket Heading
2. Milk
3. Remove milk Button
4. Bread
5. Remove bread Button
6. Voucher code Text field Double tap to edit.
7. Gift wrap Switch button off Double tap to toggle setting.
8. Pay 4.20 euros Button
```

TalkBack on Android:

```text
1. Basket. Heading
2. Milk
3. Remove milk. Button. Double-tap to activate
4. Bread
5. Remove bread. Button. Double-tap to activate
6. Voucher code. Edit box. Double-tap to edit text. Actions available, use Tap with 3 fingers to view
7. off. . Gift wrap. Switch. Double-tap to toggle
8. Pay 4.20 euros. Button. Double-tap to activate
```

`SwitchListTile` is one stop, with its text and its switch together. The app and the JSON lines of VoiceOver are in [`examples/flutter/`](https://github.com/jeltehomminga/talkover/tree/main/examples/flutter).

## Find a lost label

Keep the lines of a good walk, and compare a later walk with them:

```sh
talkover walk --out walk.jsonl
talkover diff known-good.jsonl walk.jsonl
```

In the same basket, without the tooltip of the first remove button, one line changed:

```json
{"type":"changed","schemaVersion":1,"before":{"line":4,"type":"step","index":3,"utterance":"Remove milk Button","possiblyTruncated":false,"moved":true},"after":{"line":4,"type":"step","index":3,"utterance":"Button","possiblyTruncated":false,"moved":true}}
{"type":"different","schemaVersion":1,"added":0,"removed":0,"changed":1,"unchanged":9}
```

"Button" alone is an icon button without a name. The [CI recipe](/talkover/recipes/ci/) does this on every pull request, on iOS.

## What is different on Flutter

On Android, one of the four walks went from the heading straight to the last button, and ended with `stayed` and exit code 0. That was right after the first start of the app, on a very busy Mac. The other three had all 8 stops. So compare the list with the screen, and walk again when stops are missing.

On iOS:

- **Frames can end between two pixels.** A text can be 27.84 points wide. TalkOver finds the `ring` there since 0.11.1, rounded to whole pixels: in the basket, all 8 stops had a `ring`, and a walk past three buttons "Edit" in a row went on to the last element. Older versions often give `null`, and can end a walk early at neighbours with the same words. With three or four such sides, `ring` is still `null`. See [Limits](/talkover/limits/).
- **An image without a `semanticLabel` is no stop.** VoiceOver passes it by, so a walk does not show it. `talkover tree` does, as an `image` with an empty label.
- **A list was walked to its end.** In a `ListView` of 30 rows with different words, VoiceOver was on every row, in four walks. Only 13 of its 31 stops had a `ring`: at nearly all others, VoiceOver's Caption Panel lay over the element. The words are not affected.
