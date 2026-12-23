---
title: An AI agent
description: Let an AI agent with a shell run a VoiceOver walk and read the JSON lines it prints.
---

An agent that can run shell commands can run TalkOver itself and read what VoiceOver said. This page is what the agent needs to know.

## The Agent Skill

TalkOver comes with an [Agent Skill](https://agentskills.io), `skills/talkover/SKILL.md` in the repo, which tells an agent what this page says, and also when TalkOver fits and to run `doctor` first. In Claude Code, add the repo as a plugin marketplace and install the plugin:

```
/plugin marketplace add jeltehomminga/talkover
/plugin install talkover@talkover
```

The plugin also puts the `talkover` command on the agent's PATH. Other agents that read Agent Skills can use the folder `skills/talkover/` from a clone. `bin/talkover --help` prints every command, three examples and the exit codes, and `bin/talkover help --android` those for Android.

## Run the walk

The app runs on a booted simulator with iOS 27.2, on the screen to read. The [React Native](/talkover/recipes/react-native/), [Flutter](/talkover/recipes/flutter/), [SwiftUI](/talkover/recipes/swiftui/) and [UIKit](/talkover/recipes/uikit/) recipes show how to get there. TalkOver brings the app to the front and does not restart it. With TalkOver installed, as in the [quick start](/talkover/quick-start/):

```sh
set -o pipefail
talkover walk --bundle-id com.example.basket | tee walk.jsonl
echo "exit $?"
```

`tee` keeps the lines in a file, so the agent can read them again without a second walk. `set -o pipefail` makes `$?` the exit code of `talkover`, not of `tee`.

Without `--bundle-id`, TalkOver walks the app in front. An agent does better to name the app, because nobody watches which one that is. TalkOver finds the booted simulator by itself. When several are booted, it exits 2 and lists them: add `--udid <udid>` for the right one. When none is booted and one Android emulator runs, the walk goes to [that emulator](/talkover/android/), and stderr names it.

## What comes out

- stdout has only JSON lines. Messages, such as `Building the runner first, in <folder>.` and the path of the xcodebuild log, go to stderr. So `walk.jsonl` holds JSON lines and nothing else.
- The first run builds the runner, in 5 to 10 seconds.
- Exit 0: the walk ran, also when it ended at a limit.
- Exit 1: it could not run, ended with an error, or was stopped. stderr says why.
- Exit 2: this Mac or the simulator is not ready, for instance Xcode older than 27.2 or a simulator that is not booted. stderr says what to fix.
- Exit 128 plus the number of a signal: a signal ended it during the checks or the build.

## Read the end line first

```sh
jq -c 'select(.type == "end")' walk.jsonl
```

For the walk of Apple's Settings app, it prints:

```json
{"type":"end","schemaVersion":1,"reason":"limit","steps":13}
```

| `reason` | What it means |
|---|---|
| `stayed` | VoiceOver stayed in the same place twice in a row, with the same words |
| `repeat` | The same text came `--max-repeats` times more (2 by default), where the screen could not show a move |
| `silent` | `--max-silent` moves in a row gave no speech (3 by default), where the screen could not show a move |
| `limit` | The walk reached `--max-moves` (200 by default). The screen may go on |
| `error` | The walk broke off. `message` says why |

`stayed` is mostly the last element, but VoiceOver can also [get stuck](/talkover/limits/#what-voiceover-can-get-wrong) before it. When the line has `notReached`, the app's tree has elements above the first stop (`before`) or below the last one (`after`) that VoiceOver was not on: name them, and walk again. An app can also hide them on purpose. Without `notReached`, elements can still be missed.

No `end` line with exit 1 means that the runner crashed. With exit 128 plus a signal number, a signal ended `run.sh` before the runner started.

## Read the steps

- A `step` line is a place where VoiceOver stopped, numbered by `index`. `utterance` is what it said, unchanged.
- `"utterance": null` is a silent stop: VoiceOver reached an element and said nothing. The line has `"error": "noSpeech"`.
- `"possiblyTruncated": true` marks a text of exactly 64 UTF-16 units. VoiceOver sometimes cuts a text there, so do not trust its end. Step 2 of the Settings walk is one: "Apple Account , Sign in to access your iCloud data, the App Stor".
- `moved` is `true` when the ring is in another place, and `false` when the ring and the screen are the same. It is `null` when the screen does not show it, for instance after a scroll. A step with `"moved": null` and the same text as the line before has a `repeat` field.
- A `stay` line has no `index`: after a move forward, VoiceOver was still in the same place. Two in a row with the same words end the walk. A `stay` line with other words is a second element with the same frame, or the same element read again, for instance with the hint about its custom actions.

## Give the agent a short view

The frames, timings and picture names take room the agent seldom needs:

```sh
jq -c 'del(.ring, .seconds, .picture)' walk.jsonl
```

The first three lines for the Settings walk:

```json
{"type":"start","schemaVersion":1,"runner":"0.6.0","xcode":"27.2","ios":"27.2","bundleId":"com.apple.Preferences"}
{"type":"step","schemaVersion":1,"index":1,"utterance":"Settings Heading","possiblyTruncated":false,"moved":false}
{"type":"step","schemaVersion":1,"index":2,"utterance":"Apple Account , Sign in to access your iCloud data, the App Stor","possiblyTruncated":true,"moved":true}
```

## One run per simulator

- A run locks its simulator. A second run on it waits up to 5 seconds, then stops with exit 1: "A run is already up on this simulator, or is still turning VoiceOver off." Runs on two simulators at the same time work.
- VoiceOver is off after every run, also when it was on before.
- Run no other UI test on the simulator during a walk.

## Instructions to paste

Paste this into your agent's instructions file. With npm, write `npx talkover` in place of `talkover`; with a clone, the path of its `bin/talkover`:

```md
## VoiceOver walks with TalkOver

- Before a walk, the app must be open on the screen to read, on a booted simulator with iOS 27.2. Check that one is booted: without one, the walk goes to an Android emulator that runs. Ask me before you walk that.
- Run in one shell call: `set -o pipefail; talkover walk --bundle-id <id> | tee walk.jsonl; echo "exit $?"`
- One walk at a time per simulator. Run no UI tests on it during a walk. VoiceOver is off afterwards.
- Exit 1: the walk could not run or broke off. Tell me what stderr says.
- Exit 2: the Mac or the simulator is not ready. Tell me the fix that stderr gives, and change nothing yourself. When it lists several booted simulators, ask me which one, and add `--udid <udid>`.
- Read the lines with `jq -c 'del(.ring, .seconds, .picture)' walk.jsonl`.
- Read the `end` line first and name its `reason`. `limit`: the screen may go on. `error`: quote its `message`. No `end` line and exit 1: the runner crashed. `notReached`: name the elements in it, and walk again.
- `"utterance": null` is a stop where VoiceOver said nothing. Name its `index`.
- `"possiblyTruncated": true`: the text may be cut off at 64 characters. Do not judge its end.
- A `stay` line with other words than the line before is another element with the same frame, or the same element read again with the hint about its custom actions.
- Report what VoiceOver said, as evidence. Never say that the app "is accessible" or "conforms". A person decides that.
```

TalkOver gives evidence, not a verdict. The [EN 301 549 page](/talkover/en-301-549/) says which parts of the standard a walk gives evidence for, and what a person still has to judge.
