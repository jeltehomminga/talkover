# Contributing to TalkOver

Thank you for helping. A fix, a test, a clearer sentence in the docs, or a report of something odd that VoiceOver or TalkBack said: all of it helps.

One person looks after TalkOver, in their free time. Much of what follows is there so that your change can go in quickly, with little back and forth.

## Before you start

- **A new feature: open an issue first**, with the form "Feature", and wait for a yes before you write code. Then nobody spends a weekend on a pull request that cannot go in. Have a look at [ROADMAP.md](ROADMAP.md) too.
- **A fix of a bug or of the docs** can go straight to a pull request.
- **A question** goes to [GitHub Discussions](https://github.com/jeltehomminga/talkover/discussions), not to an issue.
- **Something does not work?** Run `talkover doctor` (`npx talkover doctor` with npm, `bin/talkover doctor` in a clone) first. It checks macOS, Xcode, the simulator and VoiceOver, says how to fix what fails, and changes nothing. For Android, run it with no simulator booted, or add `--udid <serial>`: it then checks the Android SDK and the device, and puts back what a broken-off run left there. The bug forms ask for its output.

## Good first issues

Issues with the label [`good first issue`](https://github.com/jeltehomminga/talkover/labels/good%20first%20issue) are small and clear, and say where to start. Issues with [`help wanted`](https://github.com/jeltehomminga/talkover/labels/help%20wanted) are larger, and a pull request for them is welcome too.

Write on the issue that you take it, so that nobody else starts on it. If you stop, say so there, and someone else can take it over. Ask on the issue when something is not clear.

## Build and test

You need macOS, for `ios/` with Xcode 27.2 or later, and for `android/` with the Android SDK and a JDK 17 or later. The checks need no simulator and no Android device:

```sh
ios/test-run.sh
android/test-run.sh
tests/action-test.sh
```

`ios/test-run.sh` takes under a minute. It checks how the ring and the end of a walk are found, on drawn pictures, which elements a walk missed, the form of the JSON lines, and `run.sh` with fakes of Xcode's commands. `tests/action-test.sh` checks the script of the GitHub Action, with a fake `talkover`, in a second. Run both before every pull request.

While you work on one part of iOS, `ios/test-run.sh a_web_page` runs only that group of checks; a name that does not exist gives the list.

`android/test-run.sh` takes about a minute. It checks a walk on Android with a fake `adb`, and runs one group of checks in the same way: `android/test-run.sh a_page`. Without the Android SDK and a JDK it leaves out the check of the build, and says so. Run it when you change `android/` or `bin/talkover`.

The npm package, in `src/`, needs the Node version of `.node-version` (24.24.0). Its tests start a fake `run.sh`, and need no simulator either:

```sh
npm ci
npm run build
npm test
```

A real walk needs a booted simulator with iOS 27.2 or later, or an Android emulator with TalkBack: see the quick start in the [README](README.md#quick-start). On iOS, the first run builds the runner into `ios/build/`, which is not in git.

## Sign off your commits

TalkOver uses the [Developer Certificate of Origin 1.1](https://developercertificate.org/). By signing off a commit, you say that you wrote it, or have the right to send it, under the project's licence. Sign off with `-s`:

```sh
git commit -s -m "What the commit changes"
```

This adds a line with your name and e-mail address to the commit message:

```
Signed-off-by: Your Name <your e-mail address>
```

Every commit in a pull request needs this line. To add it to commits you already made: `git rebase --signoff main`. You may use your GitHub noreply address.

## Your contribution and the licence

TalkOver is under the [Apache License 2.0](LICENSE). What you send comes in under the same licence as the project goes out, as section 5 of the licence says: a contribution you send on purpose for inclusion is under the terms of the licence, without further terms, unless you clearly say otherwise.

## When VoiceOver or TalkBack said something odd

Open an issue with the form "VoiceOver or TalkBack said something odd". Give the versions of iOS and Xcode, or of Android and TalkBack, and for a web page that of the browser, the app, the HTML of the page or a small example that shows it, what you expected to hear, and the JSON lines of the walk. Remove private data from the lines and pictures first: names, addresses, account numbers, anything from a real user.

A walk writes what the screen reader said and does not judge it. So tell us what you expected, and why.

## Changes to the docs

The docs are for everyone, also for people who use a screen reader:

- Every picture has alt text that says what the picture shows.
- Headings are real headings (`#`, `##`, `###`), one level at a time, never bold text in their place.
- Links say where they go: not "click here".
- No moving picture that loops. One that plays once has a still picture for reduced motion. No sound that plays by itself.
- Plain words and short sentences.

To build and check the site, with the Node version of `docs/.node-version` and Google Chrome, run in `docs/`:

```sh
npm ci
npm run build
npm run check:a11y
npm run check:schema
```

## What CI checks

GitHub checks every pull request and every push to `main` ([`ci.yml`](.github/workflows/ci.yml)): the runner builds with Xcode 27.2, `ios/test-run.sh`, `android/test-run.sh` and `tests/action-test.sh` pass, the npm package builds, passes `npm test` and packs, and the docs site builds, its recorded walks fit the schema, and axe finds no problems on its pages. On a pull request it also checks that every commit is signed off. A pull request is merged only when these checks are green. A real walk of Settings with VoiceOver runs every night, and when a maintainer starts it ([`walk.yml`](.github/workflows/walk.yml)).

## What happens to your pull request

- Within an hour it gets labels for the folders it changes: `runner`, `docs`, `schema` or `ci`.
- A bot, now GitHub Copilot, may review it. The rules of this repo are in [`.gemini/styleguide.md`](.gemini/styleguide.md): plain words, how JSON lines are written, when `schemaVersion` goes up, the shell habits, and a check for each change. Its comments are advice. Fix what helps, and answer the rest; a comment of the bot alone does not stop a merge.
- On your first pull request, the checks may wait until a maintainer has read the change and approved them.
- A maintainer looks at open pull requests once a week, and reviews one when CI is green and every commit is signed off. A pull request with red checks waits until they are green.

## Pull requests

Keep a pull request to one change. Say what changed and why, paste the last lines of `ios/test-run.sh` or `android/test-run.sh`, whichever platform you changed, and sign off every commit. If the pull request changes what a command prints, update the docs and [CHANGELOG.md](CHANGELOG.md) too.

Everyone here follows the [code of conduct](CODE_OF_CONDUCT.md). Security problems go through [SECURITY.md](SECURITY.md), not through an issue.
