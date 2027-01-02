---
title: Android
description: Walk a screen of an app, or a web page in Chrome, on Android with TalkBack, with the same command and the same JSON lines as on iOS.
---

`talkover walk` walks your app, or a [web page](#walk-a-web-page) in Chrome, on an Android emulator with real TalkBack, as Google ships it. You get what TalkBack said at each element, where it was, and whether it moved, in [the lines of a walk on iOS](/talkover/json-output/). Your app or page stays as it is, and so does TalkBack.

## What you need

- A Mac, with Node 24 or later for `npx`, or TalkOver [installed another way](/talkover/quick-start/#other-ways-to-install). Android needs no Xcode.
- The Android SDK (platform tools, build tools and a platform) and a JDK, version 17 or later. TalkOver looks for the SDK in `~/Library/Android/sdk`, or where `ANDROID_HOME` says. When your shell does not find `adb`, it is in the folder `platform-tools` there. When `doctor` finds no JDK, set `JAVA_HOME` to the folder of one. Android Studio has one inside, in `Contents/jbr/Contents/Home`.
- An emulator that `adb devices` shows, with Android 12 or later and Google's TalkBack. Take an image with Google Play: TalkBack and Chrome are on it. None running yet? [Start one](/talkover/quick-start/#start-a-simulator-or-an-emulator). **We tried Android 17 only**; on an older one, the walk says so and goes on. A phone may work too, but we did not try one. See [what was tried](#what-was-tried).
- The screen on and unlocked, with your app open on the screen that you want to hear, or a link that opens it. For a web page: Chrome, past its first screen.

## Walk the screen

Open your app, or Android's Settings with `adb shell am start -a android.settings.SETTINGS`. Then:

```sh
npx talkover walk
```

When no iOS simulator is booted, TalkOver takes the one emulator that runs, and names it: `No simulator is booted: using the Android emulator emulator-5554.` Is a simulator booted, or more than one emulator? See [when more is running](#when-more-is-running).

When something does not work, `npx talkover doctor` says what is missing and how to put it right. When it talks about Xcode, a simulator is booted, no emulator runs, or `adb` was not found: `npx talkover doctor --android` looks at Android only. With more than one device, add `--udid <serial>`. `npx talkover --help` prints the options and the exit codes; without npm, `talkover help --android` does.

A screen that has a link can be opened first, with `npx talkover walk --open 'basket://orders'`. Android does not ask whether it may, as iOS does. When several apps take the link, Android asks which one: then no walk is made, and `--bundle-id` with the package of your app settles it. When no app takes it, stderr has Android's own words. And some apps do not get a link that has opened them before while they still run; one made with React Native does. stderr then gives the command that stops the app, which loses what it holds in memory. All three end with exit code 2. More: [with a link](/talkover/recipes/customer-journey/#with-a-link).

The options `--max-steps`, `--pause`, `--pictures`, `--text` and `--out` work as on iOS. Without `--open`, `--bundle-id` (the package name) does not open your app or bring it to the front: the walk does not start when another app is there. `audit`, `tree` and `turn` are for iOS only. So is [the GitHub Action](/talkover/recipes/ci/#walk-and-compare-with-github-actions), but [comparing two walks](/talkover/recipes/ci/#walk-on-android-and-compare) works for Android too.

The first walk builds a small helper app in a few seconds and installs it on the device. It stays there, switched off. `adb -s <serial> uninstall dev.talkover.helper` takes it away. On the Mac, npm's `talkover` keeps the build in `~/Library/Caches/talkover/<TalkOver version>/android/`, and `npx talkover cache clear` removes it. Another install keeps it in a folder under `$(getconf DARWIN_USER_CACHE_DIR)talkover`.

You hear TalkBack during the walk, with the voice of the device. The walk does not wait for the voice, so a move cuts it off, as your own swipe would. `--pause 3` gives it three seconds more at each element. At the first element the voice can still be cut off, because the walk swipes back once more there, to be sure that it is the first. `--silent` leaves the voice out. `--captions` shows the words in a black bar on the screen, which is also in the pictures of `--pictures`: at the bottom, or at the top when the element is at the bottom. It shows four lines at most, and covers what is under it. TalkBack does not stop at the bar. The bar goes away when the walk ends. The lines are the same each way.

## Walk a web page

```sh
npx talkover walk https://example.com
```

When a simulator is booted too, this opens Safari there. Name the emulator: add `--udid emulator-5554`.

The page opens in Chrome, in one tab of TalkOver's own, which the next walk uses again; your other tabs stay. The walk waits until the page is there, at most 30 seconds, and goes from the first to the last element of the page. Chrome's toolbar and what Chrome shows over or beside the page are not in it. Put quotes around an address with `?` or `&`. How it ends:

- `page-end`: TalkBack got to the end of the page. Look at `notReached` too: TalkBack can still have gone past an element. Exit code 0.
- `limit`: 500 moves were made, where an app has 200. The page may go on: `--max-steps 1000` goes further. Exit code 0.
- `stayed`: TalkBack did not get to the end of the page. Exit code 1, other than in an app, and stderr says so. Walk again.
- `error`: among others when Chrome showed something over the page, such as an alert or a question for your location. The message has its words: `Something of Chrome is over the page: "example.com says, Are you still there?".` Exit code 1. When it was there before the walk began, no walk is made, and the exit code is 2.

**A page on your own Mac** works as you type it: `npx talkover walk localhost:3000`. The emulator has a `localhost` of its own, so TalkOver brings that port there with `adb reverse`, and takes it away at the end. A port that you have brought there yourself is used and stays; when it goes to another port of your Mac, no walk is made, and stderr has the command that takes it away. Only the port in the address goes along: when your page asks for data at another one, such as `localhost:4000`, run `adb -s <serial> reverse tcp:4000 tcp:4000` first. Android gives no port below 1024 away, so take one from 1024 on: `http://localhost` alone does not work.

**Once, on a new emulator,** Chrome shows a first screen. Its buttons accept Chrome's terms, so TalkOver does not press them. The walk says what to tap, and exits with 2. Chrome can also ask whether it may send notifications. Answer that too, and walk again.

- **`--open 'https://…'`** opens the app that Android chooses for the address. When that is Chrome, the walk is the same as with the address alone.
- **With `--bundle-id` of another browser,** the address opens there, and the walk is that of an app, with the browser's own controls. Only Chrome was tried.
- **`npx talkover walk`, with a page open in Chrome,** walks that page as it is now.
- **Without a page in Chrome,** such as on a new tab or in Chrome's settings, no walk is made: exit code 2. Up to 0.15.1 a walk read Chrome itself there.
- **A page that is not there** ends with exit code 2 and the reason: nothing answers at that port of your Mac, the page did not load within 30 seconds, or Chrome shows its own page for an error, such as "This site can't be reached". A page that your server sends with an error, such as its own page for 404, is walked like any other, and TalkOver cannot tell.

On a web page, `start` has `browser` and `browserVersion`, and not the address, which can hold a token. What the page says by itself, such as a text in a live region, has a line of its own after the stop where it came, and is not in the `utterance` of that stop. What it says before the first stop is in no line:

```json
{"type":"heard","schemaVersion":1,"utterance":"Your order is here in 28 minutes. status"}
```

In an app, such words are still part of the `utterance` of the stop.

## A walk of an app

A walk of a small [React Native basket](https://github.com/jeltehomminga/talkover/blob/main/examples/react-native/App.js), without the lines in the middle, recorded shortly before the release of 0.12.0:

```json
{"type":"start","schemaVersion":1,"runner":"0.11.1","platform":"android","android":"17","talkback":"17.0.0.889642762","bundleId":"com.example.basket"}
{"type":"step","schemaVersion":1,"index":1,"utterance":"Basket. Heading","possiblyTruncated":false,"moved":false,"ring":{"x":16,"y":72,"width":379.43,"height":38.1},"seconds":1.3}
{"type":"step","schemaVersion":1,"index":3,"utterance":"Remove milk. Button. Double-tap to activate","possiblyTruncated":false,"texts":["Remove milk. Button","Double-tap to activate"],"moved":true,"ring":{"x":309.71,"y":126.1,"width":85.71,"height":48},"seconds":1.23}
{"type":"end","schemaVersion":1,"reason":"stayed","steps":9}
```

The same app with mistakes in it, and what TalkBack says at each: [the transcript](/talkover/transcripts/#the-same-screen-with-mistakes-with-talkback).

In a test, [`walk()` and `walkAll()`](/talkover/javascript-api/) find the emulator in the same way:

```js
import { walkAll } from 'talkover';

const stops = await walkAll({ silent: true });
```

When a simulator is booted too, this walk is for iOS, and throws, because `silent` is only for Android. Without `silent`, it would walk the simulator. Name the emulator there: `walkAll({ udid: 'emulator-5554', silent: true })`.

### When more is running

- **A simulator is booted too.** TalkOver then walks iOS, and does not look for an emulator. Shut the simulator down, or name the emulator: `npx talkover walk --udid emulator-5554`.
- **Several emulators.** TalkOver lists them and exits with 2. Name one with `--udid`.
- **A phone.** TalkOver never takes a phone by itself, because a walk turns TalkBack on and changes the speech engine. Name the phone with `--udid`, or add `--android`.

`--udid` takes the serial that `adb devices` shows. In place of it, `TALKOVER_UDID` in the environment can hold the serial, for every command. With one device connected, `--android` does it too, also when `TALKOVER_UDID` has the UDID of a simulator. A serial that does not look like `emulator-5554` has to be connected: otherwise TalkOver takes it for a simulator, unless you add `--android`.

## How it works

1. The helper app is a speech engine. TalkBack hands it every text, whole, and TalkOver writes the text down.
2. The helper is also an accessibility service. Android tells it which element TalkBack goes to, and where that is.
3. A virtual touchscreen, made with Android's shell tool `uinput`, swipes left until TalkBack is at the first element, and then right, one element at a time. Where the device reads from right to left, it is the other way round.
4. After each swipe the helper waits on the device until TalkBack is quiet, so a slow Mac loses no words. When your app gives the element words and TalkBack has said none of its texts yet, the helper waits longer: at most about 15 seconds while TalkBack says nothing, and about 2.5 seconds after its last word when it said something else. A very slow device can still lose words: see below.
5. At the last element TalkBack stands still once, and the next swipe takes it round to the first one. There the walk ends, with the reason `stayed`. It ends in the same way when that swipe goes to a button of the system, such as Back.

On a web page, the helper also looks at what Chrome shows. Every element of the page is inside Chrome's web view, and Chrome's own controls are not. So the walk waits until the web view has elements and no more come, swipes on from the toolbar to the first element of the page, and ends with `page-end` when a swipe leaves the page or goes round to its start. Before it says so, it looks whether the page is still in front and has its elements, and whether Chrome asks something over it: then the walk ends with an error.

Before each swipe, the device checks that TalkBack is still on. When it is not, no swipe is made and the walk ends with an error, because without TalkBack a swipe would scroll your app or press something in it.

## What it changes on the device, and puts back

During a walk, the helper is the speech engine of the whole device, and TalkBack is on. TalkBack asks for permission to send notifications when it comes on, over your app; for the time of the walk that question is kept away.

At the end the speech engine, the list of accessibility services, the switch for them and that permission are as they were. TalkBack that was on stays on, and so does any other accessibility service. The part that does this runs on the device, so it also happens after Ctrl-C and when the Mac's side is killed.

It does not happen when the device goes down in the middle, or when Android stops everything that came through `adb`, as it can when a cable comes out or USB debugging goes off. TalkBack is then still on, and after a restart it has no voice. Run `npx talkover doctor --udid <serial>`, or walk again: that puts the old values back, from a file on the device, `/data/local/tmp/talkover-before`. What you have set by hand in the meantime stays, but TalkBack goes off unless it was on before the walk. When that file is gone too, the speech engine goes back to the device's own choice, and you have to turn TalkBack off yourself. TalkBack may then also never ask for its permission to send notifications: `adb -s <serial> shell pm clear-permission-flags com.google.android.marvin.talkback android.permission.POST_NOTIFICATIONS user-fixed` lets it ask again.

What TalkBack keeps for itself does not go back, such as that it was started before.

## What is different from iOS

- **`utterance` has all texts of a stop**, with `. ` between them. When there is more than one, `texts` has each on its own, such as the element and its hint.
- **`moved` is never `null`**: Android says where TalkBack is, and no picture has to show it. So the walk never ends with `repeat` or `silent`, and there is no `--max-repeats` and no `--max-silent`.
- **`ring` is in dp**, which compares with points on iOS. On a web page it is `null` when the element is not on the screen, because TalkBack does not scroll to each line of a long text, when it is gone already, or when TalkBack came to it late.
- **No text is cut off**, so `possiblyTruncated` is always `false`.
- **The words depend on where TalkBack comes from**, as for a person. It says "In list. 28 items" when it goes into a list, and "Out of list" when it leaves one. Step 1 is mostly said on the way back from the second element, as on iOS, so it can have "Out of list" too.
- **`nameNotHeard`** marks an element whose words TalkBack did not say in time: see [what can go wrong](#what-can-go-wrong).
- **`start` has `platform`, `android` and `talkback`** in place of `xcode` and `ios`.

## What can go wrong

- **A walk can leave out words that people hear, such as "4 of 28".** A walk turns TalkBack on while your app is already open; most people who use TalkBack have it on before that. Some lists give a row its place only when TalkBack is on at the moment the row is drawn. In Android's Settings most rows then lost "4 of 28", and their hint said "Double-tap to activate" in place of "Double-tap to select". The React Native app that we tried said the same words both ways. So a place that is missing is not always a mistake in the app. Before you report one: turn TalkBack on in the settings of the device, open your app again, and walk. TalkBack stays on after that walk. TalkOver does not start your app again by itself, because you put it on the right screen.
- **On a web page, content can come late.** The walk begins when the page has elements and stands still for a second. What a script adds after that can be missing. Then open the page yourself, wait until it is complete, and run `npx talkover walk` without an address.
- **TalkBack can go off during a walk.** The walk then ends with "TalkBack is not on any more, or gave no answer". A program that reads the screen through UiAutomation, such as `uiautomator`, Appium or Maestro, turns it off: stop it first. TalkBack can also have crashed, or the device can be too slow to answer.
- **Something can come over your app**, such as a question for a permission. The walk then ends with an error, because what comes after it was not heard. The same happens when the screen is turned. When your app itself has ended, the error says so: "com.example.basket does not run any more: it crashed or was stopped. Open it again on the right screen, and walk again." TalkOver looks for a process with the package name of your app. An app that gives all of its processes another name can be taken for one that has ended.
- **"Android took a swipe for a touch, so TalkBack lost its place. The device or the Mac was busy: walk again."** A swipe came in too slowly. The walk ends there with an error.
- **A device that is very slow** can come to an element after its time was up. The element still gets its line, with `seconds` 0 and without a picture. Its `utterance` can then be `null` because there was no time to speak. An element that TalkBack came to in time can lack its name too, when TalkBack needs longer than the walk waits. Both can look like an element without a name in your app, and only the second one can have a mark, `nameNotHeard`. So walk again when the device is less busy before you call it a mistake.
- **`"nameNotHeard":true`** is on the line of an element that has words in your app, when TalkBack said nothing there in the time that the walk waits for a name. It is not a mistake in your app by itself: walk again. When it comes back at the same element each time, the app has words there that TalkBack does not say, which can be on purpose. A line without this field can still lack the name: it is not there when TalkBack said something else, such as only "Off", or when it came to the element late.
- **"After step 7 TalkBack also said "Double-tap to toggle", too late for its line. No line has these words."** This is on stderr. The npm library shows it on stderr too, and has it in the message of the error when the walk ends with one. A walk waits longer for the name of an element, and not for a hint: about a second after the last words it goes on, also with `--pause`. The words can be a hint, the name of the element at that step, or something your app itself made TalkBack say between two elements. So when you see this message, do not take a missing hint or name for a mistake in your app: walk again. Words that come still later can be in the line of the next element, or in a `stay` line. On a web page, words that a live region has go into a `heard` line, and not into this message. After the last step of `--max-steps` nothing more is written down, and there is no message. Up to 0.14.0 there was no message, and words that came after the swipe were in the line of the next element.
- **TalkBack can need long to come on**, on a new or busy emulator. A walk waits for it, at most 90 seconds. After that it does not start: there are no lines, the exit code is 1, and stderr says "TalkBack did not come on within 90 seconds." Before that it waits for the TalkOver helper, at most 60 seconds: "The helper did not come on within 60 seconds." A program that reads the screen through UiAutomation can be the cause of both. A walk that is still waiting, or still on its way back to the first element, says so once on stderr, after about 20 seconds: "The walk is still busy". It goes on.
- **"TalkBack left the first element by itself: the device was slow. Walk again."** A move on the way to the first element came in after its time, and took TalkBack round to the last one or to a button of the system. The walk ends there with an error. Before 0.14.0 it went on, and could end with `stayed` and exit code 0, once after 2 of 8 stops.
- **A walk can still go past an element in the middle** and end with `stayed` and exit code 0. `notReached` then names in `between` what it is sure of, between the first and the last stop or beside one of them: an element in the same place at the first stop and at the end, with a label that is once on the screen and that no stop said, and with no stop's ring on any part of it. It names nothing when an element or a stop shows that something moved, or when a stop has no `ring`. So compare the list with the screen all the same.
- **A list whose rows come round again**, or a screen that TalkBack reads in another order than the app built it, can end a walk too early, but only right after a move that did nothing. `notReached` then shows what is below.
- **A screen that never stops talking**, such as one with a clock that is read out, gets at most a few seconds at each element, and up to about 15 when TalkBack does not say the words of the element itself.

TalkOver tells what TalkBack said. Whether that is good is for a person to judge.

## What was tried

An emulator of a Pixel 9 with Android 17 and TalkBack 17.0, in English. The apps were Android's Settings, a React Native app of three screens, one of which scrolls, and one screen of a [Flutter app](/talkover/recipes/flutter/). Most walks were with the screen upright; the first seven elements of Settings also with the screen turned, to each side. The screens of that app were also opened with `--open`, with the app stopped and with it running, and an `https` link opened Chrome. One of the three screens and the first eight elements of Settings were also walked in Arabic, which is read from right to left.

Web pages were walked in Chrome 149: eight small [test pages](https://github.com/jeltehomminga/talkover/tree/main/examples/web), pages that came late, never or with an error, and [the first steps](/talkover/quick-start/) of this site, with 376 stops.

**Not tried:** a web page in another browser or inside an app, and a page with frames; a phone, also not whether `uinput` may be used there from `adb`; TalkBack on a device whose maker ships its own, such as Samsung: the walk looks for Google's, and does not start without it; an older Android or TalkBack; other languages; a tablet, a fold, and a split screen.
