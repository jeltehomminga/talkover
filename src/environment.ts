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
const run = (command: string, args: string[], env: Record<string, string> = {}) =>
  execFileSync(command, args, { encoding: 'utf8', env: { ...process.env, ...env }, stdio: ['ignore', 'pipe', 'pipe'] });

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
 * Where bin/talkover sends this call: "ios" or "android" and the emulator it found, and on a second line what it tells
 * the caller. The call gets the answer back in TALKOVER_GOES, so that simctl and adb are asked once.
 */
export function goesTo(args: string[]): string {
  if (process.platform !== 'darwin') {
    throw new TalkOverError('TalkOver runs only on macOS, also for Android: Xcode and the iOS Simulator need a Mac.', 2);
  }
  if (args.join().includes('\0')) throw new TalkOverError('No option can have a null byte.', 1);
  try {
    return run('/bin/zsh', ['-f', join(root, 'bin', 'talkover'), ...args], { TALKOVER_GOES: 'ask' }).trimEnd();
  } catch (error) {
    // Node's own error has the arguments, and an address among them can hold a password.
    const { code, signal, status } = error as { code?: string; signal?: string; status?: number };
    throw new TalkOverError(`TalkOver could not find out whether to use iOS or Android: bin/talkover failed (${code ?? signal ?? status}).`, 1);
  }
}

export const isAndroid = (goes: string) => goes.startsWith('android');

/**
 * Checks Xcode and an iOS runtime, unless the call goes to Android. Returns Xcode's build version, for Android
 * undefined; throws a TalkOverError with exit 2.
 */
export function checkEnvironment(goes: string): string | undefined {
  if (isAndroid(goes)) return undefined;
  const need = oldest();
  const [, note] = goes.split('\n');
  const notReady = (sentence: string) => new TalkOverError(note ? `${note}\n${sentence}` : sentence, 2);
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
