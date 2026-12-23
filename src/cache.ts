// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
// Where npm's talkover builds: the runner in one folder per Xcode build and TalkOver version, so that each builds
// once, and Android's helper, which needs no Xcode, in one per TalkOver version.
import { existsSync, rmSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { root, version } from './environment.js';

export const cacheRoot = () => join(homedir(), 'Library', 'Caches', 'talkover');

/** The folder for run.sh's TALKOVER_BUILD_DIR; without an Xcode build that for Android, in which it makes a folder android. */
export const buildDir = (xcodeBuild = '') => join(cacheRoot(), xcodeBuild, version);

/**
 * TALKOVER_BUILD_DIR for run.sh. None in a clone (its edited runner builds in ios/build, not in a version's folder),
 * or when the caller set it.
 */
export const buildEnv = (xcodeBuild?: string): Record<string, string> =>
  process.env.TALKOVER_BUILD_DIR || existsSync(join(root, '.git')) ? {} : { TALKOVER_BUILD_DIR: buildDir(xcodeBuild) };

/** Removes every build. Returns the folder it removed, or undefined when there was none. */
export function clearCache(): string | undefined {
  const folder = cacheRoot();
  if (!existsSync(folder)) return undefined;
  rmSync(folder, { recursive: true, force: true });
  return folder;
}
