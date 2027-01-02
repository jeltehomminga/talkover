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
- A web page: `talkover walk https://example.com`, or `localhost:3000` for a server on this Mac. It opens in Safari, which is stopped first, so ask before you do that on a simulator where someone filled in a page. The walk goes from the first to the last element of the page and leaves Safari's own buttons out.
- Exit 2 for a web page: nothing answers at that port, Safari could not get the page, or it did not load within 30 seconds, also when its HTML never ends. stderr says which. A page that the server answers with 404 is walked, and stderr says so.
- "Something of Safari is over the page" or "Something of iOS is over the page", with exit 1: an alert of the page, or a question such as the one for the location. Ask the user to answer it on the simulator, never answer it yourself, and walk again. An alert that comes while the page loads gives exit 2, "did not load within 30 seconds": look at a picture of the screen. An alert that comes back with the page: ask the user to open the page and close it, and walk without an address.
- **Before a walk of a page that is open in Safari, run no `tree` and no `audit` on it:** the page then loses its heading levels and says texts twice, until it is opened anew. A walk with the address opens it anew.
- Exit 2: Xcode or iOS older than 27.2, a simulator that is not booted, no `--udid` with several booted, or with none and no Android emulator, or no `--bundle-id` with none or several apps in front.
- Exit 2 with `iOS asks "Open in …?"`, after `--open`: ask the user to tap Open on the simulator, once for each app, and run the same command again. Exit 2 with "The link was not opened": no app takes that link. Exit 2 with "iOS did not open the link within 10 seconds, or its log did not say so": the link can be open all the same, for instance on an iOS later than 27.3 or right after the simulator started. Open it with `xcrun simctl openurl <udid> '<link>'`, look at a picture of the screen, and walk without `--open`. For a web address it is "iOS did not open the page in Safari within 10 seconds": open the page in the same way, and walk without an address.
- No `end` line and exit 1: the runner ended early. stderr names the log of xcodebuild.
- VoiceOver is off after every run, also after a stop. When stderr says `VoiceOver is still on`, tell the user.

## Read the lines

- `stayed`: VoiceOver stayed in place twice with the same words. That is mostly at the last element, but it can also get stuck in the middle of a screen, more often on screens that scroll. Look at the last picture and compare the steps with `talkover tree`, and walk again when elements are missing. Do that with most care when the list says `went no further`: the screen can have scrolled, or TalkOver could not see everything. `is at the last element` can be wrong too, such as in a list with rows, or on a screen that can scroll further.
- `page-end`: VoiceOver went through the whole web page. A walk of a page that ends with `stayed` did not get to the end: VoiceOver got stuck, so walk again. The exit code is 1 then.
- `heard` lines: what the app or the page said by itself. The list says `Said by itself:`.
- `repeat`: the same text came `--max-repeats` times more (2 by default) where nothing could tell a move. That is rare, because VoiceOver's own log mostly tells it. A list whose rows have the same words ends too early that way: walk again from the top with `--max-repeats 10`. Then the last row can come several times too.
- `steps` on the `end` line counts the stops without those that say `(the same again …)`.
- `silent`: `--max-silent` moves in a row (3 by default) gave no speech where nothing could tell a move.
- `"possiblyTruncated": true`: VoiceOver's own log had no answer, and the text is exactly 64 UTF-16 units long, where Apple cuts a text off. stderr says it when the whole log could not be read.
- `ring` is `null` after a scroll of a web page.
- `moved` is `null` when neither the screen nor VoiceOver's own log can tell. A `step` with `moved: null` and the same text as the line before has a `repeat` count.
- `stay` with other words than the line before: in an app a second element with the same frame (on a web page that is a `step`), or the same element read again with the hint about its actions.
- For a character of an icon font, VoiceOver says other words than the line has, such as "Unspeakable English text, Button".

## Other commands, only for iOS

- `talkover tree --udid <udid> --bundle-id <bundle-id> --out "$TMPDIR/tree.json"` dumps the accessibility tree as XCUITest sees it, as one long nested line. An element with an empty `label` there confirms a silent stop. The element of a stop is the one whose `frame` is the stop's `ring`, while the app is scrolled as it was at that stop. Its `identifier` is the `testID` in React Native and the `accessibilityIdentifier` in UIKit: search the code for it.
- `talkover audit` runs Apple's accessibility audit.
- `talkover turn` turns the simulator, which stays turned.

Their lines: https://jeltehomminga.github.io/talkover/json-output/. More of what can go wrong: https://jeltehomminga.github.io/talkover/limits/.
