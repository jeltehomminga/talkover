# Releasing TalkOver

The steps for a maintainer, in order. A pushed tag `v<version>` makes the release. `.github/workflows/release.yml` first checks that CI passed for that commit on `main`, and stops without it. It packs the npm package, builds a tarball of the tagged files, without `docs/`, `examples/*.m4a`, `.github/` and `packaging/`, with its `sha256`, and creates a GitHub Release with both files and the notes from that version's part of `CHANGELOG.md`. Homebrew and `install.sh` install from that tarball. Then its job `npm` publishes the packed npm package `talkover` of the same version, unless that version is on npm already.

Every command and click on this page is for the maintainer alone: each one changes something that others see (a push, a tag, a release, npm, a tap, a repo setting).

## Once, before the first release

1. Make the public repo `jeltehomminga/homebrew-tap` on GitHub, with a README and an empty `Formula/` folder. Homebrew finds it as `jeltehomminga/tap`.
2. Users then install with `brew install jeltehomminga/tap/talkover`. Homebrew 7 loads a formula from a tap outside Homebrew only once it is trusted, so they run `brew trust --formula jeltehomminga/tap/talkover` first; the README says so.
3. For the GitHub Marketplace, the owner accepts the GitHub Marketplace Developer Agreement once, with two-factor authentication on. The link to it shows next to the box in step 8 while it is not accepted.

## Each release

