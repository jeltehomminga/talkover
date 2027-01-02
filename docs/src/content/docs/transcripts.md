---
title: Transcripts
description: Seven real walks as TalkOver prints them in a terminal, five with VoiceOver and two with TalkBack, from Apple's Settings app to an app and a web page with the same mistakes.
---

Seven real walks, so that you can read what TalkOver gives you before you run it: five with VoiceOver and two with TalkBack, five of apps and two of [a web page](#a-web-page-with-the-same-mistakes). Each list is what a terminal shows for the JSON lines of that walk, and TalkOver's own code made it: no line is written by hand. The JSON lines are in the repo.

Those with VoiceOver ran on an iPhone 18 Pro simulator with iOS 27.2, those with TalkBack on an emulator of a Pixel 9 with Android 17. The walks of apps are from December 2026, those of the web page from January 2027. The lists were made again from their lines, with the words that TalkOver prints now.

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

- **Stop 2 is cut off,** because this walk is of an early version, 0.6.0. Since 0.16.0, TalkOver has the whole text. Here it ends at "App Stor". VoiceOver itself says all of it: "Apple Account, Sign in to access your iCloud data, the App Store, Apple services, and more".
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
The walk is done: VoiceOver is at the last element (stayed).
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
The walk is done: VoiceOver is at the last element (stayed).
```

- **Stop 2 is silent.** It is an image without a label. Someone who listens hears nothing there.
- **Stop 3 is a button that shows only an icon**, a trash can from an icon font, without a label. The JSON line holds the font's own character, and the list writes it out. VoiceOver says other words there: "Unspeakable English text, Button".
- **Stop 4 never says "Button".** It is a `Pressable` without `accessibilityRole`.
- **Stop 5 has a code name as its label.** The button shows "Pay 4.20 euros".
- **Stop 6 is long and not cut.** It has 72 characters. Apple's call cuts some texts at 64, as in Settings, and not others. Today TalkOver takes the whole text from VoiceOver's own log.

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
The walk is done: TalkBack is at the last element (stayed).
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

## A web page with the same mistakes

The same basket as [a web page](https://github.com/jeltehomminga/talkover/blob/main/examples/web/problems.html), with the four mistakes of the app, and two that only the web has. Served from the same Mac, and walked on 2 January 2027 with both screen readers.

### With VoiceOver, in Safari

`npx talkover walk localhost:8125/problems.html`, with Xcode 27.3 and Safari 27.2.

```text
1. Basket Heading level 1 main, Landmark
2.   Image
3. Button
4. Add to basket
5. btn_pay Button
6. Delivery
7. Your street Text field end, main Double tap to edit.
The walk is done: VoiceOver is at the last element of the page (page-end).
```

### With TalkBack, in Chrome

The same command, with Chrome 149 and TalkBack 17.0.0.

```text
1. Basket with mistakes. Webview
2. Basket. heading 1
3. Button. Double-tap to activate
4. Add to basket. Double-tap to activate
5. btn_pay. Button. Double-tap to activate
6. Delivery
7. Your street 
8. Edit box. Double-tap to edit text. Actions available, use Tap with 3 fingers to view
   In the same place: No next focusable item
The walk is done: TalkBack is at the last element of the page (page-end).
```

### What they said at each mistake

| Mistake | VoiceOver said | TalkBack said |
|---|---|---|
| An `<img>` without `alt` | `Image` | No stop |
| A `<button>` with only an icon, without a label | `Button` | `Button. Double-tap to activate` |
| A `<div>` with a click, and no role | `Add to basket` | `Add to basket. Double-tap to activate` |
| A code name as the label | `btn_pay Button` | `btn_pay. Button. Double-tap to activate` |
| A bold text that looks like a heading | `Delivery` | `Delivery` |
| A field without a label, with its name next to it | `Your street Text field` | `Your street` at one stop, and `Edit box` at the next |

- **TalkBack goes past the picture without a word.** In the app it said `Unlabelled. Image`. So on a page, a missing `alt` does not show in TalkBack's list: compare the list with the page.
- **The icon is drawn in the page**, and not with an icon font as in the app. So nothing comes before `Button`.
- **VoiceOver says a name at the field, and TalkBack does not.** VoiceOver says the text next to it there; with TalkBack that text is a stop of its own, and the field has no name. With a `<label>`, both say it at the field.
- **The first stop with TalkBack is the page itself**, with its title. After the last one it says "No next focusable item": that is the end of the page, and no mistake.
- **The repairs are the same for both:** an `alt` on the picture, `aria-label` on the icon button, a `<button>` in place of the `<div>`, no code name in the label, an `<h2>` for "Delivery", and a `<label>` for the field.

The lines are in `examples/web/`: [with VoiceOver](https://github.com/jeltehomminga/talkover/blob/main/examples/web/problems.jsonl) and [with TalkBack](https://github.com/jeltehomminga/talkover/blob/main/examples/web/problems-android.jsonl).

## A walk that ended early

A list of eight orders in the same app. Each order is a tall card, and each card is a button with the label "View order". Walked on 21 December 2026 with Xcode 27.3 and `talkover walk --pause 4`.

```text
1. Orders Heading
2. View order Button
3. View order Button (the same again: maybe the same element)
4. View order Button (the same again: maybe the same element)
The walk ended: the same words came again and again, and the screen did not show whether VoiceOver moved (repeat).
When your screen goes on, walk again with --max-repeats 10.
On a screen that scrolls, a walk can end before the last element. That is a known limit: https://jeltehomminga.github.io/talkover/limits/#what-voiceover-can-get-wrong
```

- **It ended at the third of eight cards**, although VoiceOver could go on. VoiceOver scrolled at every next card, so the screenshots could not show whether it had moved, and the words were the same each time. After two repeats TalkOver stops. That is [a known limit](/talkover/limits/#what-voiceover-can-get-wrong) on screens that scroll.
- **More repeats help.** With `--max-repeats 10` a walk of the same screen went on past this point.
- **The same words at every card are a finding of their own**: someone who listens cannot tell which order they are on.

A recording of this walk has the words of the lines. The lines are in [`examples/ended-early/`](https://github.com/jeltehomminga/talkover/blob/main/examples/ended-early/lines.jsonl).

TalkOver reports and does not judge. What the words mean for the people who use an app or a page is for you to decide.
