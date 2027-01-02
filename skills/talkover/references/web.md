# A web page: Safari on iOS, Chrome on Android

What is the same on both, next to the reference of your platform. Only phone browsers: nothing here tells what VoiceOver on the Mac, NVDA or JAWS says.

## Walk it

```sh
talkover walk --udid <device> 'http://localhost:3000/checkout' --pictures "$TMPDIR/talkover-walk" --text --out "$TMPDIR/talkover-walk.jsonl"
echo "exit $?"
```

- The address takes the place of `--bundle-id` and `--open`. Leave out `--max-steps`: a page may take 500 moves, and 30 are too few for many.
- `Unknown option: …` or `Unknown option on Android: …` with your address behind it: this TalkOver is too old for a web page. Look for a newer one in the list "Find TalkOver" of `SKILL.md`, or tell the user. Do not walk with `--open` there in its place: on iOS the words come out wrong.
- `localhost` is the Mac's, on both. Look first whether the server runs: `curl -sI <address>`. If not, ask the user to start it, or whether you may.
- The address is in no line. Write down yourself which file is which page, and leave out what is secret in it.
- **A page after a tap or a filled form:** ask the user to bring it there, and then walk without an address. With an address the page is loaded anew, and on iOS Safari is stopped first.
- **A page behind a login:** do not log in yourself. Ask the user to do it once, in Safari on the simulator or in Chrome on the emulator (there a page of the Mac needs `adb -s <serial> reverse tcp:3000 tcp:3000` first), and then walk the address: the browser keeps the login, and a basket in `localStorage`, for the next walks. When the walk reads the login page all the same, ask the user to log in again, and walk the page that is open, without an address.
- **Several pages:** one walk for each address, each with its own files, and nothing to stop in between:

```sh
folder="$TMPDIR/talkover-pages-1"; mkdir -p "$folder"
for page in basket checkout; do
  talkover walk --udid <device> "http://localhost:3000/$page" --pictures "$folder/$page" --text --out "$folder/$page.jsonl" || { echo "exit $? at $page"; break; }
done
```

## Read it

- `page-end`: the walk got to the end of the page. An element can still be missing, such as a picture without `alt` with TalkBack: compare the list with the page. After `stayed`, `repeat` or `silent` the page was not walked to its end, and the exit code is 1: walk again.
- Look at the first stops: are they the page that the user meant? An error page, a login page or a cookie notice is walked like any other, with exit 0.
- What a script adds after the page has loaded can be missing. When the last pictures show more than the list has, ask the user to open the page and wait until it is complete, and walk without an address.
- `Said by itself: …` is what the page said without a move, such as a live region. The same words can be a stop too: that is the element itself.
- Not in the HTML, and no mistake: the landmarks (`main, Landmark`, `end, main`), where a list begins and ends (`List start`, `In list`), the hints (`Double tap to edit.`), and on Android a first stop with the title of the page and `Webview`.
- The walk has the words, and not why they are so. The HTML can tell why; say then that it comes from the code. Never add to the list what you only saw in the HTML. When a picture of the walk shows a text or a control that is not in the list, report it as "on the screen, and not said". An icon with `aria-hidden` inside a button with a name is no finding.

## What to look for

| | VoiceOver | TalkBack | Where HTML gets it |
|---|---|---|---|
| A button without a name | `Button` | `Button. Double-tap to activate` | its text, or `aria-label` |
| A picture without a name | `Image` | no stop at all: compare the list with a screenshot | `alt`, or `alt=""` for decoration |
| A field without a name | `Your street Text field …` when a text stands right before it: the walk cannot tell this from a field with a label | `Your street`, and then `Edit box. …` without a name | `<label for>`; look in the code, or walk with TalkBack |
| Something to tap without a role | `Add to basket` | `Add to basket. Double-tap to activate` | `<button>` or `<a href>` in place of a `<div>` |
| A code name | `btn_pay Button` | `btn_pay. Button. Double-tap to activate` | the `aria-label`: it hides the text that everyone sees |
| A heading that is none | `Delivery` | `Delivery` | `<h2>` in place of a bold text; a heading says its level |

Many people who use a screen reader on the web go by headings and links. A walk does not do that: say so, and look in the list whether the headings alone tell what is on the page.
