---
title: Transcripts
description: Five real walks as TalkOver prints them in a terminal, four with VoiceOver and one with TalkBack, from Apple's Settings app to a screen with mistakes in both voices.
---

Five real walks, four with VoiceOver and one with TalkBack, so that you can read what TalkOver gives you before you run it. Each list is what a terminal shows for the JSON lines of that walk, and TalkOver's own code made it: no line is written by hand. The JSON lines are in the repo, one folder per walk.

The four with VoiceOver ran on an iPhone 18 Pro simulator with iOS 27.2, the one [with TalkBack](#the-same-screen-with-mistakes-with-talkback) on an emulator with Android 17. The sentence at the end of a list is new in TalkOver 0.10.1. An icon's character is written out here as later versions do.

## Settings

Apple's Settings app, walked on 16 December 2026 with Xcode 27.2 and `talkover walk --max-moves 12 --pause 7`.

```text
1. Settings Heading
2. Apple Account , Sign in to access your iCloud data, the App Stor (may be cut off)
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
The walk ended: it made all the moves it was allowed (limit). The screen may go on.
```

- **Stop 2 is cut off.** The text that a test gets ends at "App Stor". VoiceOver itself says all of it: "Apple Account, Sign in to access your iCloud data, the App Store, Apple services, and more".
- **It ended at a limit**, the 12 moves that were asked for.

You can [hear this walk](/talkover/#what-voiceover-said-in-settings). Its lines are in [`examples/settings/`](https://github.com/jeltehomminga/talkover/blob/main/examples/settings/lines.jsonl).

## A React Native screen

A basket in a small Expo app, made for this page: [`App.js`](https://github.com/jeltehomminga/talkover/blob/main/examples/react-native/App.js). Walked on 21 December 2026 with Xcode 27.3, Expo SDK 58 and `talkover walk --pause 3`.

```text
1. Basket Heading
2. Remove milk Button
3. Milk
4. Remove bread Button
5. Bread
6. Voucher code Voucher code Text field Double tap to edit.
7. Gift wrap
8. Gift wrap Switch button off Double tap to toggle setting.
9. Pay 4.20 euros Button
The walk ended: VoiceOver did not move on, so it is at the last element or got stuck before it (stayed).
On a screen that scrolls, a walk can end before the last element. That is a known limit: https://jeltehomminga.github.io/talkover/limits/#what-voiceover-can-get-wrong
```

- **The button comes before the name.** On the screen, "Milk" is on the left and its button on the right. VoiceOver reads "Remove milk" first. The button is taller than the name, so it starts higher on the screen.
- **"Gift wrap" comes twice**: as the text, and as the label of the switch next to it.
- **"Voucher code" is said twice** at stop 6: the label of the field and its placeholder are the same words.
- **It ended at the last element.** VoiceOver stayed on "Pay 4.20 euros", which is how most walks end.

In a recording of this walk, the hints of stops 6 and 8 ("Double tap to …") were not heard in full: the next move came before VoiceOver was done. The lines have them. The rest was heard as it is written. The lines are in [`examples/react-native/`](https://github.com/jeltehomminga/talkover/blob/main/examples/react-native/lines.jsonl).

## The same screen, with mistakes

The same basket, with mistakes made on purpose. Walked on 21 December 2026 with Xcode 27.3 and `talkover walk --pause 5`.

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

- **Stop 2 is silent.** It is an image without a label. Someone who listens hears nothing there.
- **Stop 3 is a button that shows only an icon**, a trash can from an icon font, without a label. The JSON line holds the font's own character, and the list writes it out. VoiceOver says other words there: "Unspeakable English text, Button".
- **Stop 4 never says "Button".** It is a `Pressable` without `accessibilityRole`.
- **Stop 5 has a code name as its label.** The button shows "Pay 4.20 euros".
- **Stop 6 is long and not cut.** It has 72 characters. VoiceOver cuts some texts at 64, as in Settings, and not others; why is not known.

At the other stops, a recording of this walk has the words of the lines. The lines are in [`examples/react-native-problems/`](https://github.com/jeltehomminga/talkover/blob/main/examples/react-native-problems/lines.jsonl).

## The same screen, with mistakes, with TalkBack

The same screen in the app for Android, walked on 23 December 2026 with TalkOver 0.13.0, Android 17, TalkBack 17.0.0 and `talkover walk --pause 5`. The picture on it is another one, also without a label.

```text
1. Basket. Heading
2. Unlabelled. Image
3. (icon U+F5F2). Button. Double-tap to activate
4. Add to basket. Double-tap to activate
5. btn_pay. Button. Double-tap to activate
6. Delivery, tomorrow between eight and twelve. Button. Opens the other times. Double-tap to activate
The walk ended: TalkBack did not go on, so it is at the last element (stayed).
```

The mistakes are the same, and the words are not:

| Mistake | VoiceOver said | TalkBack said |
|---|---|---|
| An image without a label | nothing | `Unlabelled. Image` |
| A button with only an icon, without a label | the icon's character, then `Button` | the icon's character, then `. Button. Double-tap to activate` |
| A `Pressable` without a role | `Add to basket` | `Add to basket. Double-tap to activate` |
| A code name as the label | `btn_pay Button` | `btn_pay. Button. Double-tap to activate` |

- **TalkBack says that the image has no label.** VoiceOver says nothing there.
- **"Add to basket" is no button in either.** TalkBack does add "Double-tap to activate", so a listener hears that it does something. With VoiceOver nothing tells them.
- **TalkBack adds a hint of its own**, "Double-tap to activate", at everything that can be tapped here. It is a text apart: in the JSON lines, `texts` has each one.
- **The repairs that we advise are the same for both**: an `alt` on the image, `accessibilityLabel` on the icon button, `accessibilityRole="button"`, and the code name in `testID`.

The lines are in [`examples/react-native-problems-android/`](https://github.com/jeltehomminga/talkover/blob/main/examples/react-native-problems-android/lines.jsonl), with what is different in the app for Android.

## A walk that ended early

A list of eight orders in the same app. Each order is a tall card, and each card is a button with the label "View order". Walked on 21 December 2026 with Xcode 27.3 and `talkover walk --pause 4`.

```text
1. Orders Heading
2. View order Button
3. View order Button (the same again: maybe the same element)
4. View order Button (the same again: maybe the same element)
The walk ended: the same words came again and again, and the screen did not show whether VoiceOver moved (repeat).
On a screen that scrolls, a walk can end before the last element. That is a known limit: https://jeltehomminga.github.io/talkover/limits/#what-voiceover-can-get-wrong
```

- **It ended at the third of eight cards**, although VoiceOver could go on. VoiceOver scrolled at every next card, so the screenshots could not show whether it had moved, and the words were the same each time. After two repeats TalkOver stops. That is [a known limit](/talkover/limits/#what-voiceover-can-get-wrong) on screens that scroll.
- **More repeats help.** With `--max-repeats 10` a walk of the same screen went on past this point.
- **The same words at every card are a finding of their own**: someone who listens cannot tell which order they are on.

A recording of this walk has the words of the lines. The lines are in [`examples/ended-early/`](https://github.com/jeltehomminga/talkover/blob/main/examples/ended-early/lines.jsonl).

TalkOver reports and does not judge. What the words mean for the people who use an app is for you to decide.
