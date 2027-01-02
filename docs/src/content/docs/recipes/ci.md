---
title: CI
description: Keep the lines of a known-good walk of an app or a web page in its repo, walk again, and see when VoiceOver or TalkBack says something else. For an iOS app, in a CI job.
---

`talkover diff` compares two walks and says which stops differ, on iOS and on Android. In CI, that makes a job fail when the screen reader says something other than in a walk you checked before. The walk itself was tried in CI with an iOS app only. For [Android](#walk-on-android-and-compare) and for [a web page](#walk-a-web-page-and-compare), walk on your Mac. TalkOver does not say whether the new words are better or worse: a person looks, and keeps the new walk when it is right.

## Keep a known-good walk

Walk the screen once, on a booted simulator with iOS 27.2 or 27.3, or on an Android emulator, with the app open on the screen, as in the [React Native](/talkover/recipes/react-native/), [Flutter](/talkover/recipes/flutter/), [SwiftUI](/talkover/recipes/swiftui/) or [UIKit](/talkover/recipes/uikit/) recipe. With TalkOver installed, as in the [quick start](/talkover/quick-start/):

```sh
talkover walk --bundle-id com.example.basket --max-moves 30 --text --out walk.jsonl
```

`--text` prints the list, and `--out` keeps the lines. Read the list: `(icon U+F5F2) Button` is a button whose only text is the character of an icon, so it has no name. In the lines that character is invisible in most terminals; `jq -a` writes it as `\uf5f2`. When the words are what the screen reader should say, keep the lines in the app's repo, as `walks/basket.jsonl`. VoiceOver and TalkBack say other words, so keep one file for each. They hold the app's own texts and nothing else; leave out `--pictures`, whose screenshots do not belong in the repo.

**When you raise the version of TalkOver or of its Action,** walk once with the new version, look at the differences, and save that walk as the new known-good one. A new version can write the same words down better. 0.16.0 does that on iOS: earlier versions cut a long text off at 64 characters, so a walk that they saved differs, also when your app did not change. `talkover diff` says so on stderr, and the action in its summary.

## Walk and compare with GitHub Actions

**This is for iOS only.** An Android emulator needs nested virtualization, which GitHub's Apple silicon Macs, such as `xcode-27`, [do not have](https://docs.github.com/en/actions/reference/runners/github-hosted-runners), and a walk with TalkOver needs macOS. What you can do for Android: [walk on your Mac and compare](#walk-on-android-and-compare).

TalkOver's repo is a GitHub Action too. It walks an iOS app. Your workflow makes the simulator, builds and installs the app, and opens it on the screen to walk. The action then checks the runner with `doctor`, walks, compares with the known-good walk and writes a summary of both on the job's page. This workflow is for GitHub's hosted macOS runners and an app called Basket.

```yaml
name: VoiceOver
on:
  pull_request:
  workflow_dispatch:
permissions:
  contents: read
jobs:
  walk:
    runs-on: xcode-27
    timeout-minutes: 45
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      # The image's default is another Xcode. TalkOver needs 27.2 or later; 27.2 was tried on this runner.
      - run: sudo xcode-select -s /Applications/Xcode_27.2.app
      - name: Make and boot an iPhone simulator with iOS 27.2
        id: simulator
        run: |
          udid=$(xcrun simctl create walk com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro \
            com.apple.CoreSimulator.SimRuntime.iOS-27-2)
          echo "udid=$udid" >> "$GITHUB_OUTPUT"
          xcrun simctl bootstatus "$udid" -b > /dev/null
      - name: Build the app, install it and open it
        env:
          UDID: ${{ steps.simulator.outputs.udid }}
        run: |
          xcodebuild build -project Basket.xcodeproj -scheme Basket -configuration Release \
            -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath build
          xcrun simctl install "$UDID" build/Build/Products/Release-iphonesimulator/Basket.app
          xcrun simctl launch "$UDID" com.example.basket
      - id: talkover
        uses: jeltehomminga/talkover@<full commit SHA of a release> # and its version
        timeout-minutes: 20
        with:
          udid: ${{ steps.simulator.outputs.udid }}
          bundle-id: com.example.basket
          max-moves: 30
          baseline: walks/basket.jsonl
          words-only: true # not whether VoiceOver moved, which can differ after a scroll
      # The walk's lines and logs, for a person to read, also when the walk failed or differed.
      - uses: actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2
        if: always()
        with:
          name: voiceover-walk
          path: talkover-walk/
```

For a React Native or Expo app, build and install it as in the [React Native recipe](/talkover/recipes/react-native/), with a Release build: it holds its JavaScript, so it needs no Metro server, and it shows no development warnings. Add `--no-bundler` for Expo, or `--no-packager` for the React Native CLI, so that the step does not start Metro. Open the app at the screen of the known-good walk: the walk starts on the screen as it is. Make the known-good walk on the same simulator, an iPhone 18 Pro with iOS 27.2.

The step fails when an input is wrong or the baseline cannot be read, when `doctor` finds a problem, when the walk fails, when `talkover diff` cannot compare, and, unless `fail-on-change` is `false`, when a stop was added, removed or changed. On a new simulator, VoiceOver can take minutes to load. The walk waits for it, for at most 5 minutes. When a walk ends in an error, the action walks once more after a minute, on the screen as the first walk left it, and the summary says so.

| Input | Default | Meaning |
|---|---|---|
| `udid` | | The booted simulator with iOS 27.2 or later, with the app open |
| `bundle-id` | | The app |
| `max-moves` | `200` | The walk stops after this many moves forward. Keep it the same as for the known-good walk |
| `pause` | `0` | Seconds to wait at each stop |
| `pictures` | `false` | `true` keeps a screenshot of each stop, in `pictures/` |
| `baseline` | | The known-good walk. Without it, the action only walks |
| `fail-on-change` | `true` | `false` reports what differs and does not fail the step |
| `words-only` | `false` | `true` compares only what VoiceOver said, and not `moved`, which can differ after a scroll |
| `folder` | `talkover-walk` | Where `lines.jsonl`, `doctor.jsonl`, `diff.jsonl` and the logs go. A second walk writes `lines-2.jsonl`, `run-2.log` and `pictures-2/` |

Its outputs, for the steps after it, such as `steps.talkover.outputs.result`: `lines`, the path of the walk's lines; `result`, `same`, `different` or `error`, and empty when the walk ran and there is no baseline; and the counts `added`, `removed`, `changed` and `unchanged`.

The summary on the job's page says how the walk ended and which elements VoiceOver was not on, when the tree of the app has some. Such a walk does not fail the step. Then it lists every stop, and the stops that were added, removed or changed. The texts in it come from the app, so the action writes each ASCII punctuation mark as an HTML character reference and a line break as `<br>`, inside `<code>`: a `|`, a `<` or a backtick in a label shows as itself and does not break the table, and GitHub makes no emoji or link of it. The action needs no secrets and no network.

TalkOver's own [nightly walk](https://github.com/jeltehomminga/talkover/blob/main/.github/workflows/walk.yml) does the same with Apple's Settings app: a walk on GitHub's hosted runners, compared with `examples/settings/lines.jsonl`. It only reports, with `fail-on-change: false`: a new runner can show one row more in Settings while iOS still indexes, and `moved` differs after a scroll.

## Walk on Android and compare

Walk on your Mac, with the app open on the same screen of the emulator, and compare with the known-good walk:

```sh
npx talkover walk --bundle-id com.example.basket --max-steps 30 --out walk.jsonl
npx talkover diff walks/basket-android.jsonl walk.jsonl
```

`diff` exits 1 when a stop was added, removed or changed. On a slow emulator a hint can be missing from the new walk: when stderr of the walk says "too late for its line", walk again before you look for a change in the app. `diff` needs only zsh and jq, and no emulator. npm installs TalkOver on a Mac only, so on another machine run `bin/talkover diff` from a clone. That was not tried on Linux.

## Walk a web page and compare

On your Mac, with the address in place of the app, on a simulator or an emulator. First keep a walk that you checked, one for VoiceOver and one for TalkBack:

```sh
mkdir -p walks
npx talkover walk localhost:3000/checkout --text --out walks/checkout.jsonl
```

Later, walk again and compare:

```sh
npx talkover walk localhost:3000/checkout --out walk.jsonl
npx talkover diff --words walks/checkout.jsonl walk.jsonl
```

What the page says by itself, such as a live region, is not compared. `walk` exits with 1 when the screen reader got stuck before the end of the page: walk again before you compare. At the limit of moves it exits with 0, and the list says so: then give a higher `--max-steps`. The walk does not hold the address, so let the name of the file say which page it is. How to walk a page: [the recipe](/talkover/recipes/web-page/).

## Walk and compare in another CI

For iOS, the job runs on a Mac with Xcode 27.2 or 27.3, a booted simulator with iOS 27.2, the app installed and open on the same screen, and a clone of TalkOver:

```sh
bin/talkover walk --bundle-id com.example.basket --max-moves 30 > walk.jsonl
bin/talkover diff walks/basket.jsonl walk.jsonl
```

Each line stops the job when it exits with another code than 0, in a shell that stops at the first error, such as `bash -e`:

| Exit | `walk` | `diff` |
|---|---|---|
| `0` | The walk ran to its end, also at its limit | The screen reader said the same at every stop. The job goes on |
| `1` | The walk could not run or broke off. stderr says why | A stop was added, removed or changed. The lines say which |
| `2` | This Mac or the simulator is not ready, for instance Xcode older than 27.2 or a simulator that is not booted. stderr says what to fix | A file cannot be read or holds no walk, for instance a walk that broke off before its first stop |

Keep `walk.jsonl` after the job, in the way your CI keeps files, so that a person can read it. When the new walk is right, copy it over `walks/basket.jsonl` in a commit, and the next job compares with it.

## Read what differs

`diff` prints one line for each stop that differs, then a `different` line with the counts. For the walk of Apple's Settings app against a copy in which one text changed:

```json
{"type":"changed","schemaVersion":1,"before":{"line":4,"type":"step","index":3,"utterance":"General Button","possiblyTruncated":false,"moved":true},"after":{"line":4,"type":"step","index":3,"utterance":"General settings Button","possiblyTruncated":false,"moved":true}}
{"type":"different","schemaVersion":1,"added":0,"removed":0,"changed":1,"unchanged":12}
```

A `changed` line has the stop `before` and `after`, an `added` line only `after`, a `removed` line only `before`. `line` is where the stop is in its file. A stop more or less shows as one `added` or `removed` line, and the stops after it stay the same, because the stops are lined up by their texts. Every field is on the [JSON output page](/talkover/json-output/#a-diff).

To list only the texts that differ:

```sh
bin/talkover diff walks/basket.jsonl walk.jsonl | jq -a 'select(.before or .after) | "\(.type): \(.before.utterance) | \(.after.utterance)"'
```

A side that is not there, or a stop where the screen reader said nothing, prints `null`.

## Keep the rest the same

The words follow from what is on the screen, so a walk compares well only with a walk of the same screen in the same state:

- The same app data. A time, a count or a name from a server that changes between runs shows as `changed` on every run; give the app fixed data in CI.
- The same `--max-moves`. A walk that ends at its limit stops at another place with another limit.
- The same screen, scrolled to the same place, in the same language and text size.
- The same model of simulator or emulator, so that the same elements fit on the screen. On iOS, `moved` is `null` after a scroll, so a scroll at another stop changes it; `--words` leaves it out.

`diff` leaves the ring out by default. `--ring` compares it too, with a tolerance of 2 points. `--words` leaves out `moved` and compares only what the screen reader said.
