# TalkOver on iOS: VoiceOver in the Simulator

What `SKILL.md` leaves out, for iOS only.

## Before a walk

1. `talkover doctor` checks the Mac, Xcode and the iOS runtime (27.2 or later), the simulator, the tools and the lock in a second or two, and changes nothing. TalkOver finds the one booted simulator by itself.
   - None is booted and one Android emulator runs: doctor checks that emulator, and a walk would go there too. Ask the user to boot a simulator first.
   - Several are booted: doctor lists them. Ask the user which one, add `--udid <udid>` to every command, and write that UDID in place of `booted` below.
2. `xcrun simctl launch booted <bundle-id>` starts an app that is installed. Then go to the screen to read, or let `--open <link>` open it.
3. To walk from the top, after the user's yes: `xcrun simctl terminate booted <bundle-id>`, and launch it again.

Runs on two simulators at once work.

## The walk

- A stop where VoiceOver says nothing takes about 9 seconds.
- The first run also builds the runner, for some seconds; stderr then says `Building the runner first, in <folder>.`
- Exit 2: Xcode or iOS older than 27.2, a simulator that is not booted, no `--udid` with several booted, or with none and no Android emulator, or no `--bundle-id` with none or several apps in front.
- Exit 2 with `iOS asks "Open in …?"`, after `--open`: ask the user to tap Open on the simulator, once for each app, and run the same command again. Exit 2 with "The link was not opened": no app takes that link. Exit 2 with "iOS did not open the link within 10 seconds, or its log did not say so": the link can be open all the same, for instance on an iOS later than 27.2 or right after the simulator started. Open it with `xcrun simctl openurl <udid> '<link>'`, look at a picture of the screen, and walk without `--open`.
- No `end` line and exit 1: the runner ended early. stderr names the log of xcodebuild.
- VoiceOver is off after every run, also after a stop. When stderr says `VoiceOver is still on`, tell the user.

## Read the lines

- `stayed`: VoiceOver stayed in place twice with the same words. That is mostly at the last element, but it can also get stuck in the middle of a screen, more often on screens that scroll. Compare the steps with `talkover tree`, and walk again when elements are missing.
- `repeat`: the same text came `--max-repeats` times more (2 by default) where the screen could not show a move. A list whose rows have the same words ends too early that way: walk again from the top with `--max-repeats 10`. Then the last row can come several times too.
- `steps` on the `end` line counts the stops without those that say `(the same again …)`.
- `silent`: `--max-silent` moves in a row (3 by default) gave no speech where the screen could not show a move.
- `"possiblyTruncated": true`: the text is exactly 64 UTF-16 units long, where VoiceOver sometimes cuts a text off.
- `moved` is `null` when the screen cannot show it, for instance after a scroll. A `step` with `moved: null` and the same text as the line before has a `repeat` count.
- `stay` with other words than the line before: a second element with the same frame, or the same element read again with the hint about its actions.
- For a character of an icon font, VoiceOver says other words than the line has, such as "Unspeakable English text, Button".

## Other commands, only for iOS

- `talkover tree --udid <udid> --bundle-id <bundle-id> --out "$TMPDIR/tree.json"` dumps the accessibility tree as XCUITest sees it, as one long nested line. An element with an empty `label` there confirms a silent stop. The element of a stop is the one whose `frame` is the stop's `ring`, while the app is scrolled as it was at that stop. Its `identifier` is the `testID` in React Native and the `accessibilityIdentifier` in UIKit: search the code for it.
- `talkover audit` runs Apple's accessibility audit.
- `talkover turn` turns the simulator, which stays turned.

Their lines: https://jeltehomminga.github.io/talkover/json-output/. More of what can go wrong: https://jeltehomminga.github.io/talkover/limits/.
