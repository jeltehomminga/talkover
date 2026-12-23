---
title: JavaScript API
description: Walk a screen with VoiceOver, or with TalkBack on Android, from a Node.js script or test, with walk() and walkAll() of the npm package talkover.
---

The npm package `talkover` has a JavaScript API next to its command. It starts the same `run.sh` as the command, and gives you the `step` lines of a walk as objects. It needs Node 24 or later, and a Mac that can run a walk: Xcode 27.2 or later and a booted iPhone simulator with iOS 27.2 or later, with your app open on the screen to walk. Early: it also walks [an Android emulator](/talkover/android/), which needs no Xcode.

```sh
npm install --save-dev talkover
```

The package has two builds of the same code: an ES module for `import`, and CommonJS for `require()`. Node, Jest and TypeScript pick the one that fits, with its types:

```js
const { walkAll } = require('talkover');
```

## walkAll()

Walks the screen and returns every stop:

```js
import { walkAll } from 'talkover';

const stops = await walkAll({ maxSteps: 12 });
console.log(stops.map((stop) => stop.utterance));
```

`onEnd` gets the `end` line of the walk, which says why it ended. `limit` means that it was cut off at `maxSteps`, so the screen may go on. Check it before a test says that something is not on the screen:

```js
import assert from 'node:assert/strict';
import { walkAll } from 'talkover';

let end;
const stops = await walkAll({ bundleId: 'com.example.app', onEnd: (line) => (end = line) });
assert.equal(end.reason, 'stayed'); // VoiceOver moved no further
```

## walk()

Yields each stop as VoiceOver reaches it:

```js
import { walk } from 'talkover';

const controller = new AbortController();
for await (const stop of walk({ bundleId: 'com.apple.Preferences', signal: controller.signal })) {
  console.log(stop.index, stop.utterance);
  if (stop.index === 3) controller.abort();
}
```

