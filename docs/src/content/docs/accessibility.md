---
title: Accessibility of this site
description: How this site was tested for accessibility, with what and when, and how to report a problem.
---

This site should work for everyone who reads it, with or without a screen reader. Here is what was tested, and what was not yet.

## What was tested

- **What:** every page of the built site, the page "not found" included: 22 pages.
- **With:** axe-core 4.14.1, through `@axe-core/playwright` 4.14.1, in Google Chrome 159, with the rules for WCAG 2.2 at levels A and AA. In this repo: `npm run check:a11y` in `docs/`. The same run also fails when a page is wider than its window, when a file of a page does not load (each picture of a `srcset` included), or when the table of contents uses `aria-current` (see below). Since 29 December 2026 it also fails when the first cell of a table row is not marked as the name of the row or is empty, when the title of a card is not a heading, and when only the colour shows the current part under "On this page", also in forced colours.
- **How:** in five settings: the light theme in a window of 1280 by 720 pixels, the dark theme, 375 pixels wide as on a phone, zoom to 200 percent (a page laid out as 640 by 360), and reduced motion.
- **When:** 2 January 2027.
- **Result:** no violations on any page, in any of the five settings.
- **Left for a person:** axe could not decide the contrast of some text, so we measured the colours ourselves on 16 December 2026, in the light and the dark theme. The ⌘ key on the search button: 10.1 to 1 and 8.6 to 1. The heading "On this page": 17.7 to 1 in both. The links under it: 7.0 to 1 and 5.3 to 1. Text in a table that scrolls: 11.7 to 1 and 10.1 to 1, and its links 5.7 to 1 and 10.6 to 1. WCAG asks for 4.5 to 1.

An automated check finds only part of the problems. A page without violations can still be hard to use. So we also tested by hand, on 16 December 2026, the day before the page on the JavaScript API was added:

- **The keyboard alone,** in Chrome, on the quick start, 1280 and 375 pixels wide: every link and control comes in the order of the page, each with a visible focus ring. The link "Skip to content", the search (Enter or ⌘ K opens it, Escape closes it and puts the focus back on the button), the theme switch, and on a phone the menu and "On this page" all work.
- **Zoom to 200 percent,** every page: nothing is cut off, and no page scrolls sideways.
- **Reduced motion:** a few small changes, such as the copy button showing that it copied, take 0.2 seconds or less.

With a screen reader, we heard the site with TalkOver itself:

- **VoiceOver, in Safari on the iOS 27.2 simulator,** on 2 January 2027: the home page, 153 stops, and the quick start, 224 stops, from start to end. Each heading comes with its level, each list item with its number, and each cell of the table with the name of its column. VoiceOver never said "Current item". An earlier round, on 16 December 2026, was made with a TalkOver that gave texts twice and left the levels of headings out. Its words do not count any more.
- **TalkBack, in Chrome on an Android 17 emulator,** the same day: the home page, 208 stops, from start to end. Each heading comes with its level, and each cell of the table with the name of its column. A code word inside a sentence, such as `alt`, is a stop of its own there.

Two things can slow a listener down, and we left them as they are. In a sentence with a link, VoiceOver stops at each part, so a full stop after a link is a stop of its own. And after each heading comes a link to that heading, such as "Section titled “Install”".

On 29 December 2026, after the first cell of each table row was marked as the name of its row, we heard the React Native recipe up to its second table, with TalkOver: with VoiceOver in Safari on the iOS 27.2 simulator, and with TalkBack in Chrome on an Android 17 emulator. Both now call that cell a row header or a row heading. Swiping on through the row, both name the column of each next cell and do not say the row again.

## What was not tested yet

- VoiceOver on the Mac, and screen readers other than VoiceOver and TalkBack.
- VoiceOver in Safari and TalkBack in Chrome on the other pages, from start to end.
- Other browsers: Firefox, Edge, and Safari on the Mac.
- Forced colours, such as a high contrast theme on Windows. Only the mark of the current part under "On this page" was tried, in Chrome's imitation of them.

## Known problems

- On the home page, in a window narrower than 800 pixels, there is no theme switch: Starlight's layout for a home page has no menu there. The theme then follows your system setting. Every other page has the switch in its menu.

## Choices we made

- Audio never plays by itself. A recording, when a page has one, has its controls and the same words as text next to it.
- The home page has two animations next to each other, a web page in Safari on iOS and an app on Android. Each plays once, for 4.5 seconds. With reduced motion, still pictures take their place.
- Every picture has a text alternative.
- Code wraps to the next line instead of scrolling sideways.
- A table wider than the window scrolls on its own, and has a tab stop while it does, so that a keyboard can scroll it.
- The table of contents marks its current link without `aria-current`. Each time that mark moved as the page scrolled, VoiceOver in Safari on the iPhone said "Current item" in place of the text it had reached. For the eye, the mark is a line before the link, and in the menu of a narrow window a check mark, so that it does not depend on colour. On a phone, the button "On this page" still says which part you are in; on a wide screen, a screen reader no longer hears which link of the list is current.
- On the home page, the quote marks around VoiceOver's words are text. With a `<q>` element, VoiceOver in Safari on the iPhone read only the quote mark.
- The search button shows its keyboard shortcut, Ctrl K, or ⌘ K on a Mac, and its name says the shortcut too. So what you see on the button and what a screen reader says match.

## Report a problem

<!-- The address assumes the repo name "talkover", as in astro.config.mjs. -->

If something on this site is hard to use for you, please open an issue on [GitHub](https://github.com/jeltehomminga/talkover/issues). Say which page, what you used (for instance a browser and a screen reader), and what went wrong.
