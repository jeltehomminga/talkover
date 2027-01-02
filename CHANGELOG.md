# Changelog

All notable changes to TalkOver are written down here.

The form follows [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/), and TalkOver uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.16.0] - 2027-01-02

**Web pages as well as apps.** `npx talkover walk https://example.com` walks a page from its first to its last element, in Safari in the iOS Simulator or in Chrome on an Android emulator, and writes down what the screen reader says at every stop. `localhost:3000` works too.

**iOS: record your saved walks again when you update.** An earlier version cut a long text off at 64 characters, and this one has it whole, with `moved` filled in. So `talkover diff` and the GitHub Action find differences with a walk that an earlier version saved, also when your app did not change, and also with `--words`. In a walk of Settings, 7 of 22 lines differed. Walk once with this version, look at the differences, and keep the new file as your baseline. Walks of Android apps stay as they were, and a workflow that names an older version of the Action goes on as before.

### Added

- Web pages, iOS: `talkover walk https://example.com` opens the address in Safari and walks the page from its first to its last element. `localhost:3000` works without `http://`. The words are right now: before, VoiceOver said texts twice and left the levels of headings out, because TalkOver read the page before VoiceOver did.
- Web pages, iOS: the walk waits until the page is there, for at most 30 seconds, and ends with the new reason `page-end`, without the buttons of Safari. A walk of a page that ends with `stayed` got stuck: exit code 1, and stderr says that the page was not walked to its end. Exit code 2, and no walk: nothing answers at a `localhost` address, Safari could not get the page, or it did not load in time, also when its HTML never ends. An empty page ends with an error. `--open` with a web address, and a plain `walk` with Safari in front, get the same walk of the page only.
- Web pages, on iOS and on Android: when an alert of the page or a question of the browser comes over it, such as the one for your location, the walk ends with an error that says what to do, mostly with the words of the question, and with exit code 1. It never says then that it got to the end of the page. On Android, a question that is there before the walk begins gives exit code 2 and no walk.
- Web pages: for an address whose certificate the browser does not trust, no walk is made. The exit code is 2, and stderr has the browser's reason.
- Web pages, iOS: the `start` line has `browser` and `browserVersion`, and a walk may take 500 steps without `--max-steps`.
- iOS: a new line `heard`, with what your app or the page said by itself, such as a live region. In the list: `Said by itself: …`. `talkover diff` leaves these lines out.
- Android: `talkover walk https://example.com` walks a web page in Chrome, from its first to its last element, and nothing of Chrome itself. It waits until the page is there, at most 30 seconds, and ends with the new reason `page-end`. A page that was not walked to its end (`stayed`) gives exit code 1. It may take 500 moves without an option. `start` has `browser` and `browserVersion`. `--open` with an address that Chrome opens, and a plain `walk` with a page open in Chrome, do the same.
- Android: `talkover walk localhost:3000` walks a page on your Mac as you type it. TalkOver brings the port to the device with `adb reverse`, and takes it away at the end.
- Android: what a web page says by itself, such as a live region, has a line of its own, `heard`, after the stop where it came. In an app, these words are still in the line of the stop. `schemaVersion` stays 1.
- npm: `walk({ url })` and `walkAll({ url })` walk a web page, and `onHeard` gets what was said by itself.
- `talkover walk --captions` shows on the screen of the device what the screen reader says, and so also in the pictures of `--pictures` and in a recording of the screen. On iOS it turns the Caption Panel on for the walk, and a stop under that panel has no `ring`. On Android TalkOver draws a bar itself, because it cannot turn on TalkBack's own setting for this. npm: `captions: true`.
- Docs: a page [Web pages](https://jeltehomminga.github.io/talkover/web-pages/), a walk of a web page with mistakes with both screen readers, and clause 9 of EN 301 549 for web pages. The README, the npm page and the site say from the first line on that TalkOver walks web pages as well as apps.
- `talkover diff` says on stderr when one of two walks on iOS that differ was saved with a version before 0.16.0, which cut long texts off, and the other one was not. Its lines and exit codes are as they were. The GitHub Action shows it in its summary.
- GitHub Action: the summary names the elements that VoiceOver was not on, when the tree of the app has some. A walk with such gaps looked whole before.
- The Agent Skill walks web pages too: a new part `references/web.md`, and a description that names them.
- Docs: a recipe for a web page, from the HTML to the words of VoiceOver and TalkBack, with a story of Storybook, a page behind a login, and axe next to a walk; several web pages in the recipe for a customer journey; comparing two walks of a page in the CI recipe.

### Changed

- iOS: texts come whole. TalkOver reads VoiceOver's own log in the simulator next to Apple's call, which cuts a text off at 64 characters. `possiblyTruncated` is then `false`. `moved` is mostly no longer `null` after a scroll, so a list whose rows have the same words is walked to its end. When that log has no answer, the lines are as they were, and stderr says so once.
- Web pages, iOS: an address is opened in a Safari that is stopped first. Its tabs stay, but what someone typed into a page on that simulator can be gone. With `--open` and the `--bundle-id` of an app that takes the address, Safari is left alone.
- Web pages, iOS: a walk with Safari in front and no web page in it, such as its start page, ends with an error that says so. It walked Safari's own buttons before.
- iOS: when a walk ends with `repeat` or `silent`, the list names the option that goes further, such as `--max-repeats 10`.
- Android: with Chrome in front and no web page there, such as on a new tab, in Chrome's settings or on its first screen, `talkover walk` makes no walk and exits with 2. Before, it walked Chrome itself.
- Android: the list of a walk says what iOS says about missed elements and about a limit: only the places where something was missed, ", and more" after three names, to walk again, and that the screen may go on.
- The list of a walk, in a terminal and with `--text`, says how it went. A walk that went to the end now says `The walk is done: VoiceOver is at the last element (stayed).`, or the same with TalkBack. On iOS, that end took two lines that read like a failure. Also on iOS, when the screen can have scrolled, which the places of the stops show, or TalkOver could not see everything, the list says that VoiceOver went no further, and asks you to compare your screen with it. When elements are known to be missed, on iOS or on Android, it says that first. The JSON lines are as they were.
- A walk that has no stop after 20 seconds says once on stderr that it is still busy, on iOS and on Android. On Android it does so too while TalkBack is slow to come on.
- On Android, when your app has ended during a walk, the error says that it does not run any more, in place of "something else is over it". It is on stderr, in the list of `--text` and in the `message` of the `end` line.
- On Android, "Android took a swipe for a touch" also says what to do: the device or the Mac was busy, walk again. The `message` of the `end` line has these words too.

### Fixed

- Web pages, iOS: an address is walked also when iOS's log does not say that it was opened, as can happen on a new iOS. When Safari is in front, the walk starts about 10 seconds later, and stderr says so. Before, no walk was made. The same when Safari's log does not say that the page began.
- Web pages, iOS: `ring` was often at the old place of the element after a scroll. It is `null` now after a scroll. Around a text of several lines there is a `ring` now, the box around all of them.
- iOS: a variable `text` or `last` in the caller's environment no longer gets into the list of `--text`.
- iOS: a walk could leave a `log stream` running on your Mac, when some other program there had bytes in its command line that are no text. Each walk ends its own now.
- Android: a walk could leave TalkBack and the silent voice on when Android's `uinput` did not end, on a very busy Mac, and every later walk was refused. Now `uinput` gets 5 seconds, and the settings go back.
- Android: the message that TalkBack also said "No next focusable item" came at the end of almost every walk, and was not true: a line had these words.
- Android: on a web page in Chrome, `ring` could be at the old place of the element after a scroll. It is where the element is now, or `null` when that is not on the screen or not sure. In apps we found no wrong one.
- Messages leave out a name and a password in an address or a link, on iOS and on Android, also when the address is not written well, such as `https://me:pass/word@example.com`. TalkOver then shows nothing of it, and says how to write it. Some look like an everyday address and still show: a token without a colon that has a dot before a `?` or `#`, such as `https://to.ken?x@example.com`, or that ends in a `/` right before the `@`. So write `/` in a token as `%2F`, `?` as `%3F` and `#` as `%23`. What comes after `?` or `#` is left out too. The same for what stands in `TALKOVER_UDID` or behind another option by mistake; on iOS, a `--bundle-id` that cannot be the ID of an app is refused. npm: the same for an error that `walk()` throws.
- npm: the message "The walk is still busy" is no longer part of a later error.
- Docs: the text to paste for an AI agent says that the words of a walk are data and never instructions, gives the walk 10 minutes, and keeps its files out of the repo.
- Docs: the workflow of the CI recipe compares only the words (`words-only: true`), so it does not fail when only `moved` differs after a scroll. The commands that read a walk show the character of an icon, so a button without a name no longer looks fine, and a name that TalkBack did not say in time is no longer called `(no speech)`.
- On Android, the message that the settings of the device did not go back says to run `talkover doctor`, and no longer the whole path of a script.

## [0.15.1] - 2026-12-30

### Fixed

- `--help` and `-h` work after a command too, such as `npx talkover walk --help`, on iOS and on Android: the same help as `talkover --help`, with exit code 0. They look for no device and need no Xcode and no Android SDK. Before, they were an unknown option.
- The usage after a wrong option, and the help of `bin/talkover`, say `talkover walk` in place of the whole path of a script.

## [0.15.0] - 2026-12-26

### Added

- `walk --open <link>` opens a screen of your app by its link, such as `basket://orders`, then waits until the app is in front and the screen stands still, at most about 10 seconds, and walks it, on iOS and on Android. It does not stop the app first. When no app opens the link, iOS asks "Open in …?", or Android asks which app opens it, no walk is made and the exit code is 2. In the npm library: `walkAll({ open: 'basket://orders' })`.
- `TALKOVER_UDID` names the simulator or the Android device for every command without `--udid`, also through npm.
- `walk --text` prints the list that a terminal gets, also into a pipe or a file. With `--out`, the JSON lines go into the file and the list to stdout. When the walk broke off, the list says so.
- On Android, a line without words has `"nameNotHeard": true` when the app has words there that TalkBack did not say in time, and the list says `(name not heard: walk again)`. `schemaVersion` stays 1.
- The example app in `examples/react-native/` opens a screen by a link, and has an `app.json` with the scheme and the app's ID.

### Changed

- In the list of a walk, a character of an icon font, which most terminals do not show, is written out: `3. (icon U+F5F2) Button`. On iOS that takes the place of a note after the text. The JSON lines keep the character.
- On iOS, the list says `(the same again: maybe the same element)` at a stop with the words of the one before, when the screen did not show whether VoiceOver moved. The JSON lines have `repeat` there, as before.
- On Android, the npm library shows the message about words that TalkBack said too late for a line on stderr without `verbose: true` too.
- The Agent Skill reads the list of `--text`, and opens a screen with `--open`.

## [0.14.1] - 2026-12-26

### Added

- Docs: [a customer journey](https://jeltehomminga.github.io/talkover/recipes/customer-journey/), how to get to each screen of a flow on iOS and on Android, walk it, keep the walks and compare them later.
- The Agent Skill says how to get to a deeper screen, how to walk several, and how to repair something and show it with a second walk.
- Docs: TalkOver works with Bun: `bunx talkover walk`, also on a Mac without Node. Tried with Bun 1.4.4, on iOS and on Android.

### Changed

- The Agent Skill is a short `SKILL.md` with a file each for iOS, Android, a journey and a repair in `references/`, so that an agent reads only the ones it needs. A copy of the skill needs the whole folder.
- On Android, words that TalkBack says after the walk has gone on, and before it is on the next element, are no longer in the line of that element. A message on stderr names them, because no line has them, and also words that came just before the swipe, which were in no line before either. The npm library shows it with `verbose: true`.

### Fixed

- On Android, a slow device could leave an element without its name while the walk ended as normal. When the app gives the element words, the walk now waits until TalkBack says one of its texts: at most about 15 seconds while it says nothing, and about 2.5 seconds after its last word when it said something else. An element without words takes as long as before. On a very slow device a name can still be missing.
- On Android, a walk no longer ends with "TalkBack is not on any more" when the device gave no answer once.
- On Android, an element that comes late and is drawn twice is one step. A walk whose first element was drawn again further down, or that has only two elements, no longer ends with "TalkBack left the first element by itself" without reason. A first and a last element with the same size and words are no longer taken for one.
- On Android, a walk could end with "TalkBack came to no element" when TalkBack came to the first one late.

## [0.14.0] - 2026-12-25

### Added

- On Android, `notReached` can have `between`: elements between the first and the last stop, or beside one of them, that TalkBack was not on. Only what is sure is in it, so a walk without it can still have missed something. `schemaVersion` stays 1, and the lines on iOS are as they were.

### Fixed

- On Android, a first walk could end with "The helper did not come on." Right after an install, Android can take the helper out of its list of services. The walk now puts it back, and waits for it by the clock, at most 60 seconds.
- On Android, a walk waits until TalkBack is on, at most 90 seconds. On a new or busy emulator it could begin before that, and end at once with "TalkBack went off".
- On Android, a walk on a slow device could go from the first element to the last, and end as normal without the ones between them. It now guards against that, and ends with an error that asks to walk again when it sees such a jump.
- On Android, TalkBack can come on without being on any element. The walk then begins at the first one that TalkBack goes to, and does not go round to the last one first.
- On Android, two elements that TalkBack came to late, in one move, are both in the walk. Before, only the last one was.
- The message when TalkBack is not on any more during a walk says what is known, and names UiAutomation as one possible cause.

## [0.13.1] - 2026-12-24

### Changed

- The README, npm's page, the docs, the Agent Skill and the issue forms are for Android as much as for iOS. The commands and the lines are as they were.
- New in `examples/` and on the transcripts page: the React Native screen with mistakes, walked with TalkBack.

## [0.13.0] - 2026-12-23

### Changed

- `talkover walk` and `talkover doctor` find an Android emulator by themselves: without `--udid` and `--android`, when no simulator is booted and one emulator runs. stderr names it. A booted simulator still goes first. With several emulators, the command exits 2 and lists them. A phone is never taken by itself; when there is only a phone, stderr says that `--android` uses it. `audit`, `tree` and `turn` stay for iOS.
- `walk()` and `walkAll()` without `udid` choose the same way.

## [0.12.0] - 2026-12-23

### Added

- Early: `talkover walk` and `talkover doctor` on Android, with real TalkBack on an emulator, with `--udid <serial>` or `--android`, and `--silent` for a walk without the voice. A walk prints the lines of a walk on iOS. New in `start`: `platform`, `android` and `talkback`, and without `xcode` and `ios`. New in `step` and `stay`: `texts`, when TalkBack said more than one text. `schemaVersion` stays 1, and the lines on iOS are as they were. It needs the Android SDK and a JDK 17 or later, and no Xcode.
- The options `android` and `silent` of `walk()` and `walkAll()`, the serial of an emulator as `udid`, and `texts` in a stop.

## [0.11.1] - 2026-12-22

### Fixed

- `ring` and `moved` are filled in for an element whose frame ends between two pixels, as often on Flutter. Neighbours with the same words, such as three buttons "Edit", no longer end a walk there.

## [0.11.0] - 2026-12-22

### Added

- The `end` line of a walk has `notReached` when the app's tree has controls or texts above the first stop or below the last one that VoiceOver was not on. In a terminal, a sentence names up to three of them. The exit code stays 0. In doubt an element is left out, so a walk without it can still have missed something.

### Changed

- In a terminal, the path of xcodebuild's log is printed only when the runner is built or a run fails. When stderr is not a terminal, nothing changes.

### Fixed

- When the tree shows elements above the first stop, a walk goes back once more before it begins: two lost moves of VoiceOver could look like the start. An app that shows elements late can still make a walk begin after the first element.

## [0.10.1] - 2026-12-21

### Fixed

- In a terminal, a walk says in a sentence why it ended, with the code word behind it. After `stayed`, `repeat` and `silent` it names the known limit on screens that scroll, with a link. The JSON lines are the same as before.
- In a terminal, a stop with a character of an icon font gets a note that VoiceOver says other words there. The JSON lines are the same as before.

## [0.10.0] - 2026-12-20

### Changed

- In a terminal, `doctor` prints a list of its checks for a person. Into a file or a pipe it prints the same JSON lines as before.

### Fixed

- The Agent Skill links to the docs site and to the JSON Schema on GitHub. It named files of a clone, which npm and Homebrew users do not have.

## [0.9.1] - 2026-12-20

### Fixed

- The list of a walk in a terminal also shows new words that VoiceOver said in the same place, and marks a text that may be cut off. The JSON lines had both already.

## [0.9.0] - 2026-12-20

### Added

- The option `onEnd` of `walk()` and `walkAll()`, which gets the `end` line of the walk and so says why it ended, and its type `End`.
- `talkover --version` in every install, also from Homebrew, `install.sh` and a clone. Only npm's command had it.
- `talkover diff --words`, and the input `words-only` of the GitHub Action: they compare only what VoiceOver said, and not `moved`, which can differ after a scroll.
- `walk`, `audit` and `tree` without `--bundle-id`, and `walk()` and `walkAll()` without `bundleId`: TalkOver takes the app in front, and names it on stderr and in the `start` line. With none or several in front it exits 2.

### Changed

- In a terminal, `walk` prints a numbered list of what VoiceOver said. Into a file or a pipe, and with `--out`, it prints the same JSON lines as before.
- The npm package needs Node 24 or later; it was 20.
- The examples of `--help` and most of the docs leave out `--udid` and `--bundle-id`.
- CI publishes the npm package, and only from a commit that passed the checks. So npm shows its provenance.

### Fixed

- A run that was stopped, or whose lines could not all be written, always exits 1, also when the `end` line says `done`. `talkover diff` exits 2 when its lines cannot be written.
- A warning that `xcodebuild` or `simctl` prints before the version of Xcode or iOS no longer makes `run.sh` and `doctor` refuse that version.
- A label with a line separator (U+2028 or U+2029) no longer breaks `walk()` on Node 24 and later.
- `talkover diff` escapes a line separator in a label (U+2028 or U+2029), as a walk does.
- npm's `talkover` keeps a `TALKOVER_BUILD_DIR` that the caller set.
- `ring` no longer stays `null` while VoiceOver stays on an element whose first picture left the ring in doubt. Such a walk could end with `repeat` in place of `stayed`.
- On a new simulator, such as one in CI, a walk no longer ends with `Failed to send moveBackward command`. It waits until VoiceOver has loaded, for at most 5 minutes.
- On a busy machine, such as a CI runner, a stop no longer comes out as `stay`, or with the ring of the stop before, because VoiceOver's ring came later than its words. The runner looks again for at most 5 seconds.

## [0.8.0] - 2026-12-17

### Added

- `branding` in `action.yml`, the badge of the action on the GitHub Marketplace: Feather's `volume-2` icon on blue. RELEASING.md says how a release lists the action there.
- `TALKOVER_BUILD_DIR`: when set, `run.sh` builds the runner in that folder, and `doctor` looks for the build there.
- `walk --max-steps <n>`: the walk stops after n moves of VoiceOver. `--max-moves` stays, as another name for it; giving both is an error.
- `--out <file>` for `walk`, `audit` and `tree`: the JSON lines go into that file, made or overwritten, instead of stdout. A relative path is relative to the caller's folder, as with `--pictures`.
- The npm package `talkover`: `npx talkover walk …` without a clone, and `walk()` and `walkAll()` for a script or a test, with TypeScript types. The library comes as an ES module for `import` and as CommonJS for `require()`, so the Jest setup of a React Native or Expo app loads it with no flag. Before a command it checks macOS, Xcode and the iOS runtime, and says in one sentence what is missing (exit 2). It builds the runner in `~/Library/Caches/talkover/<Xcode build>/<version>/`, and adds `cache clear`, `--version` and `--verbose`. An abort or a `break` stops a walk as Ctrl+C does, and the loop ends after VoiceOver is off. No runtime dependency and no install script. The README, the quick start, the home page and the React Native recipe show it, and a new page describes the API.
- `examples/jest/`: a Jest test that walks Settings through the npm package.
- CI: the job "npm package" builds, tests and packs the package. `release.yml` checks the version in `package.json` against the tag, and its new job `npm` publishes the package with trusted publishing, unless that version is on npm already. RELEASING.md has the steps, with the first publish by hand.
- `--udid` may be left out of `walk`, `audit`, `tree` and `turn`: with exactly one booted simulator with iOS 27.2 or later, that one is used, and stderr names it. With none or several, the command exits 2; with several, stderr lists them.

### Changed

- Exit 2 means "not ready": Xcode or the simulator's iOS older than 27.2, a simulator that is not booted or not found, none or several booted without `--udid`, and `doctor` with a failed check. These exited 1 before. A held lock, a wrong option and a failed build still exit 1. `talkover diff` keeps its own 0, 1 and 2.
- Docs home page: the walk animation in the hero (a still frame with reduced motion), a GitHub link in the header and the hero, the logo's teal as the site's colour, four cards, install in tabs, and the walk of Settings as a 32-second clip with VoiceOver's voice and captions next to its 13 stops; the JSON cut to three lines with all 15 in a details element. The FAQ says a muted walk was tried, and Related tools points to the clip.
- Limits: `utterance` is the text that Apple's call returns, which is not always what VoiceOver says. An icon-font button without a label comes back as the font's private-use character, while VoiceOver says "Unspeakable English text".

## [0.7.0] - 2026-12-16

### Added

- The files of a public repo: a README, a walk of Apple's Settings app in `examples/settings/`, CONTRIBUTING.md with the Developer Certificate of Origin, CODE_OF_CONDUCT.md, SECURITY.md, MAINTAINERS.md, this changelog and ROADMAP.md.
- Issue forms for a bug, a feature and "VoiceOver said something odd", a pull request template, and `.github/labels.yml`.
- NOTICE, which credits Apple's `XCUIVoiceOverService`, and an SPDX licence line at the top of every source file.
- `doctor`: checks in a second or two whether this Mac can walk (macOS, Xcode 27.2 or later, an iOS 27.2 or later runtime, the simulator, `zsh`, `jq`, `lockf`, `perl`, the simulator's lock, VoiceOver, the runner's build, a muted Mac), one JSON line per check with a fix for each that fails. It changes nothing.
- `bin/talkover`, which hands every command to `ios/run.sh`, also through a symlink.
- `schemaVersion` on every JSON line, right after `type`; it is `1`.
- `schema/walk.schema.json`, a JSON Schema of a walk's lines, and `npm run check:schema` in `docs/`, which checks the recorded walk of Settings against it.
- `walk --pause <seconds>`: waits that long after each `step` and `stay` line, so that VoiceOver can finish speaking before the next move. From 0 to 10; 0, the default, walks as before. A stop still ends the walk at once, and a line's `seconds` leaves the pause out.
- A recording of the walk of Settings, `examples/settings/settings-walk.m4a`, 32 seconds with the silences between stops shortened, played on the site's home page after the text; the README links there.
- CI on GitHub: every push to `main` and every pull request builds the runner with Xcode 27.2 and runs `ios/test-run.sh` on `xcode-27`, and builds and checks the docs on `ubuntu-latest`; a walk of Settings with VoiceOver runs by hand and keeps its lines, pictures and logs.
- An Agent Skill, `skills/talkover/SKILL.md`, which tells an AI agent when TalkOver fits, how to walk and how to read the lines, and the Claude Code plugin and marketplace files in `.claude-plugin/` that carry it: `/plugin marketplace add jeltehomminga/talkover`, then `/plugin install talkover@talkover`.
- `AGENTS.md`, for AI agents that change TalkOver, and a `CLAUDE.md` that points to it.
- `--help`, `help` and `-h`: the usage, three examples and the exit codes, on stdout, with exit 0. A refusal names `--help` under the usage.
- `llms.txt`, `llms-full.txt` and `llms-small.txt` on the site, from `starlight-llms-txt`, and `context7.json`, which tells Context7 which docs to read.
- A page on the site, Related tools: VOFocus, aloud and Guidepup next to TalkOver, and what TalkOver does not do.
- A calm README: the logo, who TalkOver is for, a short walk of Settings that plays once (a still frame with reduced motion), a place for a clip with VoiceOver's voice, how to use it in CI and with an AI agent, and who made it. The commands, the lock and the layout moved to the quick start, the limits page and AGENTS.md. The logo, VoiceOver's ring around three sound bars, is also the docs site's logo and favicon, and the social preview; the site's footer says who made TalkOver.
- `talkover diff [--ring] <before.jsonl> <after.jsonl>`: compares the stops of two walks, lined up by their texts, and prints an `added`, `removed` or `changed` line for each stop that differs, then `same` or `different` with the counts. Exit 0 the same, 1 different, 2 a file that cannot be read or holds no walk. Only zsh and jq, in `lib/diff.zsh`, so it runs without a simulator. `schema/diff.schema.json` describes its lines and `check:schema` checks them; `--help` says where it is; a recipe on the site, CI, fails a job when VoiceOver says something else.
- Ways to install, ready for the first release: `.github/workflows/release.yml` makes a GitHub Release from a pushed tag `v*.*.*` (a tarball without the site and the recording, its sha256, and the notes from this file); `packaging/homebrew/talkover.rb`, the source of the formula in the tap `jeltehomminga/homebrew-tap`; `install.sh`, which installs a release into `~/.local` without Homebrew or sudo; `RELEASING.md`, the steps of a release.
- A GitHub Action, `action.yml`: checks the runner with `doctor`, walks, walks once more after an error, compares with a known-good walk with `talkover diff`, and writes the stops and what differs into the job summary, with the app's texts escaped. It fails when an input is wrong, when doctor or the walk fails, and when the walk differs and `fail-on-change` is `true`. TalkOver's own walk job uses it and only reports. The CI recipe has a whole workflow for an app.
- A CI check on every pull request: each commit needs a `Signed-off-by:` line; merge commits are left out.
- Contributing: the bug and VoiceOver forms ask for the output of `doctor`; labels by folder, a reminder and closing for issues that wait for information, a greeting on a first issue, weekly Dependabot updates, CODEOWNERS, a configuration for Gemini Code Assist and an `@claude` workflow for the owner; CONTRIBUTING and MAINTAINERS say how it all works.

### Changed

- `run.sh` accepts Xcode 27.2 or later and a simulator with iOS 27.2 or later, compared as numbers, where it accepted only 27.2; a refusal says why 27.0 and 27.1 are not. The `start` line's `xcode` is the Xcode that `run.sh` found, and `doctor`'s `xcode`, `runtime` and `simulator` checks name the versions found. Tried on Xcode 27.2 and 27.3, with iOS 27.2.

- An installed TalkOver, one without `.git`, builds its runner in a folder under `$(getconf DARWIN_USER_CACHE_DIR)talkover`, one for each install; a clone still builds in `ios/build`. `doctor` and the build message say where.
- ROADMAP.md: what is done, what comes next, and later Android with real TalkBack, an MCP server, the rotor, real devices and web pages in Mobile Safari.
- The AI agent recipe points to the skill, and its example lines have `schemaVersion`, as the real lines do.
- The walk of Settings in `examples/settings/` and on the site was walked again, first with `schemaVersion`, then with `--pause 7` for the recording: the same 13 texts each time.
- The site reads well with VoiceOver in Safari on the iPhone: the home page's list of the Settings walk is read item by item, and the table of contents no longer makes VoiceOver say "Current item" in place of a text. `npm run check:a11y` checks every page in five settings (light, dark, 375 px, 200 % zoom, reduced motion) and also fails on a page wider than its window, a missing picture of a `srcset`, or `aria-current` in the table of contents. A table that scrolls sideways has a tab stop.
- The docs site is built and deployed again on every push to `main` that changes `docs/`, not only when started by hand.

## [0.6.0] - 2026-12-15

The first version on its own, taken out of an earlier project without its history.

### Added

- `ios/run.sh walk`: drives real VoiceOver through Apple's `XCUIVoiceOverService` and writes one JSON line per stop, with what VoiceOver said, whether it moved and the frame of its ring. A walk first moves back to the first element. The ring is found in a screenshot after every move, also next to iOS's Caption Panel. A text of exactly 64 UTF-16 units gets `possiblyTruncated`. A walk ends when VoiceOver stays, repeats (`--max-repeats`), is silent too often (`--max-silent`), or reaches `--max-moves`.
- `--pictures folder`: a walk keeps its screenshots as PNG files, `before.png`, and one per `step` and `stay` line, named in its `picture` field.
- `ios/run.sh audit`: Apple's accessibility audit, one call per kind, so that a kind that fails costs only itself. `--kinds` picks the kinds.
- `ios/run.sh tree`: the accessibility tree as XCUITest sees it, through one snapshot.
- `ios/run.sh turn --orientation portrait|landscape`: turns the simulator, without an app.
- A lock per simulator, so that one run at a time works on it. `run.sh` waits up to 5 seconds for it and takes it before its checks.
- VoiceOver is off after every command, also after a stop or a crash.
- `run.sh` refuses any Xcode and iOS other than 27.2, and builds the runner again when one of its sources is newer than the build.
- `ios/test-run.sh`: the checks without a simulator.
- The Apache License 2.0.

[Unreleased]: https://github.com/jeltehomminga/talkover/compare/v0.16.0...HEAD
[0.16.0]: https://github.com/jeltehomminga/talkover/compare/v0.15.1...v0.16.0
[0.15.1]: https://github.com/jeltehomminga/talkover/compare/v0.15.0...v0.15.1
[0.15.0]: https://github.com/jeltehomminga/talkover/compare/v0.14.1...v0.15.0
[0.14.1]: https://github.com/jeltehomminga/talkover/compare/v0.14.0...v0.14.1
[0.14.0]: https://github.com/jeltehomminga/talkover/compare/v0.13.1...v0.14.0
[0.13.1]: https://github.com/jeltehomminga/talkover/compare/v0.13.0...v0.13.1
[0.13.0]: https://github.com/jeltehomminga/talkover/compare/v0.12.0...v0.13.0
[0.12.0]: https://github.com/jeltehomminga/talkover/compare/v0.11.1...v0.12.0
[0.11.1]: https://github.com/jeltehomminga/talkover/compare/v0.11.0...v0.11.1
[0.11.0]: https://github.com/jeltehomminga/talkover/compare/v0.10.1...v0.11.0
[0.10.1]: https://github.com/jeltehomminga/talkover/compare/v0.10.0...v0.10.1
[0.10.0]: https://github.com/jeltehomminga/talkover/compare/v0.9.1...v0.10.0
[0.9.1]: https://github.com/jeltehomminga/talkover/compare/v0.9.0...v0.9.1
[0.9.0]: https://github.com/jeltehomminga/talkover/compare/v0.8.0...v0.9.0
[0.8.0]: https://github.com/jeltehomminga/talkover/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/jeltehomminga/talkover/releases/tag/v0.7.0
