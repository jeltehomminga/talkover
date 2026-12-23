#!/usr/bin/env node
// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
// The talkover command of npm: --help, --version and cache clear here; every other command goes to bin/talkover,
// with stdin, stdout and stderr passed through, after the guard for the commands that start the runner.
import { buildEnv, cacheRoot, clearCache } from './cache.js';
import { start } from './engine.js';
import { checkEnvironment, docs, maybeAndroid, oldest, TalkOverError, version, xcode } from './environment.js';

const help = () => `TalkOver drives real VoiceOver in a booted iOS Simulator and prints what it says.
In a terminal, walk prints the words of each stop, and doctor a list. Into a file or a pipe they print JSON lines, as
the other commands always do. Early: it also walks an Android emulator, with real TalkBack.

Usage: talkover walk [--udid <udid>] [--bundle-id <id>] [--max-steps n] [--max-repeats n] [--max-silent n]
                     [--pause seconds] [--pictures folder] [--out file]
       talkover audit [--udid <udid>] [--bundle-id <id>] [--kinds contrast,hitRegion] [--out file]
       talkover tree [--udid <udid>] [--bundle-id <id>] [--out file]
       talkover turn [--udid <udid>] --orientation portrait|landscape
       talkover doctor [--udid <udid>]
       talkover diff [--ring] [--words] <before.jsonl> <after.jsonl>
       talkover cache clear
       talkover --version
On Android: talkover walk --udid <serial> [--bundle-id <package>] [--max-steps n] [--pause seconds]
                          [--pictures folder] [--silent] [--out file]
            talkover doctor --udid <serial>
Without --udid, a command uses the one booted simulator with iOS ${oldest()} or later; without --bundle-id, the app in front.
--verbose, with any command: also xcodebuild's output on stderr, and the stack of an unexpected error.
The first walk builds the runner, in 5 to 10 seconds, in ~/Library/Caches/talkover; cache clear removes it.
On Android, --udid takes the serial that adb devices shows, and --android the one device there. --silent leaves
TalkBack's voice out. It needs the Android SDK and a JDK, and no Xcode: https://jeltehomminga.github.io/talkover/android/

Example, with your app open on a booted iPhone simulator:
  npx talkover walk --max-steps 12
And on an Android emulator:
  npx talkover walk --udid emulator-5554 --max-steps 12

Exit codes:
  0      the command ran to its end, also at a limit; doctor: every check passed
  1      it could not run (a wrong option, a held lock, a failed build), ended with an error or was stopped
  2      not ready: no macOS, Xcode or iOS older than ${oldest()}, the simulator not booted or not found, none or
         several booted without --udid, not one app in front without --bundle-id; doctor: a check failed.
         On Android: no SDK or JDK, no device or several without --udid, the app not in front
  128+n  signal n came before the runner started; 130 for Ctrl-C
talkover diff has its own: 0 the same, 1 different, 2 a file it cannot read or a wrong option.

The lines, the commands and every option: https://jeltehomminga.github.io/talkover/
`;

async function main(args: string[], verbose: boolean): Promise<number> {
  let env: Record<string, string> = {};
  const android = maybeAndroid(args);
  switch (args[0]) {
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
    case 'turn':
      env = buildEnv(android ? undefined : checkEnvironment());
      break;
    case 'doctor': {
      // No guard: doctor says itself what is missing. Without Xcode run.sh looks in its own folder.
      const build = android ? undefined : xcode()?.build;
      if (android || build) env = buildEnv(build);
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
