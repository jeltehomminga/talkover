---
title: React Native
description: Walk a React Native or Expo app with VoiceOver and read what it says at each element.
---

This recipe takes you from a React Native app in the iOS Simulator to the words VoiceOver says in it. It works the same for Expo and for the React Native CLI.

## Start the app

You need Xcode 27.2 or 27.3 and a simulator with iOS 27.2. Newer versions were not tried.

With Expo, TalkOver was tried on an app of SDK 58. An app of SDK 57 that is built with Xcode 27 opens on iOS 27 only with [`ios.enableSceneSupport`](https://docs.expo.dev/versions/v57.0.0/sdk/build-properties/) of `expo-build-properties`, says Expo; that was not tried here.

Build the app and start it. Both commands take the booted simulator. With Expo:

```sh
npx expo run:ios
```

With the React Native CLI:

```sh
npx react-native run-ios
```

A Release build has no development warnings on the screen, so VoiceOver reads only your app: add `--configuration Release` for Expo, or `--mode Release` for the React Native CLI.

Then go to the screen you want to hear. TalkOver walks the app in front and does not restart it, so the app stays on that screen.

## Walk the screen

In the app's folder, with npm, which fetches TalkOver the first time:

```sh
npx talkover walk
```

TalkOver finds the booted simulator by itself. Is more than one booted? Then [say which one](/talkover/quick-start/#more-than-one-simulator). Without npm, as in the [quick start](/talkover/quick-start/), `talkover walk` from an install and `bin/talkover walk` from a clone take the same options.

VoiceOver comes on, moves forward from element to element, and is off again at the end. The terminal shows what it said at every stop.

## From props to speech

```tsx
import { Pressable, Text, View } from 'react-native';

export function Basket({ onRemoveMilk }: { onRemoveMilk: () => void }) {
  return (
    <View>
      <Text accessibilityRole="header">Basket</Text>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel="Remove milk"
        onPress={onRemoveMilk}
      >
        <Text>Remove</Text>
      </Pressable>
    </View>
  );
}
```

`accessibilityRole="header"` makes the text a heading. `accessibilityRole="button"` tells VoiceOver that it can be tapped. `accessibilityLabel` gives the words: "Remove" alone does not say what goes.

The label comes first, then the role word. In [a recorded walk of a small Expo app](/talkover/transcripts/#a-react-native-screen) with this heading and this button, VoiceOver said "Basket Heading" and "Remove milk Button". Without `accessibilityRole`, a `Pressable` has no role: in [the same app with mistakes](/talkover/transcripts/#the-same-screen-with-mistakes), VoiceOver said "Add to basket" alone, and nothing that tells the listener it can be tapped.

## Read what VoiceOver said

For Apple's Settings app, the list begins like this:

```text
1. Settings Heading
2. Apple Account , Sign in to access your iCloud data, the App Stor (may be cut off)
3. General Button
4. Accessibility Button
5. Action Button Button
```

Find your labels in the list, each with its role word after it. `(no speech)` is a stop where VoiceOver said nothing. For a script, [write JSON lines](/talkover/quick-start/#json-lines-for-scripts).

## In a Jest test

The npm package has a [JavaScript API](/talkover/javascript-api/) too, and the app's own Jest setup loads it as it is, with no flag: for instance `jest-expo`, the preset of an Expo app. Add it with `npm install --save-dev talkover`, and write a test:

```js
import { walkAll } from 'talkover';

test('the basket names what goes', async () => {
  const stops = await walkAll({ bundleId: 'com.example.basket', maxSteps: 12 });
  expect(stops.map((stop) => stop.utterance)).toContain('Remove milk Button');
}, 120_000);
```

`bundleId` makes sure that the test walks your app and no other. With Expo, it is `ios.bundleIdentifier` in `app.json`; with the React Native CLI, the bundle identifier of the target in the Xcode project in `ios/`.

Start the app on the right screen before the test, as above. A walk takes up to a minute, and VoiceOver speaks aloud. TalkOver's repo has a plain Jest example in `examples/jest/`, which walks Settings. With more than one test file, or to stop a walk that takes too long, read [the part on Jest](/talkover/javascript-api/#in-jest) first.
