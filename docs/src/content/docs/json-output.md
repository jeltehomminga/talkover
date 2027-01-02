---
title: JSON output
description: Every line TalkOver prints, every field with its type and meaning, and the exit codes.
---

TalkOver prints JSON lines: one JSON object per line, on stdout. In a terminal, two commands print text for a person in their place: `walk` the words of each stop, and `doctor` a list of its checks. Into a file or a pipe, and with the `--out` of `walk`, they print the lines, and nothing else goes to stdout, so you can pipe it straight into `jq` or your own reader. Only `walk --text` prints the words of each stop there too; with `--out`, the lines then go into that file and the words to stdout. When a walk with `--text` broke off, its list says so at the end. Messages for people, and the path of xcodebuild's log, go to stderr.

- Every line has a `type`, and right after it a `schemaVersion`. The keys come in the same order every time: `type`, `schemaVersion`, then the order of the tables below, which leave `schemaVersion` out.
- `schemaVersion` is the number `1`. It goes up when a field is renamed or removed, or changes its type or meaning. A new field can come without it, so skip the keys you do not know.
- A walk [on Android](/talkover/android/) prints the same lines. Where a field means something else there, the tables say so. Where they say VoiceOver and nothing about Android, it goes for TalkBack too.
- Frames and seconds are numbers with at most two decimals. A frame is in points, on Android in dp, from the top left of the screen: `{"x":16,"y":168,"width":370,"height":90.33}`.
- The lines arrive one by one while the command runs, and each one arrives whole.
- Every command writes a `start` line first and an `end` line last. When there is a `start` line and no `end` line, the runner or xcodebuild ended early, and the exit code is 1. `doctor` and `diff` are the exceptions: they start no runner, and write no `start` line. `diff` ends with a `same` or `different` line.

The lines of a walk are also described as a JSON Schema (draft 2020-12), in `schema/walk.schema.json` in the repo. `npm run check:schema` in `docs/` checks the recorded walks in `examples/` against it. The schema allows keys it does not list, so a line with a new field still fits it; `check:schema` holds TalkOver's own lines to the listed fields.

## start

```json
{"type":"start","schemaVersion":1,"runner":"0.16.0","xcode":"27.3","ios":"27.2","bundleId":"com.apple.Preferences"}
```

| Field | Type | Meaning |
|---|---|---|
| `type` | string | `"start"` |
| `runner` | string | The version of the runner |
| `xcode` | string | Only on iOS: the version of Xcode that `run.sh` found. It accepts 27.2 or later |
| `ios` | string | Only on iOS: the version of iOS in the simulator, as the runner reads it |
| `platform` | string | Only on Android: `"android"`. A `start` line without it is from iOS |
| `android` | string | Only on Android: the version of Android |
| `talkback` | string | Only on Android: the version of TalkBack |
| `bundleId` | string | The app, on Android its package name, also when `run.sh` found it without `--bundle-id`. Not on a turn, which needs no app |
| `browser` | string | Only when a web page was walked: `"Safari"`, or `"Chrome"` on Android. The address is in no line, because it can hold a token |
| `browserVersion` | string | Only with `browser`: its version |

## A walk

Some lines of a walk of Apple's Settings app, run with `--max-moves 12 --pictures <folder>`. Steps 3 to 11 are left out here:

```json
{"type":"start","schemaVersion":1,"runner":"0.16.0","xcode":"27.3","ios":"27.2","bundleId":"com.apple.Preferences"}
{"type":"step","schemaVersion":1,"index":1,"utterance":"Settings Heading","possiblyTruncated":false,"moved":false,"ring":{"x":16,"y":119.67,"width":133,"height":40.67},"seconds":2.29,"picture":"001.png"}
{"type":"step","schemaVersion":1,"index":2,"utterance":"Apple Account , Sign in to access your iCloud data, the App Store, Apple services, and more. Button","possiblyTruncated":false,"moved":true,"ring":{"x":16,"y":168,"width":370,"height":90.33},"seconds":0.51,"picture":"002.png"}
{"type":"step","schemaVersion":1,"index":12,"utterance":"Screen Time Button","possiblyTruncated":false,"moved":true,"ring":{"x":16,"y":400,"width":370,"height":52},"seconds":0.51,"picture":"012.png"}
{"type":"step","schemaVersion":1,"index":13,"utterance":"Passcode Button","possiblyTruncated":false,"moved":true,"ring":{"x":16,"y":487,"width":370,"height":52},"seconds":0.51,"picture":"013.png"}
{"type":"end","schemaVersion":1,"reason":"limit","steps":13}
```

