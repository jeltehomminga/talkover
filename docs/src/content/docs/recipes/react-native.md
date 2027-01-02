---
title: React Native
description: Walk a React Native or Expo app with VoiceOver on iOS and TalkBack on Android, and read what they say at each element.
---

This recipe takes you from a React Native app in the iOS Simulator or an Android emulator to the words that VoiceOver or TalkBack says in it. It works the same for Expo and for the React Native CLI.

## Start the app

**On iOS** you need Xcode 27.2 or 27.3 and a booted simulator with iOS 27.2. Newer versions were not tried. **On Android** you need the Android SDK, a JDK 17 or later and a running emulator with TalkBack: [what you need there](/talkover/android/#what-you-need).

With Expo, TalkOver was tried on an app of SDK 58. On iOS, an app of SDK 57 that is built with Xcode 27 opens on iOS 27 only with [`ios.enableSceneSupport`](https://docs.expo.dev/versions/v57.0.0/sdk/build-properties/) of `expo-build-properties`, says Expo; that was not tried here.

Build the app and start it:

| App | iOS | Android |
|---|---|---|
| Expo | `npx expo run:ios` | `npx expo run:android` |
| React Native CLI | `npx react-native run-ios` | `npx react-native run-android` |

A Release build has no development warnings on the screen, so the screen reader reads only your app. Add:

| App | iOS | Android |
|---|---|---|
| Expo | `--configuration Release` | `--variant release` |
| React Native CLI | `--mode Release` | `--mode release` |

On Android, the Expo commands were tried, and those of the React Native CLI not.

Then go to the screen you want to hear. TalkOver walks the app in front and does not restart it, so the app stays on that screen. When your app has links, `npx talkover walk --open 'basket://orders'` goes there first: [how to add them](/talkover/recipes/customer-journey/#add-a-link-to-a-react-native-app).

## Walk the screen

In the app's folder, with npm, which fetches TalkOver the first time:

```sh
npx talkover walk
```

TalkOver finds the booted simulator by itself, and when none is booted, the emulator that runs. Is more than one running, or one of each? Then say which: [simulators](/talkover/quick-start/#more-than-one-simulator), [emulators](/talkover/android/#when-more-is-running). Without npm, as in the [quick start](/talkover/quick-start/), `talkover walk` from an install and `bin/talkover walk` from a clone take the same options.

The screen reader comes on and moves forward from element to element. At the end VoiceOver is off, and TalkBack is as it was before. The terminal shows what it said at every stop.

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

`accessibilityRole="header"` makes the text a heading. `accessibilityRole="button"` makes the screen reader say that it is a button. `accessibilityLabel` gives the words: "Remove" alone does not say what goes.

The label comes first, then the role word. In recorded walks of a small Expo app, these were the words:

| Element | VoiceOver | TalkBack |
|---|---|---|
| The heading | `Basket Heading` | `Basket. Heading` |
| The button | `Remove milk Button` | `Remove milk. Button. Double-tap to activate` |
| A `Pressable` without `accessibilityRole` | `Add to basket` | `Add to basket. Double-tap to activate` |

Without `accessibilityRole`, a `Pressable` has no role. VoiceOver then says nothing that tells the listener it can be tapped. TalkBack gives the hint, but does not say that it is a button. The walks: [the screen with VoiceOver](/talkover/transcripts/#a-react-native-screen), and the same app with mistakes, [with VoiceOver](/talkover/transcripts/#the-same-screen-with-mistakes) and [with TalkBack](/talkover/transcripts/#the-same-screen-with-mistakes-with-talkback).

## Read what VoiceOver said

For Apple's Settings app, with VoiceOver, the list begins like this:

```text
1. Settings Heading
2. Apple Account , Sign in to access your iCloud data, the App Store, Apple services, and more. Button
3. General Button
4. Accessibility Button
5. Action Button Button
```

Find your labels in the list, each with its role word after it. `(no speech)` is a stop where the screen reader said nothing. For a script, [write JSON lines](/talkover/quick-start/#json-lines-for-scripts).

## In a Jest test

The npm package has a [JavaScript API](/talkover/javascript-api/) too, and the app's own Jest setup loads it as it is, with no flag: for instance `jest-expo`, the preset of an Expo app. Add it with `npm install --save-dev talkover`, and write a test:

```js
import { walkAll } from 'talkover';

test('the basket names what goes', async () => {
  const stops = await walkAll({ bundleId: 'com.example.basket', maxSteps: 12 });
  expect(stops.map((stop) => stop.utterance)).toContain('Remove milk Button');
}, 120_000);
```

These are VoiceOver's words. On Android, expect TalkBack's: `Remove milk. Button. Double-tap to activate`.

`bundleId` makes sure that the test walks your app and no other. With Expo, it is `ios.bundleIdentifier` or `android.package` in `app.json`; with the React Native CLI, the bundle identifier of the target in the Xcode project in `ios/`, or the `applicationId` in `android/app/build.gradle`.

Start the app on the right screen before the test, as above. A walk of 12 moves takes up to a minute, and [a longer one takes more](/talkover/javascript-api/#in-jest). The screen reader speaks aloud. On Android, `silent: true` leaves the voice out. TalkOver's repo has a plain Jest example in `examples/jest/`, which walks Settings on iOS. With more than one test file, or to stop a walk that takes too long, read [the part on Jest](/talkover/javascript-api/#in-jest) first.
