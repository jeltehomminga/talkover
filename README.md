<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/logo-dark.svg">
  <img src=".github/assets/logo-light.svg" alt="" width="96">
</picture>

# TalkOver

TalkOver walks an iOS app in the Simulator with real VoiceOver and writes down what VoiceOver says at every stop, as JSON lines.

by [Jelte Homminga](https://stellar-web.dev)

[Docs](https://jeltehomminga.github.io/talkover/) · [Quick start](https://jeltehomminga.github.io/talkover/quick-start/) · [JSON output](https://jeltehomminga.github.io/talkover/json-output/) · [Recipes](#learn-more) · [Changelog](CHANGELOG.md)

[![CI status](https://github.com/jeltehomminga/talkover/actions/workflows/ci.yml/badge.svg)](https://github.com/jeltehomminga/talkover/actions/workflows/ci.yml) [![Latest release](https://img.shields.io/github/v/release/jeltehomminga/talkover)](https://github.com/jeltehomminga/talkover/releases) [![License: Apache 2.0](https://img.shields.io/github/license/jeltehomminga/talkover)](LICENSE)

</div>

It is for iOS developers and testers who want to know what VoiceOver says in their app, and in which order, without walking it by hand. Scripts, CI jobs and AI agents can read what it writes. With VoiceOver you swipe from one element to the next, and each element is a stop. Early: when no simulator is booted, `npx talkover walk` walks [an Android emulator](https://jeltehomminga.github.io/talkover/android/), with real TalkBack.

In [a small Expo app with mistakes](examples/react-native/App.js), this is what VoiceOver said at four stops, and the change in the code that repairs each:

- An `Image` with `accessible` but no label: VoiceOver says **nothing**. Add an `alt` that says what it shows.
- A button with only an icon, without a label: **`Button`**, but no name. Add `accessibilityLabel="Remove milk"`.
- A `Pressable` without a role: **`Add to basket`**, but not that it is a button. Add `accessibilityRole="button"`.
- A button with a code name as its label: **`btn_pay Button`**. Move that name to `testID`: without the label, VoiceOver reads the text on the button.

[The whole walk](https://jeltehomminga.github.io/talkover/transcripts/#the-same-screen-with-mistakes). TalkOver reports the words and does not judge: the repairs are our advice.

## Quick start

Walk Apple's Settings app on a booted iPhone simulator, without installing anything first:

```sh
xcrun simctl launch booted com.apple.Preferences
npx talkover walk
```

That walk, as the simulator shows it:

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset=".github/assets/walk-still.png">
    <img src=".github/assets/walk.gif" width="320" alt="VoiceOver's ring on a row of Apple's Settings app. The caption bar at the bottom shows what VoiceOver says there, such as Accessibility, Button.">
  </picture>
</p>

In the terminal you read what VoiceOver says: `1. Settings Heading`, `2. Apple Account …`, `3. General Button`.

TalkOver walks the app that is open, so for your own app, open that and leave out the first line. It finds the booted simulator by itself. Is more than one booted? Then [say which one](https://jeltehomminga.github.io/talkover/quick-start/#more-than-one-simulator). The first walk builds TalkOver's runner, in 5 to 10 seconds.

Or install with [Homebrew](https://brew.sh), and leave out `npx`:

```sh
brew trust --formula jeltehomminga/tap/talkover
brew install jeltehomminga/tap/talkover
```

`brew trust` is there because TalkOver is not in Homebrew's own list. It trusts only this one formula.

When something does not work, run `npx talkover doctor` first. It says what to fix, and changes nothing, except that on Android it puts back what a broken-off walk left.

Issues and pull requests are welcome. Answers come from 4 January 2027 on.

Other ways to install, and every command, such as one for Apple's accessibility audit: [Quick start page](https://jeltehomminga.github.io/talkover/quick-start/).

## What it needs

- **A Mac with Xcode 27.2 or 27.3, and a simulator with iOS 27.2**, not a device. TalkOver refuses older versions; newer ones were not tried.
- **For Android, no Xcode**, but the Android SDK, a JDK 17 or later, and an emulator with TalkBack. Tried on Android 17 only: [Android](https://jeltehomminga.github.io/talkover/android/).
- **Node 24 or later**, for `npx` and the JavaScript API. Homebrew needs no Node.
- **Nothing in your app:** no source code, no library, no change. Tried on Apple's Settings, on React Native with Expo and on [Flutter](https://jeltehomminga.github.io/talkover/recipes/flutter/#what-is-different-on-flutter); [others not yet](https://jeltehomminga.github.io/talkover/faq/#which-frameworks-does-it-work-with).

It plays aloud. You can mute the Mac: the walk gives the same text. A walk can miss elements, and says so only where it knows. More: [Limits](https://jeltehomminga.github.io/talkover/limits/).

## What you get

In a terminal, the words of every stop. Into a file or a pipe, one JSON line per stop, between a `start` and an `end` line, and with `--pictures` a screenshot of each stop. Stop 4 of the walk above, here over several lines:

```json
{
  "type": "step",
  "schemaVersion": 1,
  "index": 4,
  "utterance": "Accessibility Button",
  "possiblyTruncated": false,
  "moved": true,
  "ring": {
    "x": 16, "y": 345.33,
    "width": 370, "height": 52
  },
  "seconds": 0.51,
  "picture": "004.png"
}
```

Every line and field: [JSON output](https://jeltehomminga.github.io/talkover/json-output/), and the [JSON Schema](schema/walk.schema.json).

## Read real transcripts

Four walks to read before you run one: Apple's Settings, a React Native screen, the same with mistakes, and one that ended early. [Transcripts](https://jeltehomminga.github.io/talkover/transcripts/)

## Use it from JavaScript

`npm install --save-dev talkover` gives a test `walk()` and `walkAll()`:

```js
import { walkAll } from 'talkover';

const stops = await walkAll({ maxSteps: 12 });
console.log(stops.map((stop) => stop.utterance));
```

`require('talkover')` works too, so a React Native or Expo app's own Jest setup loads it with no flag. `walk()` yields each stop as it comes. An `AbortSignal` or a `break` stops the walk, and TalkOver turns VoiceOver off before the loop ends: [JavaScript API](https://jeltehomminga.github.io/talkover/javascript-api/).

## Use it in CI

`talkover diff` compares the stops of two walks and needs no simulator. It exits 1 when a stop was added, removed or changed. In GitHub Actions, `uses: jeltehomminga/talkover@v0.13.0` walks and compares in one step, with a summary on the job's page: [CI recipe](https://jeltehomminga.github.io/talkover/recipes/ci/).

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

The text of stop 2 ends inside a word. It is 64 characters long, where the text that TalkOver gets is sometimes cut, and its line says `"possiblyTruncated":true`. In the recording, stop 2 is heard in full: "Apple Account, Sign in to access your iCloud data, the App Store, Apple services, and more". The command and the JSON lines are in [the Settings example](examples/settings/transcript.md).

</details>

## Use it with an AI agent

The Agent Skill, [`skills/talkover/SKILL.md`](skills/talkover/SKILL.md), tells an agent when TalkOver fits, how to walk and how to read the lines. In Claude Code, install it as a plugin:

```
/plugin marketplace add jeltehomminga/talkover
/plugin install talkover@talkover
```

Other agents that read Agent Skills can use the folder `skills/talkover/`. The [AI agent recipe](https://jeltehomminga.github.io/talkover/recipes/ai-agent/) has instructions to paste into an agent's instructions file.

## Learn more

- [Quick start](https://jeltehomminga.github.io/talkover/quick-start/): every way to install, the commands, and what to read in the output
- [How it works](https://jeltehomminga.github.io/talkover/how-it-works/): the walk, VoiceOver's ring, the lock
- [JSON output](https://jeltehomminga.github.io/talkover/json-output/): every line and field
- [JavaScript API](https://jeltehomminga.github.io/talkover/javascript-api/): `walk()` and `walkAll()` in a test
- Recipes: [React Native](https://jeltehomminga.github.io/talkover/recipes/react-native/), [Flutter](https://jeltehomminga.github.io/talkover/recipes/flutter/), [SwiftUI](https://jeltehomminga.github.io/talkover/recipes/swiftui/), [UIKit](https://jeltehomminga.github.io/talkover/recipes/uikit/), [an AI agent](https://jeltehomminga.github.io/talkover/recipes/ai-agent/), [CI](https://jeltehomminga.github.io/talkover/recipes/ci/)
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