1. **Choose the version**, by [Semantic Versioning](https://semver.org/spec/v2.0.0.html). While TalkOver is below 1.0: a new feature, or a change that breaks something, raises the middle number, as in `0.7.0`; a release with only fixes raises the last one, as in `0.9.1`, so that npm projects on `^0.9.0` get it by themselves. A change that breaks scripts that read the lines also raises `schemaVersion`.
2. **`CHANGELOG.md`**: rename `## [Unreleased]` to `## [0.7.0] - YYYY-MM-DD` with today's date, and put a new, empty `## [Unreleased]` above it. At the bottom, the links that Keep a Changelog uses:

   ```markdown
   [Unreleased]: https://github.com/jeltehomminga/talkover/compare/v0.7.0...HEAD
   [0.7.0]: https://github.com/jeltehomminga/talkover/releases/tag/v0.7.0
   ```

   The first release links to its own page: `0.6.0` was never tagged, and a compare link needs a tag or a commit at both ends, so `[0.6.0]` stays without a link. From the second release on, a version compares with the one before it: `[0.8.0]: https://github.com/jeltehomminga/talkover/compare/v0.7.0...v0.8.0`.
3. **The versions**: `static let version` in `ios/TalkOverRunner/Run.swift`, which every `start` line prints, and the version of the npm package in `package.json` and `package-lock.json`, which `npm version 0.7.0 --no-git-tag-version` sets. Raise it in `examples/jest/package-lock.json` too, and in the `url` of `packaging/homebrew/talkover.rb`. The workflow stops when one of them differs from the tag, and `npm test` checks that `package.json` and `Run.swift` agree. Raise it in the line `uses: jeltehomminga/talkover@v…` of `README.md` too: `npm test` checks that one as well.
4. **Commit and push**: first the checks, `ios/test-run.sh`, `android/test-run.sh`, `tests/action-test.sh` and `npm test`, and what CI cannot do: one walk on an Android emulator from the packed file. `npm pack`, `npm install` that file in an empty folder, and there `npx talkover doctor` and `npx talkover walk --silent --max-steps 8`, with Android's Settings open and no simulator booted. To try a file before step 3, set `TALKOVER_BUILD_DIR` to an empty folder: it still has the version of the last release, and would build in the folder of that one. When there is a new version of iOS: `walk --open` with a link of an app on a new simulator with that version, once before the tap on Open (exit code 2, and no lines) and once after it (a walk), because it reads messages in the simulator's log that Apple does not document. And two web pages in Safari, because what makes their words right cannot be checked with the fakes, see [the web pages](#the-web-pages). Do not wait for the new version with that: see [a beta of iOS](#a-beta-of-ios). Then `git commit -s -m "TalkOver 0.7.0"`, merge it into `main` with a pull request, and wait until CI passes on `main`: the workflow stops without it. The merge also publishes the docs, so tag soon after.
5. **Tag and push the tag**:

   ```sh
   git tag -a v0.7.0 -m "TalkOver 0.7.0"
   git push origin v0.7.0
   ```

   For 0.8.0, publish to npm by hand between these two commands, as [the first publish](#080-the-first-publish-by-hand) says.
6. **Check the release**: the Release workflow passes, and the release has `talkover-0.7.0.tar.gz`, `talkover-0.7.0.tar.gz.sha256` and the notes. Try `bash install.sh --version v0.7.0`, then `talkover doctor`. Its job `npm` published the version, or said with a notice that it was on npm already; [check npm](#check-npm).
7. **Update the tap**: in `jeltehomminga/homebrew-tap`, `Formula/talkover.rb` is `packaging/homebrew/talkover.rb` with the new `url` and the `sha256` from the release's `.sha256` file (never one computed from a tarball made elsewhere: another git can compress it differently). Then:

   ```sh
   brew update && brew upgrade jeltehomminga/tap/talkover    # or brew install
   brew test jeltehomminga/tap/talkover
   brew audit --strict --online jeltehomminga/tap/talkover
   ```

   Commit and push the tap.
8. **List the action on the GitHub Marketplace**: on GitHub, open the release, click the pencil (Edit), tick "Publish this Action to the GitHub Marketplace", keep the categories Continuous integration and Testing, and click "Update release". A release that `release.yml` makes is not listed by itself, so each release needs this. Do not use the "Draft a release" button that GitHub shows on the repo's page: it makes a new release. To take a version off the Marketplace, edit its release and untick the box.

### The web pages

With one booted simulator, in the folder of the repo. The first command serves the pages, in a terminal of its own:

```sh
python3 -m http.server 8125 --directory examples/web
for page in headings problems; do bin/talkover walk "localhost:8125/$page.html" --out "$TMPDIR/$page.jsonl" && bin/talkover diff "examples/web/$page.jsonl" "$TMPDIR/$page.jsonl"; done
```

Both have to end with a `same` line. A `changed` line where a heading has no level, or where a text comes twice, means that something read the page before VoiceOver did: do not release. `examples/web/` has the lines of a good walk on iOS. Make them anew only when a page changes, or when a new version of iOS words something in another way.

The tap is updated by hand for now: two lines a release, and `brew test` runs before users get the new version. A workflow that does it would need a token that can write to the tap repo, kept as a secret; that is worth it once releases come often.

### A beta of iOS

TalkOver reads three logs of iOS that Apple does not document, so a new iOS can word a line in another way. Do this when Xcode has a beta of a new iOS, and not only when that iOS is out. On a new simulator with the beta:

1. The walk of step 4 with `--open` and a link of an app, before the tap on Open and after it.
2. The two [web pages](#the-web-pages).
3. Look at stderr. None of these sentences may be there. When one is, take the new words from the log, and add them next to the old ones in the function that reads it, in its filter and where it looks for them: older versions of iOS keep their words. Add a check to `ios/test-run.sh` or `ios/tests/main.swift`.

With only this simulator booted, and within 5 minutes after the walk:

| On stderr | Who reads the log | The log, after a walk |
|---|---|---|
| `iOS's log did not say that the page was opened`, `iOS did not open the page in Safari within 10 seconds`, or `iOS did not open the link within 10 seconds` | `find_links` in `ios/run.sh` | `xcrun simctl spawn booted log show --last 5m --style compact --predicate 'process == "SpringBoard" AND (eventMessage CONTAINS[c] "open" OR eventMessage CONTAINS[c] "alertItem")'` |
| `Safari's log did not say whether the page is there` | `find_page` in `ios/run.sh` | `xcrun simctl spawn booted log show --last 5m --style compact --predicate 'process == "MobileSafari" AND subsystem == "com.apple.WebKit" AND eventMessage CONTAINS[c] "load"'` |
| `VoiceOver's own log could not be read` | `listen` in `ios/run.sh`, and `VoiceLog.swift` | `xcrun simctl spawn booted log stream --level debug --style compact --predicate 'process == "vot"'`, in a second terminal during a walk: `log show` does not have most of these lines |

Not every line has a sentence. This is what goes wrong when only that one has other words:

| The line | Without it |
|---|---|
| SpringBoard, `Received request to open` | A web page: a walk after 10 seconds, and stderr says so. A link of an app: no walk, exit code 2 |
| SpringBoard, `Received request to activate alertItem` | Before the tap on Open: exit code 2, and stderr says that iOS did not open the link. **Nothing on stderr** when the question comes after the app was opened: the walk can start on it |
| SpringBoard, `Will deactivate alertItem` | After one answered question, each walk with a link of an app says that iOS asks, until the simulator is started again |
| WebKit, `didCommitLoadForFrame`, or all lines with `did` | A walk after 10 seconds, or after 30 when it is all of them. stderr says so, but not that the server answered 404 |
| WebKit, `didFinishLoadForFrame` | A walk after 10 seconds, and stderr says that the page still loads something |
| WebKit, `didFailProvisionalLoadForFrame` or `loadAlternateHTML` | **Nothing on stderr.** When Safari cannot get a page, its error page is walked. Try it with an address that does not exist, such as `https://talkover.invalid`: that has to be exit code 2 |
| WebKit, `didReceiveResponse` | **Nothing on stderr** about a page that the server does not have. Try `localhost:8125/none.html`, with the server of the web pages running: stderr has to say `The server answered 404` |
| WebKit, `didStartProvisionalLoadForFrame` | **Nothing on stderr.** A page that goes on to another one is walked too early. A page that does not come in 30 seconds is walked all the same, and stderr says that the log did not say it |
| WebKit, `didFailLoadForFrame` | A page that broke off is walked 10 seconds later, or not at all: exit code 2, and stderr says that it did not load |
| WebKit, `loadRequest` | **Nothing on stderr.** An old tab that loads at the same time can be taken for the page |
| WebKit, `didFinishDocumentLoadForFrame` | A page that never stops loading is not walked: exit code 2, and stderr says that it did not load |
| VoiceOver, `SEND req`, `ElementMovement decision` or `Will set element` | Texts can be cut off at 64 characters, and stderr says so |
| VoiceOver, how both of the last two describe an element | **Nothing on stderr.** `moved` is `null` more often, so a list of rows with the same words can end too early, and a question of iOS over a page is not noticed |

## npm

The npm package `talkover` holds `dist/`, `bin/talkover`, `lib/diff.zsh`, `ios/run.sh`, the runner's sources, `android/run.sh` with `device.sh`, `adb.zsh` and the helper's sources, and the schemas: the `files` of `package.json`. The job `pack` of `release.yml` packs it, and the job `npm` publishes that file with trusted publishing: npm takes GitHub's OpenID Connect token of that job instead of an npm token, and adds provenance by itself. The job `npm` checks out nothing, so that no code of the project or its dependencies runs where that token can be had. npm sets a trusted publisher up only for a package that is on npm already, and a new trusted publisher has to publish within 2 days. So 0.8.0 goes up once by hand, from the maintainer's Mac, and CI publishes from 0.9.0 on.

### 0.8.0: the first publish, by hand

In this order, all by the maintainer:

1. **The release commit**: `## [Unreleased]` becomes `## [0.8.0] - YYYY-MM-DD` in `CHANGELOG.md`, with the links at the bottom; `static let version = "0.8.0"` in `Run.swift`; and `npm version 0.8.0 --no-git-tag-version`, which raises `package.json` and `package-lock.json`. Then `ios/test-run.sh`, `tests/action-test.sh`, `npm ci && npm run build && npm test`, and:

   ```sh
   git commit -s -am "TalkOver 0.8.0"
   git push origin main        # and wait until CI passes
   ```

2. **The tag, only on this Mac for now**:

   ```sh
   git tag -a v0.8.0 -m "TalkOver 0.8.0"
   ```

3. **Publish from a worktree of the tag**, so that nothing else of the clone gets in:

   ```sh
   git worktree add ../talkover-v0.8.0 v0.8.0
   cd ../talkover-v0.8.0
   npm ci
   npm publish --dry-run       # the files: dist/, bin/talkover, lib/diff.zsh, ios/, schema/, LICENSE, NOTICE, README.md, package.json
   npm login                   # once; with two-factor authentication on the npm account
   npm publish --access public # asks for the one-time code; prepack builds dist/ first
   cd - && git worktree remove ../talkover-v0.8.0
   ```

   This publish has no provenance: provenance comes only from CI.

4. **Push the tag**: `git push origin v0.8.0`. The Release workflow makes the GitHub Release, and its job `npm` finds 0.8.0 on npm and ends with the notice "talkover 0.8.0 is on npm already, so this job publishes nothing."
5. **The tap and the Marketplace**, as steps 7 and 8 above.

### Check npm

After each release:

- `npm view talkover` shows the new version as `latest`, and `npm view talkover@0.8.0 dist.tarball` its tarball.
- In an empty folder: `npx talkover@0.8.0 --version` prints `0.8.0`, and `npx talkover@0.8.0 doctor` runs its checks; its `runner` line names `~/Library/Caches/talkover/<Xcode build>/0.8.0/`.
- https://www.npmjs.com/package/talkover shows the README, the licence and the repository.
- The Release workflow's job `npm`: for 0.8.0 skipped with its notice, from 0.9.0 on a publish.

### From 0.9.0: trusted publishing

On the day of 0.9.0, shortly before its tag, because a new trusted publisher must publish within 2 days:

1. On https://www.npmjs.com/package/talkover, Settings, Trusted Publisher, choose GitHub Actions, and fill in: organization or user `jeltehomminga`, repository `talkover`, workflow file name `release.yml`, environment empty. Tick "Allow npm publish", which is off by default: `release.yml` runs it. npm checks these fields only at the first publish, and the page names the date by which that has to happen. After that date, delete the entry and make it again.
2. Under Publishing access on the same page, choose "Require two-factor authentication and disallow bypass 2fa tokens", and save. No token is needed any more, also not on the maintainer's Mac.
3. Release 0.9.0 with the steps of "Each release", without a publish by hand: the job `npm` publishes, with Node 24 and npm 11.5.1 or later, which trusted publishing needs. The `repository.url` of `package.json` has to stay `git+https://github.com/jeltehomminga/talkover.git`, or npm refuses the provenance.
4. **See the provenance**: npmjs.com shows a provenance badge and the workflow run next to the version, and in a project that installs `talkover@0.9.0`, `npm audit signatures` says that it has a verified attestation.

When the job `pack` says that CI has not passed, nothing is released yet: run it again when CI is green. When the job `npm` fails, the GitHub Release is already there. Fix the cause and run the failed job again from the workflow run's page: it publishes only when that version is not on npm yet.
