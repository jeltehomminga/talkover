---
title: Flutter
description: Walk a Flutter app with VoiceOver, read what it says at each element, and know what is different on Flutter.
---

This recipe takes you from a Flutter app in the iOS Simulator to the words VoiceOver says in it. A walk works on Flutter, with [limits](#what-is-different-on-flutter): TalkOver often cannot tell where an element is on the screen.

Tried on 22 December 2026 with Flutter 3.50.4, Xcode 27.3 and an iPhone 18 Pro simulator with iOS 27.2, on one small app. Every output on this page was recorded then.

## Start the app

You need Xcode 27.2 or 27.3 and a simulator with iOS 27.2. Use Flutter 3.50.3 or later: its [changelog](https://github.com/flutter/flutter/blob/stable/CHANGELOG.md) lists a fix for VoiceOver on iOS 27, which could not get past the visible items of a list. Older versions were not tried here.

Build the app, install it on the booted simulator and start it, with your own bundle identifier:

```sh
flutter build ios --simulator --debug
xcrun simctl install booted build/ios/iphonesimulator/Runner.app
xcrun simctl launch booted com.example.basket
```

`flutter run` starts the app too; a walk of an app started that way was not tried.

Flutter runs only debug builds in the simulator. A debug build shows a banner in the corner: set `debugShowCheckedModeBanner: false` in your `MaterialApp` to take it away. With that, nothing extra was on the screen or in the walk.

Then go to the screen you want to hear. TalkOver walks the app in front and does not restart it, so the app stays on that screen.

## Walk the screen

With TalkOver installed, as in the [quick start](/talkover/quick-start/):

```sh
talkover walk
```

TalkOver finds the booted simulator by itself. Is more than one booted? Then [say which one](/talkover/quick-start/#more-than-one-simulator).

VoiceOver comes on, moves forward from element to element, and is off again at the end. The terminal shows what it said at every stop.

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

- **A heading needs `headingLevel`.** With `header: true` alone, VoiceOver said "Basket" in the walk. With the level, it said "Basket Heading".
- **The `tooltip` of an `IconButton` is its label.** The button's role comes by itself.
- **A `GestureDetector` has no role.** Around the text "Add to basket", VoiceOver said "Add to basket", and nothing that tells the listener it can be tapped. A button widget has the role.

## Read what VoiceOver said

The stops of a basket screen with these widgets, and the words of each:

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

`SwitchListTile` is one stop, with its text and its switch together. The app and the JSON lines are in [`examples/flutter/`](https://github.com/jeltehomminga/talkover/tree/main/examples/flutter).

## Find a lost label

Keep the lines of a good walk, and compare a later walk with them:

```sh
talkover walk --out walk.jsonl
talkover diff known-good.jsonl walk.jsonl
```

In the same basket, without the tooltip of the first remove button, one line changed:

```json
{"type":"changed","schemaVersion":1,"before":{"line":4,"type":"step","index":3,"utterance":"Remove milk Button","possiblyTruncated":false,"moved":null},"after":{"line":4,"type":"step","index":3,"utterance":"Button","possiblyTruncated":false,"moved":null}}
{"type":"different","schemaVersion":1,"added":0,"removed":0,"changed":1,"unchanged":9}
```

"Button" alone is an icon button without a name. The [CI recipe](/talkover/recipes/ci/) does this on every pull request.

## What is different on Flutter

- **`ring` is often `null`.** Flutter gives many elements a frame that ends between two pixels, such as a text of 27.84 points wide. iOS then draws a soft edge on VoiceOver's ring there, and TalkOver does not recognise it. In the basket, 6 of the 8 stops had a `ring`. The words are not affected.
- **Neighbours with the same words can end a walk early.** Without a `ring`, TalkOver cannot see that VoiceOver moved, and the same words count as a repeat. On a screen with three buttons "Edit" in a row, the walk ended at the third with `repeat`, and missed a text and a button after them. With `--max-repeats 5` it reached both. See [Limits](/talkover/limits/#what-voiceover-can-get-wrong).
- **An image without a `semanticLabel` is no stop.** VoiceOver passes it by, so a walk does not show it. `talkover tree` does, as an `image` with an empty label.
- **A list was walked to its end.** In a `ListView` of 30 rows with different words, VoiceOver was on every row, in three walks.
