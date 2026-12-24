# Maintainers

The people who review and merge changes to TalkOver and make its releases.

| Name | GitHub |
|---|---|
| Jelte Homminga | [@jeltehomminga](https://github.com/jeltehomminga) |

To reach a maintainer, open an issue on GitHub with the form that fits best. A security problem goes through [SECURITY.md](SECURITY.md), and a problem with someone's behaviour through the [code of conduct](CODE_OF_CONDUCT.md).

## What runs by itself

| What | When | File |
|---|---|---|
| Labels by folder on open pull requests | every hour | [`.github/workflows/labeler.yml`](.github/workflows/labeler.yml), [`.github/labeler.yml`](.github/labeler.yml) |
| A reminder on issues with `needs-info`, closed 7 days later | 14 days without an answer | [`stale.yml`](.github/workflows/stale.yml) |
| Thanks on a person's first issue | a new issue | [`greeting.yml`](.github/workflows/greeting.yml) |
| Pull requests for npm in `docs/` and for GitHub Actions: the minor and patch updates together, each major update on its own | weekly | [`dependabot.yml`](.github/dependabot.yml) |
| A review by GitHub Copilot, while its quota lasts | every pull request | a setting of GitHub, no file |
| Claude Code | only when the owner writes `@claude` on an issue or pull request that someone with write access opened | [`claude.yml`](.github/workflows/claude.yml) |
| The docs site on GitHub Pages, built again | a push to `main` that changes `docs/`, or by hand | [`pages.yml`](.github/workflows/pages.yml) |
| A real walk of Settings with VoiceOver; none with TalkBack, because GitHub's Apple silicon Macs cannot run an Android emulator | every night, or by hand | [`walk.yml`](.github/workflows/walk.yml) |

Nothing here merges. Nothing closes an issue without `needs-info`, or a person's pull request. The labels these files use are in [`labels.yml`](.github/labels.yml).

In a public repo, GitHub turns scheduled workflows off after 60 days without activity. If labels or the nightly walk stop coming, turn Labeler, Stale and Walk on again in the **Actions** tab.

## Triage, once a week, 30 minutes

1. **New issues** (10 minutes): [`is:issue is:open label:needs-triage`](https://github.com/jeltehomminga/talkover/issues?q=is%3Aissue+is%3Aopen+label%3Aneeds-triage). For each, take `needs-triage` away and do one of these: keep it with `bug`, `feature` or `voiceover-output`; add `needs-info` and the reply "Missing doctor output" or a question of your own; move a question to Discussions with "A question for Discussions"; or close it with "Out of scope".
2. **Answers** (5 minutes): [`is:issue is:open label:needs-info sort:updated-desc`](https://github.com/jeltehomminga/talkover/issues?q=is%3Aissue+is%3Aopen+label%3Aneeds-info+sort%3Aupdated-desc). Where the answer came, take `needs-info` away, and `stale` if it has it. An answer after the reminder brings the issue back to `needs-triage` by itself.
3. **Pull requests** (10 minutes): [`is:pr is:open`](https://github.com/jeltehomminga/talkover/pulls?q=is%3Apr+is%3Aopen). A first-time contributor's pull request waits at "Approve workflows to run": read its diff, `.github/` first, then approve the runs. Review only green ones; the check "Every commit signed off" fails on a commit without the line, which gets "Needs a sign-off", and red checks get no review yet. Read the bot's comments as advice. Merge with "Thanks, merged", and add a line under `[Unreleased]` in `CHANGELOG.md` if the pull request did not. A branch of Claude's: its pushes start no CI, so after Claude pushed to a pull request that was already open, close and reopen it to run the checks; its commits have no sign-off, so its sign-off check is red: merge it with **Squash and merge** and add your own `Signed-off-by:` line to the message.
4. **Dependabot** (3 minutes): [`is:pr is:open label:dependencies`](https://github.com/jeltehomminga/talkover/pulls?q=is%3Apr+is%3Aopen+label%3Adependencies). Green: merge. Red: look at what broke, or close it and wait for the next week.
5. **One good first issue** (2 minutes): when there are fewer than three open, label a small, clear issue `good first issue`, with the file to start in and how to check the change.

## Saved replies

Save these once under GitHub's **Settings**, **Saved replies**; then they are one click away in every comment box.

**Missing doctor output**

> Thank you for the report. To find out where this comes from, I need the output of `talkover doctor --udid <udid>` (`npx talkover doctor` with npm, `bin/talkover doctor` in a clone), run with the simulator or emulator you used, with the serial of the emulator as `<udid>`. Please paste all its lines here, with private data removed. Until then this issue has the label `needs-info`; without an answer it closes itself after three weeks. You can open a new issue with the output at any time.

**A question for Discussions**

> Thank you for asking. Issues are for bugs and features, so I am moving this to [GitHub Discussions](https://github.com/jeltehomminga/talkover/discussions), where other people who use TalkOver can see the answer too.

**Out of scope**

> Thank you for the idea. It does not fit TalkOver: TalkOver drives VoiceOver and TalkBack and writes down what they say, and leaves judging the app to other tools. [ROADMAP.md](https://github.com/jeltehomminga/talkover/blob/main/ROADMAP.md) shows what is planned. I am closing this; if I misread what you need, say so here.

**Thanks, merged**

> Merged, thank you! It goes out with the next release, and [CHANGELOG.md](https://github.com/jeltehomminga/talkover/blob/main/CHANGELOG.md) lists it under `[Unreleased]` until then.

**Needs a sign-off**

> Thank you for the pull request. Every commit needs a sign-off line, as [CONTRIBUTING.md](https://github.com/jeltehomminga/talkover/blob/main/CONTRIBUTING.md#sign-off-your-commits) says. To add it to the commits you already made: `git rebase --signoff main`, then `git push --force-with-lease`. I will review it when the line is there.
