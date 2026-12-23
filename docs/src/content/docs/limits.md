---
title: Limits
description: Where TalkOver runs, what has not been tried, where VoiceOver and the lines can mislead you, and what a run leaves behind.
---

TalkOver is young. This page says plainly what it cannot do, what has not been tried yet, and where its lines can mislead you.

## Where it runs

- **The iOS Simulator.** Not a real iPhone or iPad.
- **An Android emulator, early.** With real TalkBack. Tried on Android 17 only, and on no phone. The rest of this page is about iOS: [the page on Android](/talkover/android/) has its own limits.
- **macOS only.** A walk on iOS needs Xcode, and the script for Android uses tools of macOS.
- **Xcode 27.2 or later, and a simulator with iOS 27.2 or later.** `run.sh` refuses older versions: on iOS 27.0, VoiceOver breaks after it was turned off and on, and every walk does that; 27.1 was never tried. Tried on Xcode 27.2 and 27.3, with iOS 27.2, on macOS 27.0 and 27.2; iOS 27.3 not yet. The oldest version is one variable at the top of `ios/run.sh`.
- **Tried on the iPhone 18 Pro simulator only, upright.**
- **The ring is found only at 3 pixels per point.** On a screen with another scale, or on a turned screen, `ring` and `moved` are always `null`. The walk then goes by the words alone.

## While it runs

- **VoiceOver speaks aloud** during a walk. With the Mac's sound muted you hear nothing, and the walk gives the same text.
- **One run per simulator.** A second run on the same simulator waits up to 5 seconds, then is refused. Runs on two simulators at the same time work.
- **Nothing else may drive the simulator.** Run no other UI test on it during a run, and no tool that can restart `testmanagerd`, such as `axe describe-ui`.
- **Keep the caller alive.** A run stops when the process that started `run.sh` ends.
- **An audit shows your app with other text sizes for a moment**, during `dynamicType` and `textClipped`. The simulator's own setting does not change.

## What VoiceOver can get wrong

- **A text can be cut at 64 characters**, counted in UTF-16 units, often in the middle of a word. Not every long text is cut, and why some are is not known. TalkOver marks every text of exactly that length with `"possiblyTruncated":true`. Part of the label, the role or the hint may be missing from such a text.
- **VoiceOver can get stuck.** Now and then it stays in one place in the middle of a screen, also on the second try. The walk then ends with `stayed` and exit code 0, just like a normal end. It was seen more often on screens that scroll, and why it happens is not known. Turning VoiceOver off and on nearly always cures it, and every walk does that first, but that is no guarantee. In a terminal, the end of a walk names this limit. Compare the steps with the tree, and walk again when elements are missing.
- **A walk can begin after the first element.** Now and then it began at a later one, such as the title under a row of buttons, with exit code 0. With 0.10.1 this was seen once in 8 walks; the cause of that one is not known. One way it happens is an app that shows elements late: those that come above the title seconds after VoiceOver went on, when the walk has already taken the title for the start. The walk cannot see those, and does not name them. For others, it looks in the app's tree for elements above its first stop. When there are some, it moves back once more, and names what is still missed in [`notReached`](/talkover/json-output/#end-of-a-walk) on the `end` line. It looks below its last stop in the same way, but on a screen that scrolled it often finds nothing there: a stop from before the scroll can have been at the same place. It leaves out what it is not sure of, so a walk without `notReached` can still have missed something.
- **Equal neighbours, in a list that scrolls or without a ring.** When VoiceOver scrolls, or when the stops have no `ring`, `moved` can be `null`, and then two neighbours with the same words count as a repeat. The walk can end there with `repeat`, before the last element. [`notReached`](/talkover/json-output/#end-of-a-walk) does not name what comes after, because without the last `ring` that side stays empty. A higher `--max-repeats` helps.
- **Two elements with the same frame** look like one element read twice. The second comes as a `stay` line, and `steps` is one too low. An element with custom actions does this: VoiceOver reads it a second time, with the hint about its actions.
- **Something that moves all the time**, such as a spinner, makes it hard to see that VoiceOver stayed. The last element then mostly comes back as steps with `repeat`.
- **A silent element takes about 9 seconds.** Apple's call waits that long before it gives up, and it has no option for that.
- **Large Cursor**, in the settings of VoiceOver, draws a wider ring, which the runner does not find. This was read in iOS, not tried.

## What the lines cannot tell

- **`ring` is `null`** when the Caption Panel covers its lower side, when it is not clear which shape is VoiceOver's, when VoiceOver draws no ring, when three or four sides of the element's frame end between two pixels, or one does and the element is as black as the ring, or on a screen that is not 3 pixels per point or is turned.
- **A border of an app can be taken for the ring** when it comes up while VoiceOver walks, is 2 points thick in the color of the ring, and has two sides exactly on half a pixel. This was seen in drawn pictures only.
- **Apple does not say which element VoiceOver is on.** `hasFocus` in the tree does not follow VoiceOver: it stays `false` for every element. The frame in `ring` is the way to find the element in the tree.
- **`utterance` is the text that Apple's call returns, not the sound.** Mostly they are the same words, but not always. A button that shows only an icon from an icon font, and has no label, comes back as the font's own character followed by `Button`, such as U+F5F6 for Ionicons' `trash-outline` icon, while VoiceOver says "Unspeakable English text, Button". So a private-use character (U+E000 to U+F8FF, or from U+F0000 on) in `utterance` is an element without a name, and the words a listener hears are not in the line. In a terminal, such a stop gets a note. Heard on one icon so far.
- **The tree has no headings.** A text with the header trait is a `staticText`, and on Flutter an `other`. The tree has no other traits either, no custom actions, and no difference between a group and a plain element: both are `other`. XCUITest does not give them.
- **TalkOver reports and does not judge.** It never says whether a screen is accessible. What the words mean for the people who use your app is up to you, or to the tool that reads the lines.

## What stays behind

VoiceOver is off after every command, also when it was on before. What stays:

- the app `dev.talkover.runner.xctrunner` on the simulator;
- the log of xcodebuild, in a temp folder. Its path is on stderr at every run when stderr is not a terminal, and in a terminal only when the runner is built, a run fails or VoiceOver stays on;
- an empty lock file per simulator, in the folder that `getconf DARWIN_USER_CACHE_DIR` names;
- the build of the runner: in a clone in `ios/build/`, which is not in git; in an install (Homebrew, `install.sh`) in a folder under `$(getconf DARWIN_USER_CACHE_DIR)talkover`, one for each install, about 60 MB, and a small one for Android's helper; delete the folder of a version you removed; with npm in `~/Library/Caches/talkover`, one folder for each Xcode and TalkOver version, and one for Android's helper for each TalkOver version, which `npx talkover cache clear` removes;
- with `--pictures`, the pictures;
- after an audit, two models of Apple on the simulator, 42 MB;
- after a turn, the simulator stays turned.

After a `kill -9` of `run.sh`, the rest of its temp folder stays as well, with `out.jsonl`, which holds the lines. And when the runner or xcodebuild ends together with that `kill -9`, VoiceOver stays on. The next walk turns it off and on again before it starts.
