// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { copyFileSync, readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { after, beforeEach, test } from 'node:test';
import { pathToFileURL } from 'node:url';
import { cleanup, env, kept, pkg, repo, reset } from './fakes.ts';

after(cleanup);
beforeEach(reset);
Object.assign(process.env, env);
const require = createRequire(import.meta.url);
const { walk, walkAll } = require(join(pkg, 'dist', 'cjs', 'index.js')) as typeof import('../src/index.ts');

test('the package name: import gives the ES module build, require the CommonJS one, and package.json', () => {
  assert.equal(import.meta.resolve('talkover'), pathToFileURL(join(repo, 'dist', 'index.js')).href);
  assert.equal(require.resolve('talkover'), join(repo, 'dist', 'cjs', 'index.js'));
  assert.equal(require.resolve('talkover/package.json'), join(repo, 'package.json'));
  assert.equal(typeof walk, 'function');
  assert.equal(typeof walkAll, 'function');
});

test('walkAll through the CommonJS build finds bin/talkover', async () => {
  const stops = await walkAll({ bundleId: 'x', udid: 'U' });
  assert.equal(kept('args'), 'walk --udid U --bundle-id x');
  assert.equal(stops.length, 2);
});

test('TALKOVER_UDID reaches bin/talkover when it is asked and when it walks, also from a copy of process.env, as in Jest', async () => {
  const command = join(pkg, 'bin', 'talkover');
  copyFileSync(command, `${command}-real`);
  writeFileSync(command, 'print -r -- "$TALKOVER_GOES[1,3] $TALKOVER_UDID" >> $FAKE/calls\nexec /bin/zsh -f "$0-real" "$@"\n');
  const copy = Object.create(process, { env: { value: { ...process.env, TALKOVER_UDID: 'U' } } });
  // Each file of the package gets the copy as its process, as Jest does it.
  const load = (file: string): any => {
    const module = { exports: {} };
    const inner = (name: string) => (name.startsWith('.') ? load(join(dirname(file), name)) : require(name));
    new Function('module', 'exports', 'require', 'process', '__dirname', readFileSync(file, 'utf8'))(
      module, module.exports, inner, copy, dirname(file));
    return module.exports;
  };
  await load(join(pkg, 'dist', 'cjs', 'index.js')).walkAll();
  assert.equal(kept('calls'), 'ask U\nios U');
  assert.equal(process.env.TALKOVER_UDID, undefined);
});

test('the types of the require side: a .cts file that requires talkover', () => {
  // node16, as nodenext lets a .cts file require ES module types and so would not notice them here.
  const tsc = spawnSync(join(repo, 'node_modules', '.bin', 'tsc'), ['--ignoreConfig', '--noEmit', '--strict',
    '--module', 'node16', '--types', 'node', '--skipLibCheck', 'test/require.cts'], { cwd: repo, encoding: 'utf8' });
  assert.equal(tsc.stdout, '');
  assert.equal(tsc.status, 0);
});
