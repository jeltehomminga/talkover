# Security

## Report a problem privately

Please do not open a public issue for a security problem. Use GitHub's private vulnerability reporting instead: on the repo's **Security** tab, choose **Report a vulnerability**. Only the maintainers see the report. GitHub explains the steps in [Privately reporting a security vulnerability](https://docs.github.com/en/code-security/security-advisories/guidance-on-reporting-and-writing-information-about-vulnerabilities/privately-reporting-a-security-vulnerability).

Say what you did, what happened, and what you expected. Leave private data out of the report, also from logs and pictures.

## What counts

TalkOver runs on your Mac and reads the app under test. These count as security problems:

- A walk, an audit, a tree dump or a turn that writes data from the app under test to a file where the docs do not say it goes. A walk keeps screenshots only with `--pictures`, in the folder you name.
- A value given to `run.sh`, such as a bundle id or a folder, that makes it run another command, or write or delete outside the place it names.
- A way for another user or process on the Mac to make TalkOver act on a simulator, an Android device or a file that its user did not name, for instance through the lock file or the stop file.

These do not count, and are welcome as normal issues: what VoiceOver or TalkBack says about an app, a walk that ends too early, and bugs in the tools of Apple or Google.

## Which versions get fixes

Only the latest release. TalkOver is young; a fix comes in a new release and is noted in [CHANGELOG.md](CHANGELOG.md).

## What happens next

TalkOver is looked after by one person, so there is no fixed time for an answer. You get a reply on the report itself. A fix is worked out in private, on the report, and comes out with a release. Then the report can become a public advisory, with thanks to you unless you ask not to be named.
