# Compare two walks, and repair an app or a page

## Compare two walks

`talkover diff <before.jsonl> <after.jsonl>` compares the stops of two walks, from iOS or from Android, and needs no simulator and no emulator. Compare walks of one platform: VoiceOver and TalkBack use other words for the same element. Walk both times on the same screen with the same `--max-steps`, and with the same TalkOver: a difference with a walk of an older version is no proof that the app changed. `runner` in the `start` line has the version.

- It leaves `heard` lines out: what was said by itself.
- It compares `utterance`, `possiblyTruncated` and `moved`, and lines the stops up by their texts. It prints an `added`, `removed` or `changed` line (with `before` and `after`) for each stop that differs, then `same` or `different` with the counts.
- `--ring` compares the ring too. `--words` leaves out `moved`, which can differ after a scroll.
- Exit 0 the same, 1 different, 2 a file that cannot be read or holds no walk.
- It does not compare the `end` lines: read both.
- In GitHub Actions, for iOS only, TalkOver's repo is also an action that walks and compares with a known-good walk in one step: https://jeltehomminga.github.io/talkover/recipes/ci/ has a whole workflow.
- Report what differs; whether it is better is for the user to judge.

## Repair it, and show it

1. **Walk** the screen, and keep the lines, with `talkover-before` in both paths. Before you call a stop a mistake in the app or the page, check in the reference whether the walk can cause it. The user decides which stops to change.
2. **Find the element in the code by its words.** The label comes first, then the role and the hint: for `Remove milk Button` on iOS, or `Remove milk. Button. Double-tap to activate` on Android, search the code and its translations for `Remove milk`. On a web page the name comes from the text inside the element, `alt`, `<label>` or `aria-label`: [web.md](web.md) has a table. For a stop without a name, look at its picture, and search for the words of the stops around it: `jq -a -c 'select(.index == 3)' <file>` gives its `picture` and `ring`. On iOS, `talkover tree` can give its `testID`: see the reference.
3. **Change it** after the walk has ended. For a new name, take the words that the app already uses for the same action, without the role.
4. **Build** and install the app with the project's own commands, and make sure that the new build is what runs. For a web page, make sure that the server sends the new HTML: `curl -s <address>` and search for your change, unless a script makes the element.
5. **Open the same screen**, with the same content, scrolled the same. A web page that you walked by its address needs nothing here: the walk loads it anew. One that was open already, such as a form with an error, has to be brought to the same state again: ask the user. An install stops the app, and a plain start opens its first screen: when yours is another one, [journey.md](journey.md) says how to get there.
6. **Walk again** on the same device with the same options, but with `talkover-after` in both paths, so that the first walk stays.
7. **`talkover diff`** the two. Exit 1 is what you expect: the stop that you changed differs. `same`: check first that the app that ran is the new build. Find out for every other line whether your change did it.
8. **Report** the words of before and after, and what else differs. When the new words are not there, say so, or go back to step 2 and keep the first walk. Never call something repaired without a walk that shows it.