### step

One for the first element, then one for every move forward after which VoiceOver was in another place, or nothing could tell where it was.

| Field | Type | Meaning |
|---|---|---|
| `type` | string | `"step"` |
| `index` | number | Counts the `step` lines, from 1 |
| `utterance` | string or null | What VoiceOver said, unchanged. `null` when it said nothing. On Android the texts of TalkBack at this stop, with `. ` between them |
| `possiblyTruncated` | boolean | Only when `utterance` is a string. On Android always `false`. On iOS mostly `false`, because the text comes from [VoiceOver's own log](/talkover/how-it-works/#voiceovers-own-log), which has it whole. When that log has no answer: `true` when the text is exactly 64 UTF-16 units long, where Apple cuts a text off |
| `error` | string | Only when `utterance` is `null`: `"noSpeech"`, Apple's name for silence |
| `nameNotHeard` | boolean | Only on Android, only when `utterance` is `null`, and only as `true`: the element has words in the app's tree, and TalkBack said nothing in the time that the walk waits for a name. Not for an element that TalkBack came to late. [Walk again](/talkover/android/#what-can-go-wrong) before you call it a mistake |
| `texts` | array | Only on Android, and only when TalkBack said more than one text at this stop, such as the element and a hint: each text on its own, in order |
| `repeat` | number | Only when `moved` is `null` and the text is the same as on the line before: 1 the first time, then 2, and so on |
| `moved` | boolean or null | `true`: VoiceOver is in another place. `false`: it is in the same place. `null`: neither the screen nor VoiceOver's own log can tell. On step 1 it is mostly `false`, because step 1 comes from the last move back. On Android never `null` |
| `ring` | object or null | The frame of the element that VoiceOver's ring is around. `null` when there is no ring, when it is not clear which shape is VoiceOver's, when the Caption Panel covers its lower side, on a screen that is not 3 pixels per point or is turned, or when a web page scrolled or changed. Around a text of several lines on a web page, the box around all of them. On Android the frame of the element as Android gives it; on a web page `null` when the element is not on the screen, is gone already, or when TalkBack came to it late |
| `seconds` | number | How long Apple's call took. For information only: nothing is decided with it. On Android from the finger going down until TalkBack was done; `0` when TalkBack came there only after that |
| `picture` | string | Only with `--pictures`: the file with the screenshot after this move, `"001.png"`, `"002.png"` and so on. Not when TalkBack came to the element late, because the screen shows the next one by then. The folder also gets `before.png`, the screen before VoiceOver came on |

A line has either `possiblyTruncated` or `error`, never both. How `moved` and `ring` are found is on [How it works](/talkover/how-it-works/).

### stay

A move forward after which VoiceOver was still in the same place. It has the fields of a `step` except `index`, `nameNotHeard` and `repeat`, and `moved` is always `false`. With `--pictures` it has a `picture` too.

The walk of Settings has no `stay` line: it ended at its limit before VoiceOver reached the last element.

### heard

```json
{"type":"heard","schemaVersion":1,"utterance":"Your order is here in 26 minutes"}
```

What your app or the web page said by itself, such as a live region or an alert. It comes after the line of the stop during which it was said, and never before step 1: what is said on the way to the first element is in no line. It is never part of a stop's `utterance`. On Android only on web pages: in an app those words are part of the `utterance`.

| Field | Type | Meaning |
|---|---|---|
| `type` | string | `"heard"` |
| `utterance` | string | What the screen reader said, unchanged |

On iOS these words come from [VoiceOver's own log](/talkover/how-it-works/#voiceovers-own-log). Without that log there is no `heard` line, and such a text can stand in the place of an element's words.

### end of a walk

| Field | Type | Meaning |
|---|---|---|
| `type` | string | `"end"` |
| `reason` | string | `"stayed"`, `"repeat"`, `"silent"`, `"limit"`, `"page-end"` or `"error"`. `"page-end"`: the walk went through the whole web page. What each one means: [how a walk ends](/talkover/how-it-works/#how-a-walk-ends). On Android, `"stayed"` means that TalkBack stood still and then went round to the first element, or to a button of the system. That last move has no line |
| `message` | string | Only with `"error"`: what went wrong, for instance `"The walk was stopped."` |
| `steps` | number | The number of `step` lines without `repeat`. After an error, the number so far |
| `notReached` | object | Only when the walk missed elements: those that the app's tree has above the first stop or below the last one, on Android also between or beside them, and that VoiceOver or TalkBack was not on |

`notReached` always has `before` and `after`, and at least one of its arrays is not empty:

```json
"notReached":{"before":[{"type":"button","label":"Back","identifier":"","frame":{"x":1,"y":2,"width":3,"height":4}}],"after":[]}
```

| Field | Type | Meaning |
|---|---|---|
| `before` | array | Controls and texts with a label that are wholly above the ring of the first stop. From a tree taken before VoiceOver goes on, on a web page when VoiceOver is at its first element, and only when they are still at that place after it is off again |
| `after` | array | The same, wholly below the ring of the last stop. From a tree taken after VoiceOver is off again. Always empty with the reason `limit` |
| `between` | array | Only on Android, and only when it is not empty: what is between the first and the last stop, or beside one of them. It has the same frame in the tree of the first stop and in that of the end, a label that no stop said and no other element has, and no stop's ring on any part of it. Not there with the reason `limit`, when a stop has no `ring`, or when an element or a stop shows that something moved |

Each element has `type`, `label`, `identifier` and `frame`, as in [a tree dump](#a-tree-dump). Here `label` is never empty and `frame` is never `null`.

- **No `notReached` does not prove that VoiceOver reached everything.** In doubt an element is left out: a cell or a group with a label and what is inside it, the keyboard, an element partly off the screen, and an element whose label was heard. When the `ring` of the first or the last stop is `null`, that side stays empty.
- **On Android the list can be longer.** Both trees are taken while TalkBack is on, and less is left out of `before` and `after`: a group with a label, what is inside it, and an element partly off the screen can be in them. There `type` is the last part of the class, such as `Button`, and `identifier` is the resource ID.
- **It is no judgement.** It says what the tree has and the walk has not. An app can hide an element from VoiceOver on purpose, or give it another place in the order.
- On a web page it is about the page only, and not about the buttons of the browser.
- With the reason `error` there is no `notReached`. It does not change the exit code. In a terminal, and with `--text`, a sentence after the end of the walk says how many elements there are, with at most three of their labels.

## An audit

Only on iOS. One `issue` line for every issue that Apple finds, one `error` line for every kind that could not run, then the `end` line. The kinds are `contrast`, `elementDetection`, `hitRegion`, `sufficientElementDescription`, `dynamicType`, `textClipped` and `trait`. They run one at a time, in the order of `--kinds`.

### issue

| Field | Type | Meaning |
|---|---|---|
| `type` | string | `"issue"` |
| `kind` | string | The kind that was running |
| `summary` | string | Apple's `compactDescription`, unchanged |
| `detail` | string | Apple's `detailedDescription`, unchanged |
| `element` | object or null | The element that Apple names. `null` when it names none |

The `element` object has these fields. Each one is `null` when it cannot be read, for instance because the element is gone:

| Field | Type | Meaning |
|---|---|---|
| `type` | string or null | Apple's name for the `XCUIElement.ElementType`, such as `"button"`, `"staticText"` or `"other"`. `null` for a type that has no name in the runner's list |
| `label` | string or null | As XCUITest gives it, `""` when empty |
| `identifier` | string or null | As XCUITest gives it, `""` when there is none |
| `frame` | object or null | In points. Also `null` when Apple gives a frame without finite numbers |

### error

| Field | Type | Meaning |
|---|---|---|
| `type` | string | `"error"` |
| `kind` | string | The kind that could not run |
| `message` | string | Apple's message |

The other kinds still run.

### end of an audit

| Field | Type | Meaning |
|---|---|---|
| `type` | string | `"end"` |
| `reason` | string | `"done"`: every kind ran. `"incomplete"`: some kinds ran, and the `error` lines name the others. `"error"`: the audit broke off |
| `message` | string | Only with `"error"` |
| `issues` | number | The number of `issue` lines |
| `seconds` | object | How long each kind that ran took, in seconds, with the kinds in alphabetical order. `{}` when none ran |

The audit breaks off with `"error"` when no kind could run, and also when it was stopped, when the app was not running or left the front, or when VoiceOver did not go off. The `issue` lines before it are then not all there are.

## A tree dump

Only on iOS. One `tree` line, `{"type":"tree","schemaVersion":1,"root":{…}}`, holds the whole tree. `root` is the application, and every element in it has these fields:

| Field | Type | Meaning |
|---|---|---|
| `type` | string or null | Apple's name for the `XCUIElement.ElementType`, as in an audit. `null` for a type that has no name in the runner's list |
| `identifier` | string | As XCUITest gives it, `""` when empty. The `testID` in React Native, the `accessibilityIdentifier` in UIKit |
| `label` | string | As XCUITest gives it, `""` when empty |
| `value` | string or null | As text, whatever its type in XCUITest. `null` when there is none |
| `placeholder` | string or null | Apple's `placeholderValue`. `null` when there is none |
| `title` | string | As XCUITest gives it, `""` when empty |
| `frame` | object or null | In points. `null` when Apple gives a frame without finite numbers |
| `enabled` | boolean | As XCUITest gives it |
| `selected` | boolean | As XCUITest gives it |
| `hasFocus` | boolean | As XCUITest gives it. It does not follow VoiceOver: it stays `false` for every element |
| `children` | array | The elements inside, with the same fields, in XCUITest's order |

### end of a tree dump

| Field | Type | Meaning |
|---|---|---|
| `type` | string | `"end"` |
| `reason` | string | `"done"` or `"error"` |
| `message` | string | Only with `"error"` |
| `elements` | number | The number of elements in the tree. `0` when there was no snapshot |
| `seconds` | number or null | How long the snapshot took. `null` when there was none |

## A turn

Only on iOS. The `start` line has no `bundleId`. Then comes the `end` line:

| Field | Type | Meaning |
|---|---|---|
| `type` | string | `"end"` |
| `reason` | string | `"done"` |
| `orientation` | string | What you asked for: `"portrait"` or `"landscape"` |
| `was` | string | The orientation before: `"portrait"`, `"landscape"` (either side) or `"other"`. A simulator that was never turned says `"other"` |

For an orientation it does not know, the runner writes `"error"` with a `message`, and no `orientation` or `was`. `run.sh` refuses such a value before it starts the runner.

## doctor

`bin/talkover doctor [--udid <udid>]`, the same as `ios/run.sh doctor`, checks whether this Mac can walk, in a second or two. When no simulator is booted and an Android emulator runs, `bin/talkover doctor` does [the checks for Android](#doctor-on-android). It changes nothing, except that on Android it puts back what a broken-off run left. It starts no runner and does not hold the lock. It writes one `check` line per check, then an `end` line. In a terminal, it lists what passed and what failed instead. The lines:

```json
{"type":"check","schemaVersion":1,"name":"xcode","ok":true,"detail":"Xcode 27.3"}
{"type":"check","schemaVersion":1,"name":"simulator","ok":false,"detail":"Simulator 00000000-0000-0000-0000-000000000000 is not booted or does not exist. simctl says: Invalid device: 00000000-0000-0000-0000-000000000000","fix":"Boot a simulator with iOS 27.2 or later (xcrun simctl boot <udid>) and give its UDID. xcrun simctl list devices shows them. On 27.0 VoiceOver breaks after it was turned off and on, which every walk does; 27.1 was never tried."}
{"type":"end","schemaVersion":1,"ok":false,"checks":10,"failed":["simulator"]}
```

### check

| Field | Type | Meaning |
|---|---|---|
| `type` | string | `"check"` |
| `name` | string | Which check, see below |
| `ok` | boolean | `false` when this keeps TalkOver from running |
| `detail` | string | What it found |
| `fix` | string | Only when `ok` is `false`: what to do, in plain words |

The checks, in this order ([on Android](#doctor-on-android) there are others):

| `name` | Checks |
|---|---|
| `macos` | That this is macOS, and which version |
| `zsh`, `jq`, `lockf`, `perl` | That `run.sh` finds them. They come with macOS, `jq` since macOS 15 |
| `xcode` | That the selected Xcode is 27.2 or later, and which version it is |
| `runtime` | That a simulator runtime of iOS 27.2 or later is installed, and which ones |
| `simulator` | With `--udid` or `TALKOVER_UDID`: that this simulator is booted and has iOS 27.2 or later, and which version. Without it: which booted simulators have iOS 27.2 or later, each with its version, and fails when none has |
| `lock` | That no run holds the lock of the simulator. Only with a simulator: the one of `--udid` or `TALKOVER_UDID`, or the only booted one with iOS 27.2 or later |
| `voiceover` | Whether VoiceOver is on in that simulator. Information only: a walk and an audit turn it off first |
| `runner` | Whether the runner is built for these sources, or the next run builds it first. Information only |
| `sound` | Whether the Mac's sound is muted. Information only: a muted Mac still gives every text, and VoiceOver is only not heard |

### doctor on Android

With `--android` or the serial of a device, also in `TALKOVER_UDID`, `doctor` checks that device. Without them, it checks the one emulator that runs when no simulator is booted. A serial that does not look like `emulator-5554` has to be connected, or needs `--android` too: otherwise it is taken for a simulator's. When an earlier run was broken off and left its settings on the device, `doctor` puts them back.

| `name` | Checks |
|---|---|
| `jq`, `lockf`, `perl` | That `run.sh` finds them |
| `sdk` | That the build tools and a platform of the Android SDK are there, and a JDK |
| `device` | That `adb` shows one device. Left out with `--udid` or `TALKOVER_UDID`, and when TalkOver found the one emulator by itself |
| `android` | That `adb` can use the device, and that it has Android 12 or later |
| `talkback` | That Google's TalkBack is on it, and which version |
| `screen` | That the screen is on and unlocked |
| `lock` | That no run holds the lock of the device |
| `settings` | That nothing of an earlier run is left on the device, or that it was put back now. Fails when a run from another Mac is up. Left out when `lock` fails |
| `helper` | Whether the helper app is built for these sources. Information only |

When `device` fails, the five checks from `android` to `settings` are left out; when `android` fails, the four after it. With `--android` or a serial, but without `adb`, there are no lines at all: stderr says what to install, and the exit code is 2.

### end of doctor

| Field | Type | Meaning |
|---|---|---|
| `type` | string | `"end"` |
| `ok` | boolean | `true` when every check passed |
| `checks` | number | The number of `check` lines |
| `failed` | array | The names of the checks that failed, `[]` when none did |

Exit 0 when every check passed, 2 otherwise. On stderr, every check that failed with its fix, and a line with the count.

## A diff

`bin/talkover diff [--ring] [--words] <before.jsonl> <after.jsonl>` compares the stops of two walks, the `step` and `stay` lines. It needs no simulator, no emulator and no Xcode, only zsh and jq, and takes walks of iOS and of Android.

- For each stop it compares `utterance`, `possiblyTruncated` and `moved`. `seconds`, `picture` and `ring` change from walk to walk, and are left out, and so is `texts`, because `utterance` has the same words. With `--ring` it compares the ring too, and a ring at most 2 points off in `x`, `y`, `width` and `height` counts as the same. With `--words` it leaves out `moved`, which can differ after a scroll while VoiceOver says the same.
- It lines the stops up by their texts (the longest common subsequence), so one stop more or less shows as one `added` or `removed` line, and the stops after it stay the same. Stops with other texts between the same two stops of both walks pair up as `changed`, in order; the rest are `added` or `removed`.
- It does not compare the `start` and `end` lines, nor the `heard` lines: what your app or the page says by itself comes by the clock, so two walks of the same screen would differ for no reason. So a message that is gone does not show in a diff.
- When the walks differ, and one is a walk on iOS of a version before 0.16.0 and the other one a walk on iOS of 0.16.0 or later, stderr names the older file: those versions cut long texts off at 64 characters, so look at the differences once and save the walk again.
- A file holds a walk when it has a `step` or `stay` line, and only lines of a walk.

It prints one line for each stop that differs, in the order of the walks, then a `same` or `different` line. The walk of Settings against a copy without stop 5:

```json
{"type":"removed","schemaVersion":1,"before":{"line":6,"type":"step","index":5,"utterance":"Action Button Button","possiblyTruncated":false,"moved":true}}
{"type":"different","schemaVersion":1,"added":0,"removed":1,"changed":0,"unchanged":12}
```

`schema/diff.schema.json` describes these lines, as `walk.schema.json` does for a walk, and `npm run check:schema` checks the lines in `tests/diff/`, which `ios/test-run.sh` expects of `diff`.

### added, removed and changed

| Field | Type | Meaning |
|---|---|---|
| `type` | string | `"added"`: only the second walk has this stop. `"removed"`: only the first has it. `"changed"`: both have it, with another `utterance`, `possiblyTruncated` or, without `--words`, `moved`, or with `--ring` a ring more than 2 points off |
| `before` | object | The stop in the first walk. Not on `added` |
| `after` | object | The stop in the second walk. Not on `removed` |

A stop has the fields that are compared, with the names and meanings of a [step](#step):

| Field | Type | Meaning |
|---|---|---|
| `line` | number | The number of the line in its file, from 1 |
| `type` | string | `"step"` or `"stay"` |
| `index` | number | Only on a `step` |
| `utterance` | string or null | What VoiceOver or TalkBack said. `null` when it said nothing |
| `possiblyTruncated` | boolean | Only when `utterance` is a string |
| `moved` | boolean or null | As in the walk |
| `ring` | object or null | Only with `--ring` |

### same and different

| Field | Type | Meaning |
|---|---|---|
| `type` | string | `"same"` when no stop differs, `"different"` when one does |
| `added` | number | The number of `added` lines |
| `removed` | number | The number of `removed` lines |
| `changed` | number | The number of `changed` lines |
| `unchanged` | number | The number of stops that are the same in both walks |

Exit 0 when the walks are the same, 1 when they differ, and 2 when a file cannot be read or holds no walk, when the lines cannot be written, or for a wrong option; stderr then says why, and stdout is empty, except after a failed write. `talkover diff --help` prints the usage, an example and these codes. The [CI recipe](/talkover/recipes/ci/) shows how a job uses them.

## Exit codes

| Code | When |
|---|---|
| `0` | The command ran and was not stopped, its lines were written, and the `end` line has another reason than `"error"`. That includes a walk that ended at a limit, and an audit that is `"incomplete"`. A walk of a web page: only with `"page-end"` or `"limit"`. `doctor`: every check passed. `--help`, `help` and `-h`, which print the usage, three examples and these codes on stdout |
| `1` | It could not start: a wrong option, a lock that stayed taken for 5 seconds, a folder for `--pictures` or a file for `--out` that cannot be made, or a build that failed. Or the `end` line says `"error"`. Or a walk of a web page did not get to the end of the page, because the screen reader got stuck: the `end` line says `"stayed"`, or on iOS `"repeat"` or `"silent"`. Or it was stopped, or a line could not be written, whatever the `end` line says. Or there is no `end` line. Or VoiceOver was still on after `run.sh` tried to turn it off, or on Android the settings of the device did not go back |
| `2` | Not ready: no macOS, an Xcode older than 27.2, a simulator that is not booted, not found or has an iOS older than 27.2, or, without `--udid` and `TALKOVER_UDID`, none or several booted simulators with iOS 27.2 or later (when none is booted, `walk` and `doctor` first look for an Android emulator), or, without `--bundle-id`, none or several apps in front. With `--open`: a link that no app opens, iOS's question "Open in …?", a link that opened another app than `--bundle-id` says, or whose app did not come to the front. On Android: no `adb`; no SDK or JDK when the helper has to be built; no device, or several without `--udid` and `TALKOVER_UDID`; a link of `--open` that several apps take; a device that `adb` cannot use, with an Android older than 12, without Google's TalkBack, or with its screen off or locked; no app in front, or another one than `--bundle-id` says. npm's `talkover` also gives 2 when no iOS runtime of 27.2 or later is installed. `doctor`: a check failed. On a web page: nothing answers at a `localhost` address, iOS did not open the address in Safari, the browser could not get the page or did not trust the certificate of its address, or it did not load within 30 seconds; on Android also a browser in front that shows no web page, or that asks something over it |
| `128` + n | Signal n came during the checks or the build, before the runner started. `130` for SIGINT |

**For an app, exit code 0 does not say that a walk was whole.** The screen reader can get stuck before the last element, and that walk ends with `stayed` and 0 as well, because TalkOver cannot tell the two apart.

`diff` has its own: 0 the same, 1 different, 2 a file that cannot be read or holds no walk, lines that cannot be written, or a wrong option. See [A diff](#a-diff).

## stderr

`run.sh` writes its messages to stderr: the path of xcodebuild's log (in a terminal only when it builds or a run fails), `Building the runner first, in <folder>.` when it builds, why a run stopped or failed, and a note when an audit is incomplete. When `walk` or `doctor` takes an Android emulator because no simulator is booted, stderr says so first: `No simulator is booted: using the Android emulator emulator-5554.` It names a device from the environment too, `No --udid: using emulator-5554, from TALKOVER_UDID.`, and says so when a screen did not stand still after `--open`, or when a walk has no stop yet after 20 seconds. On Android, stderr also names words that TalkBack said [too late for a line](/talkover/android/#what-can-go-wrong), also when the walk ends as normal.
