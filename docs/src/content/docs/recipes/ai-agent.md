---
title: An AI agent
description: Let an AI agent with a shell walk an app with VoiceOver on iOS or TalkBack on Android, and read what was said.
---

An agent that can run shell commands can run TalkOver itself and read what VoiceOver or TalkBack said. This page is what the agent needs to know.

## The Agent Skill

TalkOver comes with an [Agent Skill](https://agentskills.io), `skills/talkover/SKILL.md` in the repo, which tells an agent what this page says, and also when TalkOver fits, to run `doctor` first, how to get to a deeper screen, and how to repair something and show it with a second walk. It has a part each for iOS, Android, a journey over several screens, and a repair, and an agent opens only the ones it needs. In Claude Code, add the repo as a plugin marketplace and install the plugin:

```
/plugin marketplace add jeltehomminga/talkover
/plugin install talkover@talkover
```

The plugin also puts the `talkover` command on the agent's PATH. Other agents read the same skill from a folder. By their own pages, [Codex](https://learn.chatgpt.com/docs/build-skills), [GitHub Copilot](https://docs.github.com/en/copilot/concepts/agents/about-agent-skills), [Gemini CLI](https://geminicli.com/docs/cli/skills/) and [OpenCode](https://opencode.ai/docs/skills/) look in `.agents/skills/` of your project. Copy the whole folder `skills/talkover/` there, with its `references/`. With a clone of TalkOver next to your project:

```sh
mkdir -p .agents/skills
cp -R ../talkover/skills/talkover .agents/skills/
```

Two installers say that they read a repo like this one, with its skills in `skills/<name>/SKILL.md`: [`gh skill install jeltehomminga/talkover talkover`](https://cli.github.com/manual/gh_skill_install) of the GitHub CLI, and [`npx skills add jeltehomminga/talkover --skill talkover`](https://github.com/vercel-labs/skills). We tried neither of them, nor the skill in these agents. The skill does not bring the `talkover` command: the agent then takes the one on your PATH, or `npx talkover`.

`bin/talkover --help` prints every command, three examples and the exit codes, and `bin/talkover help --android` those for Android.

## Run the walk

The app runs on the screen to read, on a booted simulator with iOS 27.2 or on [an Android emulator](/talkover/android/#what-you-need). The [React Native](/talkover/recipes/react-native/), [Flutter](/talkover/recipes/flutter/), [SwiftUI](/talkover/recipes/swiftui/) and [UIKit](/talkover/recipes/uikit/) recipes show how to get there, and [a customer journey](/talkover/recipes/customer-journey/) how to reach a deeper screen, or several. With `--open <link>`, TalkOver opens the screen itself, when the app has a link for it. It does not restart the app. Without `--open`, it brings the app to the front on iOS; on Android the app has to be there already. With TalkOver installed, as in the [quick start](/talkover/quick-start/):

```sh
talkover walk --bundle-id com.example.basket --text --out walk.jsonl
echo "exit $?"
```

`--text` prints a short list for the agent to read, one line for each stop. `--out` keeps the JSON lines in a file: for the frames, the details, and for `talkover diff` later, without a second walk.

Without `--bundle-id`, TalkOver walks the app in front. An agent does better to name the app, by its bundle ID or its Android package, because nobody watches which one that is. TalkOver takes the booted simulator, and when none is booted, the one Android emulator that runs; stderr names it. When several are up, it exits 2 and lists them: add `--udid`, with the UDID or the serial of the right one, or set `TALKOVER_UDID`, in the same shell call as the walk when your agent starts a new shell for each command. For Android while a simulator is booted too, always name the emulator.

## What comes out

- stdout has the list, and `walk.jsonl` only JSON lines. Without `--text`, the JSON lines go to stdout when there is no `--out`. Messages, such as `Building the runner first, in <folder>.` (on Android `Building the helper first, in <folder>.`) and the path of the xcodebuild log, go to stderr.
- The first run builds the runner, in 5 to 10 seconds, or on Android the helper app, in a few.
- Exit 0: the walk ran, also when it ended at a limit. On Android, read stderr then too: it can name words that TalkBack said too late for a line.
- Exit 1: it could not run, ended with an error, or was stopped. stderr says why.
- Exit 2: this Mac, the simulator or the emulator is not ready, for instance Xcode older than 27.2, no Android SDK, or a simulator that is not booted. Exit 2 also when no app opens the link of `--open`, or when iOS asks "Open in …?", which a person answers once for each app on a simulator. No walk was made then. stderr says what to fix.
- Exit 128 plus the number of a signal: a signal ended it during the checks or the build.

## Read the list

This is a small screen with mistakes, on iOS:

```text
1. Basket Heading
2. (no speech)
3. (icon U+F5F2) Button
4. Add to basket
5. btn_pay Button
6. Delivery, tomorrow between eight and twelve Button Opens the other times
The walk ended: VoiceOver did not move on, so it is at the last element or got stuck before it (stayed).
On a screen that scrolls, a walk can end before the last element. That is a known limit: https://jeltehomminga.github.io/talkover/limits/#what-voiceover-can-get-wrong
```

`(no speech)` is a silent stop. `(icon U+F5F2)` is the character of an icon font, written out because it is invisible: with only a role behind it, an element without a name. On Android, `(name not heard: walk again)` is an element whose name TalkBack did not say in time, and not a mistake in the app by itself. On Android, the same screen gives `2. Unlabelled. Image` and `3. (icon U+F5F2). Button. Double-tap to activate`. The list ends with why the walk ended, and the elements that it did not reach, when it knows some.

The rest of this page is about the JSON lines in the file, for when the list is not enough.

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
| `stayed` | VoiceOver stayed in the same place twice in a row, with the same words. On Android, TalkBack went no further |
| `repeat` | The same text came `--max-repeats` times more (2 by default), where the screen could not show a move. Only on iOS |
| `silent` | `--max-silent` moves in a row gave no speech (3 by default), where the screen could not show a move. Only on iOS |
| `limit` | The walk reached `--max-moves` (200 by default). The screen may go on |
| `error` | The walk broke off. `message` says why |

`stayed` is mostly the last element, but VoiceOver can also [get stuck](/talkover/limits/#what-voiceover-can-get-wrong) before it, and Android has [cases of its own](/talkover/android/#what-can-go-wrong). When the line has `notReached`, the app's tree has elements above the first stop (`before`), below the last one (`after`) or, on Android, between or beside them (`between`) that the screen reader was not on: name them, and walk again. An app can also hide them on purpose. Without `notReached`, elements can still be missed.

No `end` line with exit 1 means that the walk did not start, or that the runner crashed: stderr says why. With exit 128 plus a signal number, a signal ended `run.sh` before the runner started.

## Read the steps

- A `step` line is a place where the screen reader stopped, numbered by `index`. `utterance` is what it said, unchanged.
- `"utterance": null` is a silent stop: the screen reader reached an element and said nothing. The line has `"error": "noSpeech"`. On Android it can also have `"nameNotHeard": true`: the app gives the element a name, and TalkBack did not say it in time. Walk again.
- `"possiblyTruncated": true` marks a text of exactly 64 UTF-16 units. VoiceOver sometimes cuts a text there, so do not trust its end. Step 2 of the Settings walk is one: "Apple Account , Sign in to access your iCloud data, the App Stor".
- `moved` is `true` when the ring is in another place, and `false` when the ring and the screen are the same. It is `null` when the screen does not show it, for instance after a scroll. A step with `"moved": null` and the same text as the line before has a `repeat` field.
- A `stay` line has no `index`: after a move forward, VoiceOver was still in the same place. Two in a row with the same words end the walk. A `stay` line with other words is a second element with the same frame, or the same element read again, for instance with the hint about its custom actions. On Android, a second element with the same frame is a `step` of its own, and one `stay` line before the end is normal.

On Android, `utterance` has all texts of a stop with `. ` between them, such as `Remove milk. Button. Double-tap to activate`, `possiblyTruncated` is always `false`, and `moved` is never `null`: [what is different from iOS](/talkover/android/#what-is-different-from-ios).

## One run per simulator

- A run locks its simulator or emulator. A second run on it waits up to 5 seconds, then stops with exit 1, such as "A run is already up on this simulator, or is still turning VoiceOver off." Runs on two simulators at the same time work.
- VoiceOver is off after every run, also when it was on before. On Android the settings go back as they were, so TalkBack that was on stays on.
- Run no other UI test there during a walk. On Android, `uiautomator`, Appium and Maestro turn TalkBack off.

## Instructions to paste

Paste this into your agent's instructions file. With npm, write `npx talkover` in place of `talkover`; with a clone, the path of its `bin/talkover`:

```md
## Screen reader walks with TalkOver

- A walk starts on the screen that is in front. For another screen, add `--open '<link>'` when the app has a link for it, or ask me to open it. TalkOver cannot see whether a screen has finished loading: when it has not, open it first, wait, and walk without `--open`. When stderr says that iOS asks "Open in …?", ask me to tap Open, and walk again. When it says that iOS did not open the link within 10 seconds, open the link with `xcrun simctl openurl`, and walk without `--open`. It runs on a booted simulator with iOS 27.2 (VoiceOver) or on an Android emulator (TalkBack).
- Know which one the walk goes to: a booted simulator goes first, and without one, the Android emulator that runs. For Android while a simulator is booted, add `--udid <serial>`, as `adb devices` shows it, or put `TALKOVER_UDID=<serial>` in front of the command.
- Ask me before you walk an Android emulator: TalkBack comes on, and a small helper app is installed and stays there. `--silent` leaves the voice out.
- Run in one shell call: `talkover walk --bundle-id <id> --text --out walk.jsonl; echo "exit $?"`. On Android the id is the package name.
- One walk at a time per simulator or emulator. Run no UI tests on it during a walk. Afterwards VoiceOver is off, and TalkBack is as it was before.
- Exit 1: the walk could not run or broke off. Tell me what stderr says.
- Exit 2: the Mac, the simulator or the emulator is not ready. Tell me the fix that stderr gives, and change nothing yourself. When it lists several, ask me which one, and add `--udid`.
- Read the list that it prints. Open `walk.jsonl` only for a frame (`ring`), a picture or `talkover diff`.
- Name why the walk ended. `limit`: the screen may go on. When it names elements that the screen reader was not on, name them, and walk again.
- `(no speech)` is a stop where the screen reader said nothing, and `(icon U+…)` with only a role behind it an element without a name. On Android, `Unlabelled` is one too. Name the number of the stop.
- `(name not heard: walk again)`, on Android: walk again before you call it a mistake.
- `(the same again: maybe the same element)`, on iOS: do not count it as one more element before a picture shows that. Walk again with `--max-repeats 10` when the walk ended with `repeat`.
- `(may be cut off)`: the text may be cut off at 64 characters. Do not judge its end.
- `In the same place:` is, on iOS, another element with the same frame, or the same element read again with the hint about its custom actions. On Android, it is words that TalkBack said without going on.
- After a repair, build, open the same screen, walk again into another file, and run `talkover diff before.jsonl after.jsonl`. Tell me the words of before and after.
- Report what the screen reader said, as evidence. Never say that the app "is accessible" or "conforms". A person decides that.
```

TalkOver gives evidence, not a verdict. The [EN 301 549 page](/talkover/en-301-549/) says which parts of the standard a walk gives evidence for, and what a person still has to judge.
