---
title: A web page
description: From your HTML to the words of VoiceOver in Safari and TalkBack in Chrome. A page with mistakes and its repairs, one story of Storybook, a page behind a login, and axe next to a walk.
---

This recipe takes you from the HTML of a page to the words that VoiceOver says in Safari on iOS, and TalkBack in Chrome on Android. It is the same for plain HTML and for any framework, because a walk needs only the address.

What you need, the first walk, `localhost`, and how a walk of a page ends are on the page [Web pages](/talkover/web-pages/). Everything here was walked on 2 January 2027, on an iPhone 18 Pro simulator with iOS 27.2 and on an emulator of a Pixel 9 with Android 17 and Chrome 149.

## Walk the page

Start your own server, and give its address:

```sh
npx talkover walk localhost:3000/basket
```

With a simulator booted, the page opens in Safari; with only an emulator running, in Chrome. When both run, `--udid emulator-5554` takes the emulator.

## From HTML to speech

A basket with six mistakes:

```html
<main>
  <h1>Basket</h1>
  <img src="/milk.svg">
  <button><svg aria-hidden="true">…</svg></button>
  <div class="button" onclick="add()">Add to basket</div>
  <button aria-label="btn_pay">Pay 4.20 euros</button>
  <p class="looks-like-heading">Delivery</p>
  <p>Your street <input name="street"></p>
</main>
```

And the same basket, repaired:

```html
<main>
  <h1>Basket</h1>
  <img src="/milk.svg" alt="Milk">
  <button aria-label="Remove milk"><svg aria-hidden="true">…</svg></button>
  <button onclick="add()">Add to basket</button>
  <button>Pay 4.20 euros</button>
  <h2>Delivery</h2>
  <p><label for="street">Your street</label> <input id="street" name="street"></p>
</main>
```

VoiceOver said, without the landmark `main`:

| Element | With the mistake | Repaired |
|---|---|---|
| The picture | `Image` | `Milk Image` |
| The button with an icon | `Button` | `Remove milk Button` |
| "Add to basket" | `Add to basket` | `Add to basket Button` |
| "Pay 4.20 euros" | `btn_pay Button` | `Pay 4.20 euros Button` |
| "Delivery" | `Delivery` | `Delivery Heading level 2` |
| The field | `Your street Text field Double tap to edit.` | The same |

TalkBack said, without the first stop, `Basket. Webview`, which is the title of the page:

| Element | With the mistake | Repaired |
|---|---|---|
| The picture | No stop | `Milk. Image` |
| The button with an icon | `Button. Double-tap to activate` | `Remove milk. Button. Double-tap to activate` |
| "Add to basket" | `Add to basket. Double-tap to activate` | `Add to basket. Button. Double-tap to activate` |
| "Pay 4.20 euros" | `btn_pay. Button. Double-tap to activate` | `Pay 4.20 euros. Button. Double-tap to activate` |
| "Delivery" | `Delivery` | `Delivery. heading 2` |
| The field | `Your street`, and then `Edit box. Double-tap to edit text. …` | `Your street`, and then `Your street. Edit box. Double-tap to edit text. …` |

**Walk with both, or look at the HTML too.** Each of the two hides one mistake here. VoiceOver reads the text before the field together with the field, so the words are the same without a `<label>`. TalkBack goes past a picture without `alt`, so nothing in the list tells that it is there.

To see what a repair changed, keep both walks and compare them:

```sh
npx talkover walk localhost:3000/basket --out before.jsonl
```

Repair the page, and then:

```sh
npx talkover walk localhost:3000/basket --out after.jsonl
npx talkover diff before.jsonl after.jsonl
```

`diff` prints a line for each stop that differs, and exits with 1 when there is one. The lines hold the texts of your page: keep them out of a public repo when those are private.

## One story of Storybook

A story has an address of its own, without Storybook's menu around it: `iframe.html` with the `id` of the story. Storybook shows that `id` in the address bar, after `path=/story/`. With the single quotes, your shell leaves the `&` alone:

```sh
npx talkover walk 'localhost:6006/iframe.html?id=basket-remove-button--with-name&viewMode=story'
```

VoiceOver said `1. Remove milk Button`, and nothing else. TalkBack said `1. basket-remove-button--with-name. Webview`, which is the title that Storybook gives the page, and then `2. Remove milk. Button. Double-tap to activate`. For the story without a name, the button was `Button`, and `Button. Double-tap to activate`. Tried with Storybook 11.1, with Vite and plain HTML.

## A page behind a login

TalkOver types nothing and presses nothing, so a person logs in once, by hand, in Safari on the simulator or in Chrome on the emulator. After that, walk the address:

```sh
npx talkover walk localhost:3000/account
```

We tried this with a small shop of our own. The next walks were still logged in, in Safari and in Chrome. That was so for a login that stays, and for one that is only for the session. Safari is stopped before each walk, and kept the login. Your site can decide otherwise. When the list has the login page, log in again, and walk the page that is open then, without an address: `npx talkover walk`.

**On Android, for a page on your Mac,** bring the port to the emulator before you log in. TalkOver does that only for the time of a walk, and without it Chrome says that `localhost` refused to connect:

```sh
adb reverse tcp:3000 tcp:3000
```

`adb` not found? It is in `~/Library/Android/sdk/platform-tools`. With more than one device: `adb -s emulator-5554 reverse tcp:3000 tcp:3000`.

Use an account with made-up data: the list, the lines and the pictures hold what the page shows.

## Next to axe or Playwright

[axe](https://github.com/dequelabs/axe-core) checks the HTML against rules. A walk gives the words, and leaves it to you what they mean. This runs axe on the basket with the mistakes. Playwright starts the Chrome of your Mac for it. Save it as `check.mjs`:

```js
import { chromium } from 'playwright';
import { AxeBuilder } from '@axe-core/playwright';

const browser = await chromium.launch({ channel: 'chrome' });
const page = await (await browser.newContext()).newPage();
await page.goto('http://localhost:3000/basket');
const { violations } = await new AxeBuilder({ page }).analyze();
for (const { id, nodes } of violations) console.log(id, nodes.map((node) => node.html));
await browser.close();
```

```sh
npm install --save-dev playwright @axe-core/playwright
node check.mjs
```

What axe 4.14 found on that page, next to the words [above](#from-html-to-speech):

| Mistake | axe | The walks |
|---|---|---|
| The picture without `alt` | `image-alt` | Heard with VoiceOver, not with TalkBack |
| The button with only an icon | `button-name` | Heard with both |
| The `<div>` that you can click | Nothing | Heard with both: no word says that it is a button |
| The code name | `label-content-name-mismatch` | Heard with both |
| The bold text that looks like a heading | Nothing | Heard with both: no word says that it is a heading |
| The field without a label | `label` | Heard with TalkBack, not with VoiceOver |

On the repaired page axe found nothing. Whether the words are good, such as an `alt` that says what the picture shows, axe does not know, and a walk does not tell either: you read it in the list.

Playwright logs in in a browser of its own. That login is not in Safari on the simulator, and not in Chrome on the emulator.

## What a walk does not tell

What happens after a tap, and how people find their way by headings and links: [more on that](/talkover/web-pages/#what-a-walk-does-not-tell). More than one page: [a customer journey](/talkover/recipes/customer-journey/#several-web-pages).
