---
title: Limits
description: Where TalkOver runs, for apps and for web pages in Safari and Chrome, what has not been tried, where VoiceOver, TalkBack and the lines can mislead you, and what a run leaves behind.
---

TalkOver is young. This page says plainly what it cannot do, what has not been tried yet, and where its lines can mislead you.

## Where it runs

TalkOver runs on a Mac only: a walk on iOS needs Xcode, and the script for Android uses tools of macOS. `talkover diff` needs only zsh and jq, and no simulator, emulator, Xcode or Android SDK. It was not tried on Linux.

| Subject | iOS | Android |
|---|---|---|
| Runs on | The iOS Simulator, not a real iPhone or iPad | An emulator. A phone may work, but none was tried |
| Needs | Xcode 27.2 or later, and iOS 27.2 or later | The Android SDK, a JDK 17 or later, Android 12 or later and Google's TalkBack |
| Web pages | In Safari | In Chrome. No browser on the desktop, on either |
| Tried on | Xcode 27.2 and 27.3, with iOS 27.2, and Xcode 27.3 with iOS 27.3, on macOS 27.0 and 27.2. The iPhone 18 Pro simulator only, upright | Android 17 with TalkBack 17.0 only, on the emulator of a Pixel 9, upright and turned |
| Not tried | An iPad. A web page on a turned screen or in dark mode | An older Android, the TalkBack of a maker such as Samsung, a tablet or a fold. A web page in another Chrome than 149, or with frames, or on a turned screen |
| Commands | All | `walk`, `doctor` and `diff`. `audit`, `tree` and `turn` are for iOS only, because they come from Apple's XCUITest |
| [GitHub Action](/talkover/recipes/ci/) | Yes, for an app. It does not take the address of a web page | No: GitHub's Apple silicon Macs cannot run an Android emulator. Walk on your own Mac, and compare with `talkover diff` |

