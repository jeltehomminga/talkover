---
title: React Native
description: Walk a React Native or Expo app with VoiceOver and read what it says at each element.
---

This recipe takes you from a React Native app in the iOS Simulator to the words VoiceOver says in it. It works the same for Expo and for the React Native CLI.

## Start the app

TalkOver needs Xcode 27.2 or later and a booted simulator with iOS 27.2 or later. List the booted simulators:

```sh
xcrun simctl list devices booted
```

Keep the UDID of yours, the long code in brackets, in a variable:

```sh
export UDID=<udid>
```

None booted yet? `xcrun simctl list devices available` lists them all, `xcrun simctl boot <udid>` starts one, and `open -a Simulator` shows it.

Build the app and start it on that simulator. With Expo:

```sh
npx expo run:ios --device "$UDID"
```

With the React Native CLI:

```sh
npx react-native run-ios --udid "$UDID"
```

A Release build has no development warnings on the screen, so VoiceOver reads only your app: add `--configuration Release` for Expo, or `--mode Release` for the React Native CLI.

Then go to the screen you want to hear. TalkOver brings the app to the front and does not restart it, so the app stays on that screen.

## Find the bundle id

With Expo, it is `ios.bundleIdentifier` in `app.json`:

```json
{
  "expo": {
    "ios": {
      "bundleIdentifier": "com.example.basket"
    }
  }
}
```

With the React Native CLI, it is the bundle identifier of the app's target in the Xcode project in `ios/`. To see the bundle id of every app on the simulator:

```sh
xcrun simctl listapps "$UDID" | grep CFBundleIdentifier
```

## Walk the screen

In the app's folder, with npm, which fetches TalkOver the first time:

```sh
npx talkover walk --udid "$UDID" --bundle-id com.example.basket --out walk.jsonl
```

With only one booted simulator, `--udid` can go. Without npm, as in the [quick start](/talkover/quick-start/), `talkover walk` from an install and `bin/talkover walk` from a clone take the same options.

VoiceOver comes on, moves forward from element to element, and is off again at the end. Every place where it stops is one JSON line, written into `walk.jsonl`. The [JSON output page](/talkover/json-output/) explains every field.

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

The label comes first, then the role word. That is how VoiceOver spoke in Settings: "Settings Heading", "General Button". So the expected shape here, not a recorded one, is "Basket Heading" and "Remove milk Button". Without `accessibilityRole`, a `Pressable` has no role: expect "Remove milk" alone, and nothing that tells the listener it can be tapped.

## Read what VoiceOver said

List every stop with its number and its words:

```sh
jq -r 'select(.type == "step") | "\(.index)  \(.utterance)"' walk.jsonl
```

For the walk of Apple's Settings app, it prints:

```text
1  Settings Heading
2  Apple Account , Sign in to access your iCloud data, the App Stor
3  General Button
4  Accessibility Button
5  Action Button Button
6  Appearance Button
7  Camera Button
8  Home Screen & App Library Button
9  Search Button
10  Siri Button
11  StandBy Button
12  Screen Time Button
13  Passcode Button
```

Find your labels in the list, each with its role word after it. A stop that prints `null` is a place where VoiceOver said nothing.

## In a Jest test

The npm package has a [JavaScript API](/talkover/javascript-api/) too, and the app's own Jest setup loads it as it is, with no flag: for instance `jest-expo`, the preset of an Expo app. Add it with `npm install --save-dev talkover`, and write a test:

```js
import { walkAll } from 'talkover';

test('the basket names what goes', async () => {
  const stops = await walkAll({ bundleId: 'com.example.basket', udid: process.env.UDID, maxSteps: 12 });
  expect(stops.map((stop) => stop.utterance)).toContain('Remove milk Button');
}, 120_000);
```

Start the app on the right screen before the test, as above. A walk takes up to a minute, and VoiceOver speaks aloud. TalkOver's repo has a plain Jest example in `examples/jest/`, which walks Settings. With more than one test file, or to stop a walk that takes too long, read [the part on Jest](/talkover/javascript-api/#in-jest) first.
