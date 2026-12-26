---
title: A customer journey
description: Get to each screen of a flow in your app, walk it with VoiceOver on iOS or TalkBack on Android, keep the walks, and see later what changed.
---

A checkout or a sign-up runs over several screens. TalkOver walks the screen that is in front: it opens no screen and taps nothing. So for a journey, you open each screen, walk it, and keep the walk. This page shows how, on iOS and on Android.

Tried on 25 December 2026 with a [small Expo app of three screens](https://github.com/jeltehomminga/talkover/blob/main/examples/react-native/App.js), on an iPhone 18 Pro simulator with iOS 27.2 and on an emulator with Android 17. It opens a screen by a link, and on iOS also by a launch argument; [how to build it](https://github.com/jeltehomminga/talkover/blob/main/examples/react-native/transcript.md#the-app). For the taps we added a button to its orders, which the app in the repo does not have. The name of the app is `com.example.basket` and its links begin with `basket://`: put your own in their place.

You need what the [quick start](/talkover/quick-start/) needs, and for Android [a few things more](/talkover/android/#what-you-need). `jq`, which reads the lines, comes with macOS. The walk turns the screen reader on and off by itself.

## Pick the screens

Take the few screens that someone cannot do without, such as the basket, the address, the payment and the confirmation. A screen that has two looks, such as a form with and without an error, counts as two.

## Get to a screen

| | iOS | Android |
|---|---|---|
| **A link** | Good, after one question | **The best way** |
| **A launch argument** | **The best way**, when the app reads one | Needs native code in React Native |
| **A tool that taps** | Works, when it has ended before the walk | Works, when it has ended before the walk |
| **By hand** | Always works | Always works |

### With a link

On iOS:

```sh
xcrun simctl openurl booted basket://orders
```

On Android:

```sh
adb shell am start -W -a android.intent.action.VIEW -d basket://orders com.example.basket
```

**On iOS, the first link asks "Open in “Basket”?".** Tap **Open**. The simulator remembers it, also after you install the app again. A second link before you answered asks a second time. So open one link and answer before the first walk. With the question up, a walk of an app that was stopped ends with `com.example.basket is not running` and exit code 1. When the app was running behind it, the walk reads the question, `Cancel Button` and `Open Button`, and ends with exit code 0.

Where nobody can tap, this line gives the answer beforehand. Apple does not document it. It worked on iOS 27.2, on a simulator whose answer we had taken away:

```sh
xcrun simctl spawn booted defaults write com.apple.launchservices.schemeapproval \
  "com.apple.CoreSimulator.CoreSimulatorBridge-->basket" com.example.basket
```

**On Android, keep `-a android.intent.action.VIEW`.** Without it, the command opens nothing and says `Activity not started`. When more than one device is connected, `adb` needs `-s` and the serial that `adb devices` shows, such as `adb -s emulator-5554 shell …`.

Put quotes around a link with `?` or `&` in it, and on Android two pairs, because the device has a shell too: `"'basket://pay?id=1&x=2'"`.

### With a launch argument

On iOS, an app finds `-screen orders` in its settings (`UserDefaults`), and can open that screen:

```sh
xcrun simctl terminate booted com.example.basket
xcrun simctl launch booted com.example.basket -screen orders
```

`terminate` comes first, because an app that runs already does not see the argument and stays where it was. It says `found nothing to terminate` when the app was not running, which is fine.

On Android, the counterpart is an extra, such as `--es screen orders`. React Native does not pass it on to JavaScript, so there the app opened on its first screen. Use [a link](#add-a-link-to-a-react-native-app).

### By hand, or with a tool that taps

Tap your way to the screen, and then walk. Tools can tap too. On iOS, for instance [AXe](https://github.com/cameroncooke/AXe), with the UDID of the simulator in `UDID`:

```sh
axe tap --label "Your orders" --udid "$UDID"
```

On Android `adb`, with a place in pixels:

```sh
adb shell input tap 540 1180
```

A walk right after one tap worked with both. The tool has to be done before the walk starts, and must not touch the screen until it ends: see [one run per simulator or emulator](/talkover/limits/#while-it-runs). A test tool that taps through a whole flow, such as [Maestro](https://docs.maestro.dev/), was not tried.

## Before you walk

- **Logged in**, with the same test account and the same data each time.
- **Questions answered**, such as those for notifications or the location. On Android, one that comes up during a walk ends it with an error; on iOS that was not tried.
- **Loading finished.** A screen that took 12 seconds to load was walked too soon: VoiceOver said `Loading` twice and went on in the middle, past the heading, and TalkBack began with `Loading`. Both walks ended with exit code 0. So wait until you see the content, or wait a fixed time that is long enough.
- **At the top**, and the keyboard closed. After a walk, the app stays scrolled where the walk ended. Stop it and open the screen again.
- **One language**, the same on the device and in the app each time.

## Walk each screen

This opens each screen from fresh and writes each walk into a file with the screen's name. It stops at the first walk that could not run, or that broke off.

**Stopping the app loses what it holds only in memory**, such as a filled basket or a half-filled form. Get to such a screen by hand, and walk it without the loop.

On iOS, with a launch argument:

```sh
app=com.example.basket
folder=walks/checkout-ios
mkdir -p $folder
for screen in basket problems orders; do
  xcrun simctl terminate booted $app
  xcrun simctl launch booted $app -screen $screen
  sleep 5
  npx talkover walk --bundle-id $app --pictures $folder/$screen --out $folder/$screen.jsonl || break
done
```

More than one simulator booted? Write its UDID in place of `booted`, and add `--udid` with it to the walk. With a link, write `xcrun simctl openurl booted basket://$screen` in place of the line with `launch`.

On Android, with a link, and with `--silent`, which leaves the voice out and gives the same text. `adb devices` shows the serial of your emulator:

```sh
device=emulator-5554
app=com.example.basket
folder=walks/checkout-android
mkdir -p $folder
for screen in basket problems orders; do
  adb -s $device shell am force-stop $app
  adb -s $device shell am start -W -a android.intent.action.VIEW -d basket://$screen $app
  sleep 5
  npx talkover walk --udid $device --bundle-id $app --silent --pictures $folder/$screen --out $folder/$screen.jsonl || break
done
```

Three screens took about 100 seconds on each. The walks print no words here, because they go into the files. On iOS VoiceOver speaks aloud: mute the Mac if you like, the text is the same. The first walk builds a small helper; on Android that is an app, which [stays on the device](/talkover/android/#what-it-changes-on-the-device-and-puts-back), switched off.

`5` is enough for a small app without a server. Take a longer time for yours when it loads something. To see that you were on the right screen, look at `before.png` in the folder with the screen's name.

## Read it

These commands use the `folder` of the loop. First, how each walk ended:

```sh
jq -r 'select(.type == "end") | "\(input_filename): \(.reason)"' $folder/*.jsonl
```

`stayed` is mostly the end of the screen. `repeat` can come too early, on iOS: the orders screen has eight buttons with the same words, and [that walk](/talkover/transcripts/#a-walk-that-ended-early) ended after three. `--max-repeats 10` lets it go on.

Then the words of one walk, one line for each stop:

```sh
jq -r 'select(.type == "step") | "\(.index). \(.utterance // "(no speech)")"' $folder/basket.jsonl
```

Look for five things. The lines are from walks of the small app, and most are in the [recorded ones](/talkover/transcripts/):

| Look for | VoiceOver said | TalkBack said | What it can mean |
|---|---|---|---|
| No name | nothing | `Unlabelled. Image` | An image without a label |
| | `Button`, after the icon's own character | `Button. Double-tap to activate`, after the icon's own character | A button with only an icon, without a label |
| A name without a role | `Add to basket` | `Add to basket. Double-tap to activate` | A button that is not called a button |
| A code name | `btn_pay Button` | `btn_pay. Button. Double-tap to activate` | A label that was meant for a test |
| An odd order | `Remove milk Button`, and then `Milk` | `Milk`, and then `Remove milk. Button. Double-tap to activate` | On iOS you hear the button before you hear what it is about |
| The same words twice | `Gift wrap`, and then `Gift wrap Switch button off Double tap to toggle setting.` | `Gift wrap`, and then `OFF. Gift wrap. Switch. Double-tap to toggle` | A text and its control are two stops, where one would do |

The icon's own character is often invisible in a terminal: `3. . Button` is such a button. On iOS, the picture of a silent stop can still show the words of the stop before, so go by the line.

The two screen readers can go through one screen in another order, as with the milk, so walk both.

## Keep it and compare

Keep one folder for each journey on each platform. The lines hold the texts of your app, and the pictures its screens: leave them out of a public repo when they show real data.

After a change, build and install the app, run the loop again with another `folder`, such as `folder=walks/checkout-ios-new`, and compare screen by screen:

```sh
for screen in basket problems orders; do
  echo "$screen"
  npx talkover diff walks/checkout-ios/$screen.jsonl $folder/$screen.jsonl
done
```

After the button with only an icon got its label, TalkBack's walk of that screen gave this, here over several lines and shortened:

```text
{"type":"changed","schemaVersion":1,
 "before":{"line":4,"type":"step","index":3,"utterance":". Button. Double-tap to activate"},
 "after":{"line":4,"type":"step","index":3,"utterance":"Remove milk. Button. Double-tap to activate"}}
{"type":"different","schemaVersion":1,"added":0,"removed":0,"changed":1,"unchanged":6}
```

In the first text, the icon's own character comes before the dot; it is left out here. When nothing changed, there is one line with `"type":"same"`. Exit code 0 means that the two are the same, and 1 that they are different. The pictures are not compared.

Some words change by themselves: the time, a date, a count such as "3 items", the name of a customer. They come up as `changed` each time. Use a test account with fixed data, and read past the ones that are left. On iOS, a stop with the same words can come up as `changed` too, after a scroll, because the line also says whether the ring moved: `--words` leaves that out. `diff` does not compare how the walks ended, so look at both last lines.

In GitHub Actions, for iOS, TalkOver [walks and compares in one step](/talkover/recipes/ci/).

## What a walk does not tell

- **What is said after a tap:** an error message, a new screen, "added to basket". Open that state yourself, and walk it as a screen of its own. Where the screen reader lands after the tap is not in it.
- **The rotor, and gestures** such as a swipe up or down on an element, or the actions of a row.
- **What nobody opened:** a menu, a sheet, the next tab.
- **Whether it is good.** TalkOver reports the words and does not judge.

So at the end, turn the screen reader on and do the journey once yourself, with your eyes closed: from the first screen to the confirmation, with a mistake in the form on the way. Someone who uses a screen reader every day hears more than we do, so ask them when you can.

## Add a link to a React Native app

With Expo, add a `scheme` to `app.json` and build the app again. When there is an `ios` or `android` folder already, run `npx expo prebuild` before the build, or add the scheme in those folders yourself if you keep them by hand:

```json
{ "expo": { "scheme": "basket" } }
```

With Expo Router, [every screen then has a link](https://docs.expo.dev/router/introduction/), says Expo, and with React Navigation you [turn links on](https://reactnavigation.org/docs/deep-linking/). Neither was tried here. In [the small app](https://github.com/jeltehomminga/talkover/blob/main/examples/react-native/App.js), which has no router, this was enough:

```jsx
import { useEffect, useState } from 'react';
import { Linking, Settings } from 'react-native';

// Basket, Problems and Orders are the components of the screens.
const screens = { basket: Basket, problems: Problems, orders: Orders };
const nameIn = (url) => url.split('://')[1];

export default function App() {
  // Settings.get reads the launch argument -screen, on iOS only.
  const [screen, setScreen] = useState(Settings.get('screen') ?? 'basket');
  useEffect(() => {
    // The link that started the app, and then each one that comes while it runs.
    Linking.getInitialURL().then((url) => url && setScreen(nameIn(url)));
    const listener = Linking.addEventListener('url', ({ url }) => setScreen(nameIn(url)));
    return () => listener.remove();
  }, []);
  const Screen = screens[screen] ?? Basket;
  return <Screen />;
}
```

Walk a [Release build](/talkover/recipes/react-native/#start-the-app): in a development build, Expo says that a link [does not open the app from cold](https://docs.expo.dev/develop/development-builds/development-workflows/).
