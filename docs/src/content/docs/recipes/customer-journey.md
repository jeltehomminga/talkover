---
title: A customer journey
description: Get to each screen of a flow in your app, or each page of your site, walk it with VoiceOver on iOS or TalkBack on Android, keep the walks, and see later what changed.
---

A checkout or a sign-up runs over several screens. TalkOver walks one screen at a time, and taps nothing. When a screen has a link, `--open` opens it first. So for a journey, you walk each screen, and keep the walk. This page shows how, on iOS and on Android.

**A journey on a website is shorter:** each page has an address. Read [before you walk](#before-you-walk), then [several web pages](#several-web-pages), and go on at [Read it](#read-it).

Tried on 25 and 26 December 2026 with a [small Expo app of three screens](https://github.com/jeltehomminga/talkover/blob/main/examples/react-native/App.js), on an iPhone 18 Pro simulator with iOS 27.2 and on an emulator with Android 17. It opens a screen by a link, and on iOS also by a launch argument; [how to build it](https://github.com/jeltehomminga/talkover/blob/main/examples/react-native/transcript.md#the-app). For the taps we added a button to its orders, which the app in the repo does not have. The name of the app is `com.example.basket` and its links begin with `basket://`: put your own in their place.

You need what the [quick start](/talkover/quick-start/) needs, and for Android [a few things more](/talkover/android/#what-you-need). `jq`, which reads the lines, comes with macOS. The walk turns the screen reader on and off by itself.

## Pick the screens

Take the few screens that someone cannot do without, such as the basket, the address, the payment and the confirmation. A screen that has two looks, such as a form with and without an error, counts as two.

## Get to a screen

| Way | iOS | Android |
|---|---|---|
| **A link** | **The best way**, after one question | **The best way** |
| **A launch argument** | Works without the question, when the app reads one | Needs native code in React Native |
| **A tool that taps** | Works, when it has ended before the walk | Works, when it has ended before the walk |
| **By hand** | Always works | Always works |

### With a link

The same on iOS and on Android:

```sh
npx talkover walk --open 'basket://orders'
```

TalkOver opens the link, then waits until its app is in front and the screen stands still, at most about 10 seconds, and walks. On Android, a slow start of the app can come before that. When the screen does not stand still in that time, stderr says so and the walk goes on. It cannot know [whether everything has loaded](#before-you-walk). It does not stop the app first, because that loses what the app holds in memory.

Keep the single quotes: your shell then leaves a `?` or `&` in the link alone. When no app opens the link, there is no walk: exit code 2, and stderr has what the system said, without what can be secret in the link. An `https` link that the browser opens is walked as [a web page](/talkover/web-pages/). With `--bundle-id`, only your own app counts: when another app opens the link, or yours does not take it, there is no walk, and the exit code is 2. On Android you need it when several apps take the link, because Android then asks which one.

**On iOS, the first link of an app asks "Open in “Basket”?".** The walk then does not start: it ends with exit code 2 and without lines. Tap **Open** on the simulator and walk again. The simulator remembers it for that app, also after you install the app again. TalkOver never answers for you.

**When stderr says that iOS did not open the link within 10 seconds, or that its log did not say so,** look at the simulator. TalkOver reads iOS's log, which [can change with a new iOS](/talkover/limits/#where-it-runs). Open the link without a walk, as below, and walk without `--open`.

Where nobody can tap, this line gives the answer beforehand. Apple does not document it. It worked on iOS 27.2, on a simulator whose answer we had taken away:

```sh
xcrun simctl spawn booted defaults write com.apple.launchservices.schemeapproval \
  "com.apple.CoreSimulator.CoreSimulatorBridge-->basket" com.example.basket
```

To open a link without a walk, on iOS:

```sh
xcrun simctl openurl booted 'basket://orders'
```

On Android, where the device has a shell too, so that a link with `?` or `&` needs a second pair of quotes here, `"'basket://pay?id=1&x=2'"`:

```sh
adb shell am start -W -a android.intent.action.VIEW -d basket://orders com.example.basket
```

Keep `-a android.intent.action.VIEW`. Without it, the command opens nothing and says `Activity not started`.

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
- **Loading finished.** A screen that took 12 seconds to load was walked too soon: VoiceOver said `Loading` twice and went on in the middle, past the heading, and TalkBack began with `Loading`. Both walks ended with exit code 0. `--open` does not help here: a screen that says `Loading` stands still too. So open the screen [without a walk](#with-a-link), wait until you see the content, or a fixed time that is long enough, and then walk without `--open`. The same for a web page that a script fills late: open it yourself, wait, and walk without an address.
- **At the top**, and the keyboard closed. After a walk, the app stays scrolled where the walk ended. Stop it and open the screen again.
- **One language**, the same on the device and in the app each time.

## Walk each screen

This opens each screen from fresh and writes each walk into a file with the screen's name. It stops at the first walk that could not run, or that broke off.

**Stopping the app first is the line to think about.** It gives every walk the same start, at the top of the screen. It also loses what the app holds only in memory, such as a filled basket or a half-filled form: leave that line out for such a screen, or get there by hand and walk it without the loop.

On iOS, after you answered the question once:

```sh
app=com.example.basket
folder=walks/checkout-ios
mkdir -p $folder
for screen in basket problems orders; do
  xcrun simctl terminate booted $app
  npx talkover walk --open basket://$screen --bundle-id $app --pictures $folder/$screen --text --out $folder/$screen.jsonl || break
done
```

`terminate` says `found nothing to terminate` when the app was not running, which is fine.

On Android, with `--silent`, which leaves the voice out and gives the same text:

```sh
app=com.example.basket
folder=walks/checkout-android
mkdir -p $folder
for screen in basket problems orders; do
  adb shell am force-stop $app
  npx talkover walk --open basket://$screen --bundle-id $app --silent --pictures $folder/$screen --text --out $folder/$screen.jsonl || break
done
```

**More than one running, or a simulator and an emulator?** Name yours before the loop: `export TALKOVER_UDID=emulator-5554`, with the serial that `adb devices` shows, or with the UDID of a simulator. Every `talkover` command in that terminal then uses it; `--udid` still wins. Give it to the other line too: `xcrun simctl terminate $TALKOVER_UDID $app`, or `adb -s $TALKOVER_UDID shell am force-stop $app`. When your shell does not find `adb`, it is in `~/Library/Android/sdk/platform-tools`: put that folder on your PATH first, because the loop goes on without it.

`--text` prints the words of each stop while it walks, and `--out` keeps the JSON lines in the file. On iOS VoiceOver speaks aloud: mute the Mac if you like, the text is the same. The first walk builds a small helper; on Android that is an app, which [stays on the device](/talkover/android/#what-it-changes-on-the-device-and-puts-back), switched off.

To see that you were on the right screen, look at `before.png` in the folder with the screen's name. A screen that loads something needs a wait: put the line that [opens the link without a walk](#with-a-link) and a `sleep` before the walk, and leave `--open` out.

## Several web pages

A page needs no link of its own, and you do not stop anything yourself. With the addresses of your site, on iOS or on Android:

```sh
site=localhost:3000
folder=walks/checkout-ios
mkdir -p $folder
for page in basket address payment; do
  npx talkover walk $site/$page --pictures $folder/$page --text --out $folder/$page.jsonl || break
done
```

The loop stops at a page that did not load, or that was not walked to its end. For Android, take another `folder`, and add `--silent` to leave the voice out. The address is in no line, so the name of the file says which page it was.

Each walk loads its page anew, and on iOS Safari is stopped before that. In a small shop of our own, the next walks went like this, in Safari and in Chrome:

- **Still there:** a login, in a cookie with an end date and in one for this session only, and a basket in `localStorage`.
- **Gone:** what the page kept for one tab, in `sessionStorage`, and what was typed into a field.

So fill the basket and log in by hand, once, and then walk. For what is gone, such as a form with an error in it, open that state by hand and walk [the page that is open](/talkover/web-pages/#the-first-walk), without an address. When the next page depends on what was typed on the one before, go there by hand too.

## Read it

These commands use the `folder` of the loop. First, how each walk ended:

```sh
jq -r 'select(.type == "end") | "\(input_filename): \(.reason)"' $folder/*.jsonl
```

`stayed` is mostly the end of the screen, and a web page ends with `page-end`. `repeat` can come too early, on iOS: the orders screen has eight buttons with the same words, and [a walk with an earlier version](/talkover/transcripts/#a-walk-that-ended-early) ended after three. `--max-repeats 10` lets it go on.

`--text` has shown the words of each stop. To read a walk again later, one line for each stop:

```sh
jq -a 'select(.type == "step") | "\(.index). \(.utterance // if .nameNotHeard then "(name not heard: walk again)" else "(no speech)" end)"' $folder/basket.jsonl
```

Look for five things. The lines are from walks of the small app, and most are in the [recorded ones](/talkover/transcripts/):

| Look for | VoiceOver said | TalkBack said | What it can mean |
|---|---|---|---|
| No name | nothing | `Unlabelled. Image` | An image without a label |
| No name | `Button`, after the icon's own character | `Button. Double-tap to activate`, after the icon's own character | A button with only an icon, without a label |
| A name without a role | `Add to basket` | `Add to basket. Double-tap to activate` | A button that is not called a button |
| A code name | `btn_pay Button` | `btn_pay. Button. Double-tap to activate` | A label that was meant for a test |
| An odd order | `Remove milk Button`, and then `Milk` | `Milk`, and then `Remove milk. Button. Double-tap to activate` | On iOS you hear the button before you hear what it is about |
| The same words twice | `Gift wrap`, and then `Gift wrap Switch button off Double tap to toggle setting.` | `Gift wrap`, and then `OFF. Gift wrap. Switch. Double-tap to toggle` | A text and its control are two stops, where one would do |

An icon's own character is invisible in most terminals, so `--text` writes it out: `3. (icon U+F5F2) Button`, and `jq -a` as `\uf5f2`. On Android, `(name not heard: walk again)` is not a missing label: the app gives a name, and TalkBack did not say it in time. On iOS, the picture of a silent stop can still show the words of the stop before, so go by the line.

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

On Android, write `walks/checkout-android` in both places.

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

- **What is said after a tap:** an error message, a new screen or page, "added to basket". Open that state yourself, and walk it as a screen of its own. Where the screen reader lands after the tap is not in it.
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