- **On iOS, `run.sh` refuses older versions.** On iOS 27.0, VoiceOver breaks after it was turned off and on, and every walk does that; 27.1 was never tried. The oldest version is one variable at the top of `ios/run.sh`.
- **On iOS, the ring is found only at 3 pixels per point.** On a screen with another scale, or on a turned screen, `ring` and `moved` are always `null`. The walk then goes by the words alone.
- **On iOS, `walk --open` reads the simulator's log** to see whether iOS opened the link or asks "Open in …?". Apple does not document those messages, and they were seen on iOS 27.2 and 27.3. When a later iOS words them in another way, `--open` with a link of an app ends with exit code 2 and makes no walk; walks without it go on as before. For a web address, TalkOver waits 10 seconds and looks whether Safari is in front: then it walks all the same, and stderr says so. On a simulator that has been on for days, reading that log can take half a minute before the link of an app is opened, and stderr says so. For a web address it is not read back that far; when such a question is still up, the walk of the page ends with an error that says so. Right after a simulator starts, the message can be missing too. Then open the link with `xcrun simctl openurl booted '<link>'`, and walk without `--open`. One case could then go unseen: a question from an earlier link that nobody answered.
- **On Android 12 to 16 you get a message**, and the walk goes on. Older versions are refused. More: [what was tried on Android](/talkover/android/#what-was-tried).

## While it runs

- **The screen reader speaks aloud** during a walk. With the Mac's sound muted you hear nothing, and the walk gives the same text. On Android, `--silent` leaves the voice out.
- **One run per simulator or emulator.** A second run on the same one waits up to 5 seconds, then is refused. Runs on two simulators at the same time work.
- **Nothing else may drive the simulator or the emulator.** On iOS, run no other UI test on it during a run, and no tool that can restart `testmanagerd`, such as `axe describe-ui`. On Android, run nothing that reads the screen through UiAutomation, such as `uiautomator`, Appium or Maestro: that turns TalkBack off, and the walk ends with an error.
- **Keep the caller alive.** A run stops when the process that started `run.sh` ends.
- **A walk on Android changes settings of the device**, such as the speech engine, and [puts them back](/talkover/android/#what-it-changes-on-the-device-and-puts-back).
- **An audit shows your app with other text sizes for a moment**, during `dynamicType` and `textClipped`. The simulator's own setting does not change.

## What VoiceOver can get wrong

This part is about iOS.

- **A text can be cut at 64 characters**, but only when [VoiceOver's own log](/talkover/how-it-works/#voiceovers-own-log) has no answer. Apple's call cuts there, counted in UTF-16 units, often in the middle of a word. TalkOver then marks every text of exactly that length with `"possiblyTruncated":true`. Part of the label, the role or the hint may be missing from such a text.
- **VoiceOver's own log is Apple's debug text, with no promise.** A later iOS can word it in another way. Then a walk goes on with what Apple's call gives: texts cut at 64 characters, `moved` from the pictures alone, and no `heard` lines. stderr says so once.
- **VoiceOver can get stuck.** Now and then it stays in one place in the middle of a screen, also on the second try. The walk then ends with `stayed` and exit code 0, just like a normal end. It was seen more often on screens that scroll, and why it happens is not known. Turning VoiceOver off and on nearly always cures it, and every walk does that first, but that is no guarantee. In a terminal, and with `--text`, the end of a walk links to this page when it may have ended too early, such as after a scroll. But TalkOver does not always see it. VoiceOver can get stuck before the first scroll, with only elements after it that are not on the screen yet, or that TalkOver leaves out, such as the rows of a native list. Then the list says that VoiceOver is at the last element, and it is not. Compare the steps with the tree, and walk again when elements are missing.
- **A walk can begin after the first element.** Now and then it began at a later one, such as the title under a row of buttons, with exit code 0. With 0.10.1 this was seen once in 8 walks; the cause of that one is not known. One way it happens is an app that shows elements late: those that come above the title seconds after VoiceOver went on, when the walk has already taken the title for the start. The walk cannot see those, and does not name them. For others, it looks in the app's tree for elements above its first stop. When there are some, it moves back once more, and names what is still missed in [`notReached`](/talkover/json-output/#end-of-a-walk) on the `end` line. It looks below its last stop in the same way, but on a screen that scrolled it often finds nothing there: a stop from before the scroll can have been at the same place. It leaves out what it is not sure of, so a walk without `notReached` can still have missed something.
- **Equal neighbours, in a list that scrolls or without a ring.** Only when VoiceOver's own log has no answer. When VoiceOver scrolls, or when the stops have no `ring`, `moved` can then be `null`, and two neighbours with the same words count as a repeat. The walk can end there with `repeat`, before the last element. [`notReached`](/talkover/json-output/#end-of-a-walk) does not name what comes after, because without the last `ring` that side stays empty. A higher `--max-repeats` helps.
- **In an app, two elements with the same frame** look like one element read twice. The second comes as a `stay` line, and `steps` is one too low. An element with custom actions does this: VoiceOver reads it a second time, with the hint about its actions.
- **Something that moves all the time**, such as a spinner, makes it hard to see that VoiceOver stayed. The last element then mostly comes back as steps with `repeat`.
- **A silent element takes about 9 seconds.** Apple's call waits that long before it gives up, and it has no option for that.
- **Large Cursor**, in the settings of VoiceOver, draws a wider ring, which the runner does not find. This was read in iOS, not tried.

## Web pages in Safari

For Chrome, see [what TalkBack can get wrong](#what-talkback-can-get-wrong). For both, a walk goes from one element to the next, and not by headings or links, as [many people do](/talkover/web-pages/#what-a-walk-does-not-tell).

- **Only Safari is known.** Another browser is walked as any app, with its own buttons. So is a web page inside an app.
- **Safari is stopped before a web page is opened in it.** Its tabs stay, but what someone typed into a page on that simulator can be gone.
- **`talkover tree` and `talkover audit` spoil the words of a page that is open in Safari.** VoiceOver then says its texts twice and leaves the levels of the headings out, until the page is opened anew. So run them after a walk, or walk with the address. A tool that reads the screen, such as Xcode's Accessibility Inspector, probably does the same; that was not tried.
- **Whether a page is there is read in WebKit's log**, which Apple does not document either. When the log says nothing that TalkOver knows, the walk starts all the same, and stderr says so.
- **A walk that ends with `stayed` did not get to the end of the page.** VoiceOver got stuck, and the list says so. Walk again. `page-end` is the only whole one. The exit code is 1, and stderr says so too.
- **An alert of the page, or a question of Safari or of iOS, ends the walk** with an error, because VoiceOver goes into it and does not come to the rest of the page. Its words can be the last stops in the list. [What to do then](/talkover/web-pages/#what-can-go-wrong).
- **A page whose HTML never ends is refused** after 30 seconds, as one that did not load. Safari itself takes such a page away after about a minute.
- **A PDF has no stops.** VoiceOver in the simulator goes past its text, so the walk ends with an error: VoiceOver finds nothing on the page. Tried with one PDF, on iOS 27.3.
- **A page that fills itself after it has loaded can be walked too early.** TalkOver waits until the page has loaded and the screen stood still for a second and a half, not longer.
- **`ring` is `null` after a scroll**, and when something else on the page changed, such as a picture that moves. VoiceOver often draws no ring then, or draws it at the old place.

## What TalkBack can get wrong

This part is about Android. [What can go wrong](/talkover/android/#what-can-go-wrong) has the details.

- **A place in a list, such as "4 of 28", can be missing.** Some lists give a row its place only when TalkBack was on before the row was drawn, and a walk turns TalkBack on while your app is open. Turn TalkBack on yourself, open your app again and walk, before you call it a mistake.
- **The words depend on where TalkBack comes from**, as for a person: "In list" is said only on the way into a list.
- **A walk can go past an element in the middle** and still end with `stayed` and exit code 0. `notReached` names it in `between` only when that is sure, and not when something moved or a stop has no `ring`. Compare the list with the screen, and walk again.
- **On a web page in Chrome**, TalkOver does not know what the server answered: a page of your own for 404 is walked as any other. Chrome's own page for an error ends with exit code 2.
- **A page on your Mac that gets its data from a second port** is walked without that data, and nothing says so: only the port in the address goes to the emulator. [What to do](/talkover/web-pages/#a-page-on-your-own-mac).
- **A picture without `alt` on a web page** is no stop for TalkBack in Chrome, so the list does not show that something is missing there.
- **A walk can end too early** in a list whose rows come round again, or on a screen that TalkBack reads in another order than the app built it.
- **On a very slow device**, a hint can be missing, and now and then the name of an element, or they come in the next line, or the walk ends with an error. A message on stderr names most words that came too late for their line. Walk again before you call a missing name or hint a mistake.
- **Something that comes over your app or your page**, such as a question for a permission, ends the walk with an error. On a web page an alert does so too. An alert of your app itself is walked as a part of it.

## What the lines cannot tell

On both, `utterance` is text and not a recording, and **TalkOver reports and does not judge.** It never says whether a screen is accessible. What the words mean for the people who use your app or page is up to you, or to the tool that reads the lines. On Android, no text is cut off, and Android itself says where TalkBack is. A button with only an icon from an icon font, and no label, comes back there too as the font's own character. The rest of this list is about iOS:

- **`ring` is `null`** when the Caption Panel covers its lower side, when it is not clear which shape is VoiceOver's, when VoiceOver draws no ring, when three or four sides of the element's frame end between two pixels, or one does and the element is as black as the ring, on a screen that is not 3 pixels per point or is turned, or after a scroll of a web page.
- **A border of an app can be taken for the ring** when it comes up while VoiceOver walks, is 2 points thick in the color of the ring, and has two sides exactly on half a pixel. This was seen in drawn pictures only.
- **Apple does not say which element VoiceOver is on.** `hasFocus` in the tree does not follow VoiceOver: it stays `false` for every element. The frame in `ring` is the way to find the element in the tree.
- **`utterance` is the text that Apple's call returns, not the sound.** Mostly they are the same words, but not always. A button that shows only an icon from an icon font, and has no label, comes back as the font's own character followed by `Button`, such as U+F5F6 for Ionicons' `trash-outline` icon, while VoiceOver says "Unspeakable English text, Button". So a private-use character (U+E000 to U+F8FF, or from U+F0000 on) in `utterance` is an element without a name, and the words a listener hears are not in the line. The list in a terminal and that of `--text` write the character out, as `(icon U+F5F6)`; what a listener hears is not in it either. Heard on one icon so far.
- **The tree has no headings.** A text with the header trait is a `staticText`, and on Flutter an `other`. The tree has no other traits either, no custom actions, and no difference between a group and a plain element: both are `other`. XCUITest does not give them.

## What stays behind

After every command, VoiceOver is off, also when it was on before, and TalkBack is as it was before. What stays:

- on the simulator, the app `dev.talkover.runner.xctrunner`; on Android, the app `dev.talkover.helper`, switched off, which `adb -s <serial> uninstall dev.talkover.helper` takes away;
- after a walk of a web page on Android, one tab in Chrome, which the next walk uses again;
- on iOS, the log of xcodebuild, in a temp folder. Its path is on stderr at every run when stderr is not a terminal, and in a terminal only when the runner is built, a run fails or VoiceOver stays on. On Android, a log stays only when a run fails, and stderr has its path;
- an empty lock file per simulator or Android device, in the folder that `getconf DARWIN_USER_CACHE_DIR` names;
- the build of the runner, about 60 MB, and a small one of Android's helper: in a clone in `ios/build/` and `android/build/`, which are not in git; in an install (Homebrew, `install.sh`) in a folder under `$(getconf DARWIN_USER_CACHE_DIR)talkover`, one for each install; delete the folder of a version you removed; with npm in `~/Library/Caches/talkover`, one folder for each Xcode and TalkOver version, and one for Android's helper for each TalkOver version, which `npx talkover cache clear` removes;
- with `--pictures`, the pictures;
- after an audit, two models of Apple on the simulator, 42 MB;
- after a turn, the simulator stays turned.

On iOS, after a `kill -9` of `run.sh`, the rest of its temp folder stays as well, with `out.jsonl`, which holds the lines, and on a walk `voice.ndjson`, which holds what VoiceOver said. And when the runner or xcodebuild ends together with that `kill -9`, VoiceOver stays on. The next walk turns it off and on again before it starts. After a walk with `--captions`, the Caption Panel can stay on too: [how to turn it off](/talkover/how-it-works/#the-caption-panel).

On Android, the device puts its settings back itself, also after a `kill -9` of `run.sh`. It cannot when the device goes down in the middle, or when Android stops everything that came through `adb`: run `npx talkover doctor --udid <serial>` then. After a `kill -9` in a walk of a page on your Mac, the port still goes to the device: `adb -s <serial> reverse --remove tcp:3000` takes it away, and so does a restart of the emulator.
