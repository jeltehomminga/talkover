#!/usr/bin/env node
// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
// The talkover command of npm: --help, --version and cache clear here; every other command goes to bin/talkover,
// with stdin, stdout and stderr passed through, after the guard for the commands that start the runner.
import { buildEnv, cacheRoot, clearCache } from './cache.js';
import { start } from './engine.js';
import { checkEnvironment, docs, goesTo, isAndroid, oldest, TalkOverError, version, xcode } from './environment.js';

const help = () => `TalkOver walks an iOS app, an Android app or a web page with a real screen reader, VoiceOver in the iOS Simulator or
TalkBack on an Android emulator, and prints what it says. In a terminal, walk prints the words of each stop, and doctor
a list. Into a file or a pipe they print JSON lines, as the other commands always do.

Usage: talkover walk [<address>] [--udid <udid>] [--bundle-id <id>] [--open <link>] [--max-steps n]
                     [--max-repeats n] [--max-silent n] [--pause seconds] [--pictures folder] [--captions]
                     [--text] [--out file]
       talkover audit [--udid <udid>] [--bundle-id <id>] [--kinds contrast,hitRegion] [--out file]
       talkover tree [--udid <udid>] [--bundle-id <id>] [--out file]
       talkover turn [--udid <udid>] --orientation portrait|landscape
       talkover doctor [--udid <udid>]
       talkover diff [--ring] [--words] <before.jsonl> <after.jsonl>
       talkover cache clear
       talkover --version
On Android: talkover walk [<address>] [--udid <serial>] [--bundle-id <package>] [--open <link>]
                          [--max-steps n] [--pause seconds] [--pictures folder] [--captions] [--silent]
                          [--text] [--out file]
            talkover doctor [--udid <serial>]
<address> is a web page, such as https://example.com or localhost:3000: it opens in Safari on iOS and in Chrome on
Android, and the walk goes from the first to the last element of the page, at most 500 steps without --max-steps. Put
quotes around an address with ? or &.
Without --udid, a command uses the one booted simulator with iOS ${oldest()} or later; without --bundle-id, the app in front.
When no simulator is booted, walk and doctor use the one Android emulator that runs, and never a phone by themselves.
TALKOVER_UDID, in the environment, names the device when there is no --udid: a simulator's UDID or an Android serial.
--open <link> opens the link first, and walks when the app is in front and the screen stands still, or
after about 10 seconds all the same; for a web page, it waits at most 30 seconds for the page.
--captions shows on the screen of the device what the screen reader says, also in the pictures.
--text prints the list that a terminal gets, also in a pipe or a file; with --out the JSON lines go into the file and
the list to stdout.
--verbose, with any command: also xcodebuild's output on stderr, and the stack of an unexpected error.
The first walk builds the runner, in 5 to 10 seconds, in ~/Library/Caches/talkover; cache clear removes it.
With a simulator booted too, or for a phone, --udid takes the serial that adb devices shows, and --android the one
device there. --silent leaves TalkBack's voice out. Android needs its SDK and a JDK, and no Xcode;
only Android 17 was tried, and no phone:
https://jeltehomminga.github.io/talkover/android/

Example, with a booted iPhone simulator, a web page:
  npx talkover walk https://example.com
Or your app, open on that simulator:
  npx talkover walk --max-steps 12
And the same on an Android emulator, with no simulator booted. With one booted:
  npx talkover walk --udid emulator-5554 --max-steps 12

Exit codes:
  0      the command ran to its end, also at a limit; doctor: every check passed
  1      it could not run (a wrong option, a held lock, a failed build), ended with an error or was stopped, or a web
         page was not walked to its end (stayed)
  2      not ready: no macOS, Xcode or iOS older than ${oldest()}, the simulator not booted or not found, none or
         several booted without --udid, not one app in front without --bundle-id, a link that no app opens or
         where iOS asks "Open in …?", a web page that does not load; doctor: a check failed.
         On Android: no SDK or JDK, no device or several without --udid, the app not in front
  128+n  signal n came before the runner started; 130 for Ctrl-C
talkover diff has its own: 0 the same, 1 different, 2 a file it cannot read or a wrong option.

The lines, the commands and every option: https://jeltehomminga.github.io/talkover/
`;

/** Whether --help or -h is in the place of an option. After an option that takes a value, -h is that value, as in bin/talkover. */
const asksHelp = ([command, ...rest]: string[]) =>
  ['walk', 'audit', 'tree', 'turn', 'doctor', 'cache'].includes(command) &&
  rest.some((arg, i) => /^(--help|-h)$/.test(arg) && !/^--(?!(text|silent|captions|android)$)/.test(rest[i - 1] ?? ''));

async function main(args: string[], verbose: boolean): Promise<number> {
  let env: Record<string, string> = {};
  switch (asksHelp(args) ? '--help' : args[0]) {
    case undefined:
    case 'help':
    case '--help':
    case '-h':
      process.stdout.write(help());
      return 0;
    case '--version':
      process.stdout.write(`${version}\n`);
      return 0;
    case 'cache': {
      if (args[1] !== 'clear' || args.length > 2) throw new TalkOverError('Usage: talkover cache clear', 1);
      const removed = clearCache();
      console.error(removed ? `Removed ${removed}.` : `Nothing to remove: ${cacheRoot()} is not there.`);
      return 0;
    }
    case 'walk':
    case 'audit':
    case 'tree':
    case 'turn': {
      const goes = goesTo(args);
      env = { TALKOVER_GOES: goes, ...buildEnv(checkEnvironment(goes)) };
      break;
    }
    case 'doctor': {
      // No guard: doctor says itself what is missing. Without Xcode run.sh looks in its own folder.
      const goes = goesTo(args);
      const android = isAndroid(goes);
      const build = android ? undefined : xcode()?.build;
      env = { TALKOVER_GOES: goes, ...(android || build ? buildEnv(build) : {}) };
      break;
    }
  }
  const run = start(args, { env, verbose, stdout: 'inherit' });
  // Ctrl+C in a terminal reaches run.sh too; a signal sent to this process alone is passed on. run.sh stops once.
  for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP'] as const) process.on(signal, () => run.child.kill(signal));
  return run.exited;
}

const [, , ...argv] = process.argv;
const verbose = argv.includes('--verbose');
main(
  argv.filter((arg) => arg !== '--verbose'),
  verbose,
).then(
  (code) => {
    process.exitCode = code;
  },
  (error: unknown) => {
    const exitCode = error instanceof TalkOverError ? error.exitCode : 1;
    const message = error instanceof Error ? (verbose && error.stack) || error.message : String(error);
    console.error(exitCode === 2 ? `${message} How to set it up: ${docs}` : message);
    process.exitCode = exitCode;
  },
);
