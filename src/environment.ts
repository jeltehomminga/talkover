// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
// The guard: whether this Mac can run TalkOver at all, checked before run.sh starts, and what the package knows
// of itself.
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { root } from './root.cjs';

export { root };

export const docs = 'https://jeltehomminga.github.io/talkover/quick-start/';

export const version: string = JSON.parse(readFileSync(join(root, 'package.json'), 'utf8')).version;

/** A walk that could not run or failed. `exitCode` is run.sh's: 1, 2 for "not ready", 128+n for a signal. */
export class TalkOverError extends Error {
  readonly exitCode: number;
  constructor(message: string, exitCode: number) {
    super(message);
    this.name = 'TalkOverError';
    this.exitCode = exitCode;
  }
}

/** The oldest Xcode and iOS, from the `oldest=` line of run.sh, so that there is one place to change it. */
export function oldest(): string {
  const found = /^oldest=([0-9.]+)/m.exec(readFileSync(join(root, 'ios', 'run.sh'), 'utf8'));
  if (!found) throw new Error('ios/run.sh has no oldest= line.');
  return found[1];
}

/** Whether `have` is `need` or later, compared part by part as numbers: 27.10 is later than 27.9. */
export function recent(have: string, need: string): boolean {
  if (!/^[0-9]+(\.[0-9]+)*$/.test(have)) return false;
  const parts = have.split('.').map(Number);
  for (const [i, part] of need.split('.').map(Number).entries()) {
    if ((parts[i] ?? 0) !== part) return (parts[i] ?? 0) > part;
  }
  return true;
}

// process.env given, as Jest hands each test file its own copy, which execFileSync would not use by itself.
const run = (command: string, args: string[]) =>
  execFileSync(command, args, { encoding: 'utf8', env: process.env, stdio: ['ignore', 'pipe', 'pipe'] });

/** The two lines of `xcodebuild -version`, such as "Xcode 27.2" and "27C5040e"; undefined when it does not run. */
export function xcode(): { name: string; build: string } | undefined {
  try {
    const [name = '', build = ''] = run('xcodebuild', ['-version']).split('\n');
    return { name: name.trim(), build: build.replace(/^Build version /, '').trim() };
  } catch {
    return undefined;
  }
}

/**
 * Whether bin/talkover may hand these arguments to Android, so that Xcode is not asked for. bin/talkover decides; a
 * call that is for iOS after all gets its answer from ios/run.sh.
 */
export function maybeAndroid(args: string[]): boolean {
  const at = args.indexOf('--udid');
  const udid = at < 0 ? '' : (args[at + 1] ?? '');
  return args.includes('--android') || (udid !== '' && !/^(booted|[0-9A-Fa-f-]{36})$/.test(udid));
}

/**
 * Checks macOS and, unless the call can be for Android, Xcode and an iOS runtime. Returns Xcode's build version, for
 * Android undefined; throws a TalkOverError with exit 2.
 */
export function checkEnvironment(args: string[]): string | undefined {
  const android = maybeAndroid(args);
  const need = oldest();
  const notReady = (sentence: string) => new TalkOverError(sentence, 2);
  if (process.platform !== 'darwin') {
    throw notReady(android ? 'TalkOver runs only on macOS, also for Android.' : 'TalkOver runs only on macOS: Xcode and the iOS Simulator need a Mac.');
  }
  if (android) return undefined;
  const found = xcode();
  if (!found) throw notReady(`TalkOver needs Xcode ${need} or later, and xcodebuild -version does not run on this Mac: npx talkover doctor shows why.`);
  if (!recent(found.name.replace(/^Xcode /, ''), need)) {
    throw notReady(`TalkOver needs Xcode ${need} or later, and xcodebuild -version says ${found.name || 'nothing'}.`);
  }
  let runtimes: { platform?: string; version?: string; isAvailable?: boolean }[] = [];
  try {
    runtimes = JSON.parse(run('xcrun', ['simctl', 'list', 'runtimes', '-j'])).runtimes ?? [];
  } catch {
    // no runtimes then; the sentence below says what to install
  }
  if (!runtimes.some((r) => r.platform === 'iOS' && r.isAvailable !== false && recent(r.version ?? '', need))) {
    throw notReady(`TalkOver needs an iOS simulator runtime of ${need} or later: install one in Xcode, under Settings, Components.`);
  }
  return found.build || 'unknown';
}
