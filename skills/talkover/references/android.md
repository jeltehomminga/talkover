# TalkOver on Android: TalkBack on an emulator

What `SKILL.md` leaves out, for Android only. TalkOver was tried on Android 17 only, and on no phone. A walk there needs TalkOver 0.13.0 or later (`talkover --version`; 0.12.0 can do it too, but needs `--udid` or `--android` on every command), the Android SDK and a JDK 17 or later, and no Xcode.

## Which device

- A simulator is booted too, or several emulators run: give every `doctor` and `walk` the option `--udid <serial>`, with the serial that `adb devices` shows. `adb` is in the folder `platform-tools` of the Android SDK.
- TalkOver never takes a phone by itself: that needs its serial, or `--android` when it is the one device connected. A serial that does not start with `emulator-` has to be connected, or needs `--android` too.

## Before a walk

1. Ask the user which emulator to use, and whether you may walk it, also when TalkOver finds it by itself. Say what a walk does there: TalkBack is on and speaks aloud (`--silent` leaves the voice out), and a small helper app is installed and is the device's speech engine until the walk ends. Then the settings go back as they were; the helper stays installed, switched off.
2. `talkover doctor` says what is missing. When it talks about Xcode, a simulator is booted, no emulator runs, or `adb` was not found: `talkover doctor --android` says which. With more than one device, add `--udid <serial>`. When an earlier walk was broken off, it also puts the device's settings back.
3. The app must be open on the screen to read, with the screen on and unlocked. `--open <link>` opens a screen that has a link. More ways: `references/journey.md`. To walk from the top, after the user's yes: `adb -s <serial> shell am force-stop <package>`, and open it again.

## A web page

- `talkover walk https://example.com` or `talkover walk localhost:3000` opens the page in Chrome and walks only the page, at most 500 moves. Put quotes around an address with `?` or `&`. Needs a TalkOver whose `talkover walk --help` names `<address>`.
- Exit 2 with "Chrome shows its first screen": its buttons accept Chrome's terms. Ask the user to tap "Stay signed out" on the emulator, once. Never tap it yourself.
- Exit 2 with "Nothing answers at http://localhost:3000 on this Mac": start the server of the page first. With "Chrome could not get the page": the reason is in brackets. With "did not load within 30 seconds": walk again, or look at the server.
- "Something of Chrome is over the page", with exit 1, or "Chrome asks something over the page", with exit 2: an alert of the page or a question of Chrome, whose words are in the message. Ask the user to answer it, never answer it yourself, and walk again. When it comes back with the page, ask the user to open the page and close it, and walk without an address.
- A page that asks another port of the Mac for its data needs `adb -s <serial> reverse tcp:4000 tcp:4000` first.
- A page that the server sends with an error, such as its own page for 404, is walked like any other, with exit 0 and no warning: check that the first stops are the page you meant.
- `page-end`: TalkBack got to the end of the page; look at `notReached` too. `limit`: the page may go on, so take more `--max-steps`. `stayed`, with exit 1: TalkBack did not get to the end, so walk again.
- A `heard` line is what the page said by itself, such as a live region, during the stop before it.

## The walk

- The first run says `Building the helper first, in <folder>.` and installs it. A silent stop takes a few seconds, but up to about 15 when the app gives the element words that TalkBack does not say.
- Exit 2 with "The link was not opened": no app takes that link, or the app is not installed. stderr has Android's own words. With "Several apps can open the link": add `--bundle-id <package>`. With "did not give it the link": stderr has the command that stops the app; it loses its state, so ask the user first.
- `audit`, `tree`, `turn`, `--max-repeats` and `--max-silent` do not exist.
- No `end` line and exit 1: the walk did not start. stderr says why, and there is no log of xcodebuild.
- "TalkBack left the first element by itself" or "Android took a swipe for a touch": the device is slow. Walk again when it is less busy.
- "something else is over it": a question or another app covers the app. Ask the user to close it, and walk again. "… does not run any more": the app crashed or was stopped. Tell the user, and have it opened again on the right screen before you walk again.
- "TalkBack did not come on within 90 seconds" or "The helper did not come on within 60 seconds", on stderr and without any line: the device is slow, or a program such as `uiautomator`, Appium or Maestro turned it off. Ask the user whether one runs, and to stop it. Otherwise walk again when the Mac is less busy. After a second failure, stop, and tell the user what stderr says.
- After a run, TalkBack and the speech engine are as they were before. When stderr says that the settings did not go back, tell the user, and run `talkover doctor --udid <serial>`.

## Read the lines

- A walk ends only with `stayed`, `limit` or `error`, and on a web page also with `page-end`. After `stayed`, compare the steps with a screenshot from `--pictures`.
- `notReached` can also name groups and elements that are partly off the screen. Look at the screen before you say that TalkBack missed one.
- `notReached` can have `between`: elements between the first and the last stop, or beside one of them, that TalkBack was not on. Name them and walk again. It holds only what is sure, and nothing after a scroll, so look at the screen too.
- `utterance` has all texts of a stop, with `. ` between them, and `texts` has each on its own.
- No text is cut off, so `possiblyTruncated` is always `false`, and `moved` is never `null`. `ring` is in dp, and can be `null` on a web page.
- A second element with the same frame is a `step` of its own. One `stay` line before the end is normal.
- The words depend on where TalkBack comes from: "In list" on the way into a list, "Out of list" on the way out.

Not a mistake in the app, or not yet:

- On a busy machine the name of an element or a hint can be missing, or now and then stand in the next line, while the walk ends as normal with exit 0. `(name not heard: walk again)` in the list, `"nameNotHeard": true` in the lines, says that the app has words there: walk again, and when it comes back each time, tell the user that TalkBack does not say those words. Read stderr after every walk too: `After step 7 TalkBack also said "Double-tap to toggle", too late for its line. No line has these words.` means that TalkBack did say them. Walk again before you call an element unlabelled or a hint missing.
- A row can lack its place in the list, such as "4 of 28", because TalkBack came on after the app drew the row. To be sure, ask the user to turn TalkBack on, open the app again, and walk.

More: https://jeltehomminga.github.io/talkover/android/.