With `udid: 'emulator-5554'`, both walk that Android emulator with TalkBack. Without `udid`, they walk the one emulator that runs when no simulator is booted. What this page says about VoiceOver then goes for TalkBack, except [what is different from iOS](/talkover/android/#what-is-different-from-ios).

An abort, a `break` out of the loop, or an error thrown inside it stops the walk as Ctrl+C does: `run.sh` gets SIGINT, the runner turns VoiceOver off, and only then does the loop end. After an abort, the loop yields no more stops, and throws the signal's reason: an `AbortError` for `abort()` without a reason, a `TimeoutError` for `AbortSignal.timeout()`. An abort while the runner is still being built ends the walk when that build is done. Ctrl+C in a terminal stops the walk the same way. When the Node process is killed outright, `run.sh` sees its caller go and stops by itself.

## Options

| Option | Type | Meaning |
|---|---|---|
| `bundleId` | string | The app, such as `com.apple.Preferences`, which has to be running. Without it, the app in front; with none or several in front, the walk throws. In a test, name the app. On Android its package, and it has to be in front |
| `udid` | string | The simulator, or the serial of an Android emulator, as `adb devices` shows it. Without it, the one booted simulator with iOS 27.2 or later, and when none is booted, the one Android emulator that runs. With several, or with neither, the walk throws |
| `android` | boolean | `true` walks the one Android device that `adb` shows. Not needed with its serial in `udid` |
| `silent` | boolean | Only on Android: `true` leaves TalkBack's voice out |
| `maxSteps` | number | The walk stops after this many moves of VoiceOver. 200 by default |
| `maxRepeats` | number | `--max-repeats` of the command. On Android the walk throws |
| `maxSilent` | number | `--max-silent` of the command. On Android the walk throws |
| `pause` | number | Seconds to wait after each stop, from 0 to 10, so that VoiceOver can finish speaking |
| `pictures` | string | A folder for a screenshot of each stop, relative to the current folder |
| `signal` | AbortSignal | Stops the walk |
| `onEnd` | function | Gets the [`end` line](/talkover/json-output/#end-of-a-walk) of the walk, with `reason`, `steps` and, after an error, `message`. When the walk missed elements above its first stop or below its last one, it has `notReached` too. Not called after a `break`, or when the walk ended without that line |
| `verbose` | boolean | Also `run.sh`'s messages and the output of xcodebuild on stderr |

What each `reason` means, and what the limits do: [how a walk ends](/talkover/how-it-works/#how-a-walk-ends). VoiceOver can also [get stuck](/talkover/limits/) in the middle of a screen, and the walk then ends with `stayed` too.

## What a stop holds

One object for each `step` line, with the fields of [the step line](/talkover/json-output/#step) except `type` and `schemaVersion`, and with `timestamp`. `stay` lines, moves after which VoiceOver was still in the same place, are not yielded.

| Field | Type | Meaning |
|---|---|---|
| `index` | number | Counts the stops, from 1 |
| `utterance` | string or null | What VoiceOver said, unchanged. `null` when it said nothing |
| `texts` | array | Only on Android, when TalkBack said more than one text at this stop: each text on its own |
| `possiblyTruncated` | boolean | Only with a text: `true` when it is exactly 64 UTF-16 units long, where VoiceOver sometimes cuts a text off |
| `error` | string | Only without a text: `"noSpeech"` |
| `repeat` | number | Only when the same text came again after a move that the screen could not show |
| `moved` | boolean or null | Whether VoiceOver went to another place; `null` when the screen cannot show it |
| `ring` | object or null | The frame of VoiceOver's ring around the element, in points, on Android in dp: `x`, `y`, `width`, `height` |
| `seconds` | number | How long Apple's call took; on Android from the start of the swipe until TalkBack was done |
| `picture` | string | Only with `pictures`: the file of the screenshot |
| `timestamp` | string | When your loop got the stop, as an ISO time |

Apple's service gives no element ids, so a stop has none. TypeScript types come with the package: `Utterance`, `End`, `MissedElement`, `WalkOptions` and `TalkOverError`.

## Errors

The loop throws a `TalkOverError` when the walk cannot run, ends with an error, or ends without an `end` line. Its `message` is what `run.sh` said on stderr, and its `exitCode` is that of `run.sh`: 1 when it could not run or failed, 2 when this Mac or the simulator is not ready (macOS, Xcode or iOS older than 27.2, or the simulator not booted or not found; on Android the SDK, the JDK or the device), 128 plus n after signal n.

```js
import { walkAll, TalkOverError } from 'talkover';

try {
  await walkAll({ bundleId: 'com.example.app' });
} catch (error) {
  if (error instanceof TalkOverError && error.exitCode === 2) console.error('Not ready:', error.message);
  else throw error;
}
```

Each of the two builds has its own `TalkOverError` class, and `instanceof` only knows the class of the build that the same code loaded. So load `talkover` one way in a process, all with `import` or all with `require()`. Where that is not sure, test `error.name === 'TalkOverError'` and `exitCode` instead.

## In Jest

Jest's usual setup loads `talkover` with `require()`, with no flag and no change to that setup, also in an Expo app with `jest-expo`. In such an app a test file may write `import`, because the app's Babel setup turns it into `require()`. Jest without a Babel config needs `require()` itself, as in `examples/jest/`:

```js
const { walkAll } = require('talkover');

test('VoiceOver starts at the heading of Settings', async () => {
  const stops = await walkAll({ bundleId: 'com.apple.Preferences', maxSteps: 5, signal: AbortSignal.timeout(110_000) });
  expect(stops[0].utterance).toMatch(/^Settings/);
}, 120_000);
```

A walk takes up to a minute, and the first one also builds the runner, so give the test a long time limit. The whole example is in TalkOver's repo, in `examples/jest/`. The [React Native recipe](/talkover/recipes/react-native/) shows a walk in an app's own Jest setup.

Jest does not stop a walk when a test runs out of time. The `signal` does, so keep its time below that of the test. And Jest runs test files in parallel, while one simulator takes one walk at a time: a second walk waits 5 seconds and then fails. Run the tests with `--runInBand`, or give each worker a simulator of its own with `udid`.

## The build

The first walk builds TalkOver's runner, in 5 to 10 seconds, in `~/Library/Caches/talkover/<Xcode build>/<TalkOver version>/`. A new Xcode or a new TalkOver builds once more, in a folder of its own. For Android, the first walk builds a helper app in `~/Library/Caches/talkover/<TalkOver version>/android/`. `npx talkover cache clear` removes them all. When you set `TALKOVER_BUILD_DIR`, the build goes into that folder instead.
