---
title: Web pages
description: Walk a web page with VoiceOver in Safari on iOS, or with TalkBack in Chrome on Android. The first walk, a page on your own Mac, which HTML gives which words, how a walk ends, and what was tried.
---

Give `talkover walk` an address, and it opens that web page in the browser of the phone and walks it from the first to the last element, with the screen reader that people use there: VoiceOver in Safari, in the iOS Simulator, or TalkBack in Chrome, on an Android emulator. You read what it said, in which order, in the same list and the same [JSON lines](/talkover/json-output/) as for an app.

It is about phone browsers only. TalkOver does not walk a browser on the desktop, so it says nothing of VoiceOver on the Mac, NVDA or JAWS.

## What you need

- **For both:** a Mac, and Node 24 or later for `npx`, or TalkOver [installed another way](/talkover/quick-start/#other-ways-to-install). Your page needs no change, and no script of ours.
- **For Safari:** Xcode 27.2 or 27.3, and a booted iPhone simulator with iOS 27.2 or 27.3.
- **For Chrome:** the Android SDK, a JDK 17 or later, and a running emulator with Android 17. An image with Google Play has both TalkBack and Chrome. No Xcode.

None of them running yet? [Start a simulator or an emulator](/talkover/quick-start/#start-a-simulator-or-an-emulator).

## The first walk

With your own address in place of this one:

```sh
npx talkover walk https://example.com
```

With a simulator booted, the page opens in Safari. With only an emulator running, it opens in Chrome. When both run, TalkOver takes the simulator; `--udid emulator-5554` takes the emulator. Put quotes around an address with `?` or `&`.

This is the beginning of [a small page](https://github.com/jeltehomminga/talkover/blob/main/examples/web/headings.html) with VoiceOver:

```text
1. Corner shop Link banner, Landmark
2. Main, navigation Order Link List start Main, navigation, Landmark
3. Recipes Link end, Main, navigation List end
4. Opening hours Heading level 1 main, Landmark
5. We are open every day, also on Sunday.
6. This week Heading level 2
```

and with TalkBack:

```text
1. Opening hours. Webview
2. Corner shop. link. Double-tap to activate
3. Order. link. 1 of 2. In list. 2 items. Double-tap to activate
4. Recipes. link. 2 of 2. In Main. Double-tap to activate
5. Opening hours. heading 1. Out of list
6. We are open every day, also on Sunday.. Out of Main
7. This week. heading 2
```

Two whole walks are in the [Transcripts](/talkover/transcripts/#a-web-page-with-the-same-mistakes).

**Once, on a new emulator,** Chrome shows a first screen. The walk stops there with exit code 2 and says what to do: tap "Stay signed out" on the emulator, and walk again. TalkOver does not press it for you, because Chrome's buttons there accept its terms. When Chrome asks whether it may send notifications, answer that too.

**On iOS, Safari is stopped first** when you give an address. Its tabs stay, but what someone typed into a page on that simulator can be gone.

**A page that is open already** needs no address. Go to it in the browser yourself, for instance when it is behind a tap, and run `npx talkover walk`. It walks that page as it is now. For one behind a login, see [the recipe](/talkover/recipes/web-page/#a-page-behind-a-login).

## A page on your own Mac

```sh
npx talkover walk localhost:3000
```

Your server has to run. `http://` is not needed. When your page fetches its content after it has loaded, look whether that content is in the list: [it can come too late](#what-can-go-wrong).

- **On iOS,** the simulator uses the network of your Mac, so every port that your page asks for is there.
- **On Android,** the emulator has a `localhost` of its own. During a walk it can reach the port in your address, because TalkOver brings that one there, and no other port at `localhost`. When your page gets its data from a second one, such as `localhost:4000`, bring it there yourself before the walk. Otherwise the page is walked without that data, and no message says so. In our try, the list then had `Loading your orders` in place of the orders, and the exit code was 0. Bring it like this:

  ```sh
  adb reverse tcp:4000 tcp:4000
  ```

  `adb` not found? It is in `~/Library/Android/sdk/platform-tools`. `adb reverse --remove tcp:4000` takes the port away again. Ports below 1024 do not work, so `http://localhost` alone does not either. More: [on Android](/talkover/android/#walk-a-web-page).

## What is in the list

Only the page, and none of the browser's buttons. But the words are those of the screen reader, so some are not in your text:

- **What an element is:** `Link`, `Button`, `Heading level 2`, or `link`, `heading 2` with TalkBack.
- **Where a part begins or ends:** `main, Landmark` and `end, main` with VoiceOver, `In list` and `Out of list` with TalkBack.
- **Hints:** `Double tap to edit.` and the like.
- **On Android, a first stop with the title of the page** and `Webview`.

What the page says by itself, without a move, has a line of its own: `Said by itself: Your order is here in 26 minutes`. TalkBack adds `status` to it. In the JSON lines it is a [`heard` line](/talkover/json-output/#heard). A live region does this, such as a text with `role="status"` that changes.

### Which HTML gives which words

From walks of our [test pages](https://github.com/jeltehomminga/talkover/tree/main/examples/web), without the landmarks around them:

| In the HTML | VoiceOver in Safari said | TalkBack in Chrome said |
|---|---|---|
| `<h2>Call us</h2>` | `Call us Heading level 2` | `Call us. heading 2` |
| `<a href="…">Write to us</a>` | `Write to us Link` | `Write to us. link. Double-tap to activate` |
| `<button>Keep</button>` | `Keep Button` | `Keep. Button. Double-tap to activate` |
| `<div onclick="…">Add to basket</div>` | `Add to basket` | `Add to basket. Double-tap to activate` |
| A `<button>` with only an `<svg>` | `Button` | `Button. Double-tap to activate` |
| An `<img>` without `alt` | `Image` | No stop: TalkBack goes past it |
| `<input type="checkbox" checked>` with the label "Gift wrap" | `Gift wrap Checkbox checked Double tap to toggle setting.` | `checked. Gift wrap. Check box. Double-tap to toggle` |
| A bold `<p>` that looks like a heading | `Delivery` | `Delivery` |

The recipe [A web page](/talkover/recipes/web-page/) goes on from here, with the repairs of each mistake.

A `Button` or `Image` alone is an element without a name. And a picture without `alt` does not show in a walk with TalkBack at all: compare the list with the page.

## How a walk of a page ends

| What happened | Exit code on iOS | Exit code on Android |
|---|---|---|
| The walk got to the end of the page (`page-end`) | 0 | 0 |
| The moves were used up (`limit`): 500, or your `--max-steps` | 0 | 0 |
| The screen reader got stuck before the end of the page (`stayed`, on iOS also `repeat` or `silent`). Walk again | 1 | 1 |
| Something came over the page: an alert, or a question of the browser or of iOS (`error`). The message says what to do | 1, or 2 when an alert keeps the page from loading: then the message says that it did not load | 1, or 2 when it was there before the walk began |
| Something else broke the walk off (`error`), or you stopped it. Ctrl+C before the walk began gives 130 | 1 | 1 |
| Nothing answers at that port of your Mac, the browser cannot get the page or does not trust the certificate of its address, or it did not load within 30 seconds. No walk is made | 2 | 2 |
| The page is empty. No step is written | 1 | 2, after 30 seconds: TalkOver cannot tell it from a page that does not load |
| The browser is open and shows no web page | 1, because VoiceOver has to be on before TalkOver can know it | 2 |

The list says the same in words, such as `The walk is done: VoiceOver is at the last element of the page (page-end).` For an app, `stayed` is the normal end, with exit code 0. For a page it never is. After `page-end`, the screen reader can still have gone past an element: the list names some of those, never surely all, so compare it with the page.

Exit code 0 does not say that your page is there. When the server sends a page of its own with a 404, that page is walked and the exit code is 0. On iOS, stderr says `The server answered 404.` On Android nothing says it, so look at the first stops.

## What is different from an app

- **`page-end`** is how a walk of a page ends when it got to the end, and a page may take 500 moves where an app has 200.
- **`start` has `browser` and `browserVersion`.** The address is in no line, because it can hold a secret: keep it next to the lines yourself.
- **`ring`,** the place of the element, is `null` on iOS after any scroll, because VoiceOver often leaves its ring at the old place there. On Android it is `null` for an element that is not on the screen, is gone already, or when TalkBack was late to reach it.
- **`talkover tree` and `talkover audit`,** both only for iOS, spoil the words of the page that is open in Safari. VoiceOver then says its texts twice and leaves the levels of headings out, until the page is opened anew. So walk first, or walk with the address.

## What a walk does not tell

- **How people find their way.** Many people who use a screen reader on the web go by headings and by links. A walk only goes from one element to the next. So look in the list whether the headings and links alone would tell what is on the page.
- **What happens after a tap.** TalkOver presses nothing and types nothing.
- **Whether your page is good.** It writes down the words. What they mean for the people who use the page is for you to judge.

## What can go wrong

- **Content that comes late can be missing.** The walk begins when the page has loaded and stands still for a moment. What a script adds after that may not be in it. Open the page yourself, wait until it is complete, and run `npx talkover walk` without an address.
- **VoiceOver or TalkBack can get stuck** in the middle of a page. The list says so, and the exit code is 1. Walk again.
- **An alert or a question of the browser stops the walk.** `alert()`, `confirm()` and `prompt()` take the screen reader out of the page, and so does a question whether the page may know your location, use the camera or send messages. What comes after it in the page is not heard. So the walk ends with an error, and mostly has the words of the question. TalkOver never answers it: answer it on the device, and walk again. The browser can remember your answer to a question. An alert comes back with the page, so then open the page yourself, close the alert, and walk without an address. A `<dialog>` that the page itself shows is part of the page, and is walked.
- **Nothing else may touch the browser** during a walk. A key that you type while the simulator is in front goes to Safari, and can change the tab.
- **A PDF is not walked on iOS.** VoiceOver finds no text in it, and the walk ends with an error. Android was not tried with one.
- **A web page inside an app**, and one in another browser, is walked as an app, with the buttons around it.

More: [Limits](/talkover/limits/#web-pages-in-safari), and [Android](/talkover/android/#what-can-go-wrong).

## What was tried

| Subject | iOS | Android |
|---|---|---|
| Browser | Safari 27.2 and 27.3 | Chrome 149 |
| Screen reader | VoiceOver of iOS 27.2 and 27.3 | TalkBack 17.0 on Android 17 |
| Device | The simulator of an iPhone 18 Pro, upright | The emulator of a Pixel 9, upright |
| On the Mac | Xcode 27.3 | The Android SDK, no Xcode |
| Pages | On both: our [test pages](https://github.com/jeltehomminga/talkover/tree/main/examples/web), the quick start of this site, `example.com`, and pages that came late or with an error. On 27.2 alone: the pages with a form, checkboxes and a dialog, a page with two frames, and pages that go on to another address | Our test pages, the quick start of this site, `example.com`, and pages that came late, never or with an error |

**Not tried:** a real phone, another browser, a tablet, a turned screen, dark mode, large text, a page that is wholly in another language than English, or laid out from right to left, and on Android a page with frames and one that goes on to another address.
