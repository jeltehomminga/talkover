// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
// A copy of the built package in a temp folder, with the real bin/talkover, fake-run.sh as both of its run.sh and
// as lib/diff.zsh, and the fakes of xcodebuild, xcrun, xcode-select, pgrep and adb first on PATH.
import { copyFileSync, cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

export const repo = fileURLToPath(new URL('..', import.meta.url));
export const work = mkdtempSync(join(tmpdir(), 'talkover-test-'));
export const pkg = join(work, 'pkg');
export const home = join(work, 'home');
const fake = join(work, 'fake');

mkdirSync(join(pkg, 'bin'), { recursive: true });
mkdirSync(join(pkg, 'ios'));
mkdirSync(join(pkg, 'android'));
mkdirSync(join(pkg, 'lib'));
cpSync(join(repo, 'dist'), join(pkg, 'dist'), { recursive: true });
copyFileSync(join(repo, 'package.json'), join(pkg, 'package.json'));
for (const file of ['bin/talkover', 'android/adb.zsh']) copyFileSync(join(repo, file), join(pkg, file));
const fakeRun = join(repo, 'test', 'fake-run.sh');
for (const file of ['android/run.sh', 'lib/diff.zsh']) copyFileSync(fakeRun, join(pkg, file));

export const setOldest = (version: string) =>
  writeFileSync(join(pkg, 'ios', 'run.sh'), readFileSync(fakeRun, 'utf8').replace(/^oldest=.*/m, `oldest=${version}`), { mode: 0o755 });

delete process.env.TALKOVER_UDID; // the caller's own, for a real walk
export const env = { PATH: `${join(repo, 'test', 'bin')}:${process.env.PATH}`, HOME: home, FAKE: fake };

/** A clean state for fake-run.sh, and run.sh's oldest back at 27.2. */
export function reset() {
  rmSync(fake, { recursive: true, force: true });
  mkdirSync(fake);
  setOldest('27.2');
}

/** What fake-run.sh kept, such as its args; undefined when it did not run. */
export const kept = (name: string) =>
  existsSync(join(fake, name)) ? readFileSync(join(fake, name), 'utf8').replace(/\n$/, '') : undefined;

export const cleanup = () => rmSync(work, { recursive: true, force: true });
