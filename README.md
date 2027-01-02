<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/logo-dark.svg">
  <img src=".github/assets/logo-light.svg" alt="" width="96">
</picture>

# TalkOver

TalkOver walks your iOS app, Android app or web page with a real screen reader, VoiceOver in the iOS Simulator or TalkBack on an Android emulator, and writes down what it says at every stop, as a list or as JSON lines.

by [Jelte Homminga](https://stellar-web.dev)

[Docs](https://jeltehomminga.github.io/talkover/) · [Quick start](https://jeltehomminga.github.io/talkover/quick-start/) · [Web pages](https://jeltehomminga.github.io/talkover/web-pages/) · [Android](https://jeltehomminga.github.io/talkover/android/) · [JSON output](https://jeltehomminga.github.io/talkover/json-output/) · [Recipes](#learn-more) · [Changelog](CHANGELOG.md)

[![CI status](https://github.com/jeltehomminga/talkover/actions/workflows/ci.yml/badge.svg)](https://github.com/jeltehomminga/talkover/actions/workflows/ci.yml) [![Latest release](https://img.shields.io/github/v/release/jeltehomminga/talkover)](https://github.com/jeltehomminga/talkover/releases) [![License: Apache 2.0](https://img.shields.io/github/license/jeltehomminga/talkover)](LICENSE)

</div>

It is for people who build or test iOS apps, Android apps or websites and want to know what the screen reader says, and in which order, without walking every screen by hand. A web page is walked in Safari on iOS and in Chrome on Android, not in a desktop browser. Scripts, CI jobs and AI agents can read what TalkOver writes. With a screen reader you swipe from one element to the next, and each element is a stop.

In [a small app with mistakes](examples/react-native/App.js), made with Expo, this is what was said at four stops, and the change in the code that repairs each, in React Native and in HTML:

| The mistake | VoiceOver said | TalkBack said | The repair |
|---|---|---|---|
| An image without a text: nobody hears what it shows | nothing, a silent stop | `Unlabelled. Image` | Add an `alt` that says what it shows |
| A button with only an icon, without a label: nobody hears what it does | `Button` | `Button. Double-tap to activate` | Add `aria-label="Remove milk"`, or in React Native `accessibilityLabel` |
| Something that looks like a button and is not marked as one: it is never called a button | `Add to basket` | `Add to basket. Double-tap to activate` | In React Native, add `role="button"` or `accessibilityRole="button"`. On a web page, make it a `<button>` |
| A button with a code name as its label | `btn_pay Button` | `btn_pay. Button. Double-tap to activate` | Take the code name out of the label, in React Native into `testID`: then the text on the button is read |

The same basket is [a web page](examples/web/problems.html) too, with the same four mistakes. There VoiceOver says `Image` at the picture, and TalkBack goes past it without a word; the other three are as in the table. In the app, the icon is a character of an icon font. Both lists show it before `Button`, which the table leaves out, and VoiceOver's voice calls it "Unspeakable English text". All walks, of the app and of the page, with both screen readers: [Transcripts](https://jeltehomminga.github.io/talkover/transcripts/). TalkOver reports the words and does not judge: the repairs are our advice.

## Quick start

You need [Node 24 or later, and Xcode or the Android SDK](#what-it-needs), and an iPhone simulator or an Android emulator that runs. [How do I start one?](https://jeltehomminga.github.io/talkover/quick-start/#start-a-simulator-or-an-emulator) **The screen reader speaks aloud.** Mute the Mac if you do not want that: the list is the same.

Your app, open there on the screen that you want to hear:

```sh
npx talkover walk
```

A web page, with your own address in place of this one:

```sh
npx talkover walk https://example.com
```

It opens in Safari on iOS, or in Chrome on Android. A page on your own Mac works too: `npx talkover walk localhost:3000`. On Android there are two things to know, both on [Web pages](https://jeltehomminga.github.io/talkover/web-pages/#a-page-on-your-own-mac): a page that gets its data from a second port needs one command more, and on a new emulator the first walk stops at Chrome's first screen, where you tap "Stay signed out" and walk again.

In the terminal you read what the screen reader says, such as `1. Basket Heading` in an app and `1. Basket Heading level 1 main, Landmark` on a page.

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset=".github/assets/walk-web-still.png">
    <img src=".github/assets/walk-web.gif" width="320" alt="On iOS: VoiceOver's ring on a web page in Safari, going from one element to the next. The caption bar at the bottom shows what VoiceOver says there, such as This week, Heading level 2.">
  </picture>
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset=".github/assets/walk-android-still.png">
    <img src=".github/assets/walk-android.gif" width="320" alt="On Android: TalkBack's green frame in the basket app with mistakes, going from one element to the next. The bar at the bottom shows what TalkBack says there, such as Unlabelled. Image, for the picture of a milk carton.">
  </picture>
</p>

Left: VoiceOver on a web page, in Safari on iOS. Right: TalkBack in the small app from the table above, on Android. The words at the bottom come with `--captions`; on iOS the letters are smaller than here.

Nothing of your own yet? [Walk the Settings app](https://jeltehomminga.github.io/talkover/quick-start/#walk-settings).

TalkOver walks what is open. With a page open in Safari or Chrome, `npx talkover walk` walks that page. A screen of an app with a link needs no tapping: `npx talkover walk --open 'basket://orders'`, with a link of your own app, opens it first, on iOS and on Android. The first time, iOS asks "Open in …?": tap Open, and walk again.

TalkOver finds the simulator or the emulator by itself. When a simulator and an emulator both run, it walks the simulator. To walk the emulator, shut the simulator down, or [name the emulator](https://jeltehomminga.github.io/talkover/android/#when-more-is-running): `npx talkover walk --udid emulator-5554`. More than one simulator? [Say which one](https://jeltehomminga.github.io/talkover/quick-start/#more-than-one-simulator). The first walk also builds a small helper, in up to 10 seconds; on Android that is an app, which stays on the emulator, switched off. On a new simulator VoiceOver can take minutes to load, once.

Or install with [Homebrew](https://brew.sh), and leave out `npx`:

```sh
brew trust --formula jeltehomminga/tap/talkover
brew install jeltehomminga/tap/talkover
```

`brew trust` is there because TalkOver is not in Homebrew's own list. It trusts only this one formula.

When something does not work, run `npx talkover doctor` first, or for Android `npx talkover doctor --android`. It says what to fix, and changes nothing, except that on Android it puts back what a broken-off walk left.

Issues and pull requests are welcome.

Other ways to install, and every command, such as Apple's accessibility audit for iOS: [Quick start page](https://jeltehomminga.github.io/talkover/quick-start/).

## What it needs

- **A Mac**, with a simulator or an emulator, and there your app, or Safari or Chrome for a web page. It does not run on an iPhone, and no Android phone was tried.
- **For iOS:** Xcode 27.2 or 27.3, and a simulator with iOS 27.2 or 27.3. TalkOver refuses older versions; newer ones were not tried.
- **For Android:** the Android SDK, a JDK 17 or later, and an emulator with Google's TalkBack and, for web pages, Chrome: images with Google Play have both. No Xcode. Only Android 17 was tried. [More on Android](https://jeltehomminga.github.io/talkover/android/).
- **Node 24 or later**, for `npx` and the JavaScript API, or Bun: `bunx talkover walk`. Homebrew needs no Node.
- **Nothing in your app or page:** no source code, no library, no change. Web pages were tried in [Safari 27.2 and 27.3, and Chrome 149](https://jeltehomminga.github.io/talkover/web-pages/#what-was-tried). Apps were tried on both with the Settings app, React Native with Expo, and [Flutter](https://jeltehomminga.github.io/talkover/recipes/flutter/#what-is-different-on-flutter), of which only one screen on Android. An app in SwiftUI, UIKit, Jetpack Compose or Android's own views was [not tried yet](https://jeltehomminga.github.io/talkover/faq/#which-frameworks-does-it-work-with).

`--captions` shows the words on the screen of the device, also in the pictures of `--pictures`. On Android, `--silent` leaves the voice out. A walk can miss elements without saying so: compare the list with the screen. On a web page, many people who use a screen reader go by headings and links, and a walk only goes from one element to the next. On Android it can also leave out words, such as "4 of 28" in a list. More: [Limits](https://jeltehomminga.github.io/talkover/limits/).

## What you get

In a terminal, or with `--text`, the words of every stop. Into a file or a pipe, one JSON line per stop, between a `start` and an `end` line, and with `--pictures` a screenshot of each stop. Stop 5 of the basket as a web page, in Safari, here over several lines:

```json
{
  "type": "step",
  "schemaVersion": 1,
  "index": 5,
  "utterance": "btn_pay Button",
  "possiblyTruncated": false,
  "moved": true,
  "ring": {
    "x": 16, "y": 408,
    "width": 145, "height": 48
  },
  "seconds": 0.51,
  "picture": "005.png"
}
```

Lines of an app, and lines on Android, have the same fields. Android adds `texts` when TalkBack said more than one text. Every line and field: [JSON output](https://jeltehomminga.github.io/talkover/json-output/), and the [JSON Schema](schema/walk.schema.json).

## Use it from JavaScript

`npm install --save-dev talkover` gives a test `walk()` and `walkAll()`, for the app that is open or for a web page:

```js
import { walkAll } from 'talkover';

const app = await walkAll({ maxSteps: 12 });
const page = await walkAll({ url: 'localhost:3000' });
console.log(app.map((stop) => stop.utterance), page.map((stop) => stop.utterance));
```

`require('talkover')` works too, so a React Native or Expo app's own Jest setup loads it with no flag. `walk()` yields each stop as it comes. An `AbortSignal` or a `break` stops the walk, and VoiceOver is off, or TalkBack as it was, before the loop ends: [JavaScript API](https://jeltehomminga.github.io/talkover/javascript-api/).

## Use it in CI

`talkover diff` compares the stops of two walks, of an app or of a web page, and needs no simulator or emulator. It exits 1 when a stop was added, removed or changed. In GitHub Actions, `uses: jeltehomminga/talkover@v0.16.0` walks an iOS app and compares in one step, with a summary on the job's page; it does not take the address of a web page. GitHub's Apple silicon Macs cannot run an Android emulator, so for Android, walk and compare on your own Mac: [CI recipe](https://jeltehomminga.github.io/talkover/recipes/ci/).

## Hear it

VoiceOver's own voice at all 13 stops of the walk of Settings, with sound. GitHub's player starts muted: turn the sound on in the player, or [listen on the docs site](https://jeltehomminga.github.io/talkover/#what-voiceover-said-in-settings).

https://github.com/user-attachments/assets/d6078716-c0cc-439b-8330-ada0ed686fbb

<details>
<summary><b>What VoiceOver said at the 13 stops</b></summary>

1. Settings Heading
2. Apple Account , Sign in to access your iCloud data, the App Stor
3. General Button
4. Accessibility Button
5. Action Button Button
6. Appearance Button
7. Camera Button
8. Home Screen & App Library Button
9. Search Button
10. Siri Button
11. StandBy Button
12. Screen Time Button
13. Passcode Button

This walk is of an early version, 0.6.0. The text of stop 2 ends inside a word there: it was cut at 64 characters, and its line says `"possiblyTruncated":true`. Since 0.16.0, TalkOver has the whole text. In the recording, stop 2 is heard in full: "Apple Account, Sign in to access your iCloud data, the App Store, Apple services, and more". The command and the JSON lines are in [the Settings example](examples/settings/transcript.md).

</details>

## Use it with an AI agent

The Agent Skill, [`skills/talkover/SKILL.md`](skills/talkover/SKILL.md), tells an agent when TalkOver fits, how to walk and how to read what was said. In Claude Code, install it as a plugin:

```
/plugin marketplace add jeltehomminga/talkover
/plugin install talkover@talkover
```

Other agents that read Agent Skills can use the folder `skills/talkover/`. The [AI agent recipe](https://jeltehomminga.github.io/talkover/recipes/ai-agent/) has instructions to paste into an agent's instructions file.

## Learn more

- [Quick start](https://jeltehomminga.github.io/talkover/quick-start/): every way to install, the commands, and what to read in the output
- [Web pages](https://jeltehomminga.github.io/talkover/web-pages/): the first walk in Safari and in Chrome, a page on your own Mac, which HTML gives which words, and what was tried
- [How it works](https://jeltehomminga.github.io/talkover/how-it-works/): the walk, how TalkOver knows where the screen reader is, the lock
- [Android](https://jeltehomminga.github.io/talkover/android/): what a walk changes on the device and puts back, and what can go wrong
- [JSON output](https://jeltehomminga.github.io/talkover/json-output/): every line and field
- [JavaScript API](https://jeltehomminga.github.io/talkover/javascript-api/): `walk()` and `walkAll()` in a test
- Recipes: [a customer journey](https://jeltehomminga.github.io/talkover/recipes/customer-journey/), screen by screen, each opened by its link, [a web page](https://jeltehomminga.github.io/talkover/recipes/web-page/), from the HTML to the words, [React Native](https://jeltehomminga.github.io/talkover/recipes/react-native/), [Flutter](https://jeltehomminga.github.io/talkover/recipes/flutter/), [SwiftUI](https://jeltehomminga.github.io/talkover/recipes/swiftui/) and [UIKit](https://jeltehomminga.github.io/talkover/recipes/uikit/) for iOS, [an AI agent](https://jeltehomminga.github.io/talkover/recipes/ai-agent/), [CI](https://jeltehomminga.github.io/talkover/recipes/ci/)
- [EN 301 549](https://jeltehomminga.github.io/talkover/en-301-549/): what a transcript is evidence for
- [Limits](https://jeltehomminga.github.io/talkover/limits/), [FAQ](https://jeltehomminga.github.io/talkover/faq/) and [the accessibility of the site](https://jeltehomminga.github.io/talkover/accessibility/)

## Related tools

Each of these goes its own way with screen readers in tests. Thanks to the people who make them. How they compare: [Related tools](https://jeltehomminga.github.io/talkover/related-tools/).

- [VOFocus](https://github.com/marybm-dev/vofocus) also drives real VoiceOver through Apple's `XCUIVoiceOverService`, on a Simulator or a device, from a CLI or an MCP server, with a scenario or without one.
- [aloud](https://github.com/IRS-Public/aloud) collects accessibility evidence for Android, iOS and, as an experiment, the web, with real TalkBack on Android and, as an option, real VoiceOver on iOS.
- [Guidepup](https://www.guidepup.dev/) drives NVDA, Orca and VoiceOver with one API, from Jest, Playwright or a plain script.
- [mobilecli](https://github.com/mobile-next/mobilecli) runs iOS and Android devices, simulators and emulators from the command line, and can move VoiceOver one element on and print what it says.

## Made by

TalkOver is made by Jelte Homminga, a frontend and React Native engineer who works on accessibility (WCAG 2.2), from app code down to React Native itself. Among the fixes merged in React Native: `role="slider"` is adjustable for VoiceOver on iOS ([react/react-native#59463](https://github.com/react/react-native/pull/59463)).

[stellar-web.dev](https://stellar-web.dev) · [LinkedIn](https://www.linkedin.com/in/jeltehomminga)

## Contributing

[CONTRIBUTING.md](CONTRIBUTING.md) says how to build, test and sign off your commits, and everyone here follows the [code of conduct](CODE_OF_CONDUCT.md). Report a security problem privately, as [SECURITY.md](SECURITY.md) says, and not in an issue.

Who looks after TalkOver: [MAINTAINERS.md](MAINTAINERS.md). What comes next: [ROADMAP.md](ROADMAP.md). For AI agents that change TalkOver: [AGENTS.md](AGENTS.md).

## License

Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
