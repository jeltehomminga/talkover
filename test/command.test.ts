// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { after, beforeEach, test } from 'node:test';
import { cleanup, env, home, kept, pkg, repo, reset, setOldest } from './fakes.ts';

after(cleanup);
beforeEach(reset);

const version: string = JSON.parse(readFileSync(join(repo, 'package.json'), 'utf8')).version;

const talkover = (args: string[], extra: Record<string, string> = {}, node: string[] = []) =>
  spawnSync(process.execPath, [...node, join(pkg, 'dist', 'cli.js'), ...args], {
    env: { ...process.env, ...env, ...extra },
    encoding: 'utf8',
  });

test('walk: the arguments without --verbose, the build folder, stdout byte for byte, the exit code', () => {
  const run = talkover(['walk', '--bundle-id', 'x', '--max-steps', '3', '--verbose']);
  assert.equal(run.status, 0);
  assert.equal(kept('args'), 'walk --bundle-id x --max-steps 3');
  assert.equal(kept('build-dir'), join(home, 'Library', 'Caches', 'talkover', '27C5040e', version));
  assert.equal(run.stdout.split('\n').length, 6);
  assert.match(run.stdout, /^\{"type":"start","schemaVersion":1,"runner":"0.7.0",/);
});

test('--open and --text reach run.sh as they are, the link as one argument', () => {
  const args = ['walk', '--open', `shop://a b?q="1"&r='$(x)'`, '--text'];
  assert.equal(talkover(args).status, 0);
  assert.equal(kept('argv'), args.join('\n'));
});

test('an address reaches run.sh as it is, in any place, also before --help', () => {
  for (const args of [['walk', 'https://example.com/?a=1&b=$(x)', '--text'], ['walk', '--text', 'localhost:3000']]) {
    assert.equal(talkover(args).status, 0);
    assert.equal(kept('argv'), args.join('\n'));
  }
  assert.match(talkover(['walk', 'https://example.com', '--help']).stdout, /^ {2}npx talkover walk https:\/\/example\.com$/m);
});

test('a clone sets no TALKOVER_BUILD_DIR: run.sh builds in its ios/build', () => {
  writeFileSync(join(pkg, '.git'), 'gitdir: elsewhere\n');
  try {
    assert.equal(talkover(['walk', '--bundle-id', 'x']).status, 0);
    assert.equal(kept('build-dir'), 'unset');
  } finally {
    rmSync(join(pkg, '.git'));
  }
});

test("the caller's own TALKOVER_BUILD_DIR is kept", () => {
  talkover(['walk', '--bundle-id', 'x'], { TALKOVER_BUILD_DIR: '/mine' });
  assert.equal(kept('build-dir'), '/mine');
});

test("run.sh's exit code, and 128+n for a signal", () => {
  assert.equal(talkover(['walk', '--bundle-id', 'x'], { FAKE_RUN: 'error' }).status, 1);
  assert.equal(talkover(['walk', '--bundle-id', 'x'], { FAKE_RUN: 'signal' }).status, 143);
});

test('doctor and diff need no guard', () => {
  for (const command of ['doctor', 'diff']) {
    assert.equal(talkover([command], { FAKE_XCODE: '26.4' }).status, 0);
    assert.equal(kept('args'), command === 'diff' ? '' : command);
  }
});

test('the guard: one line, exit 2, no stack trace, nothing started; Xcode and iOS 27.10 pass', () => {
  const refusals: [Record<string, string>, string[], RegExp][] = [
    [{}, ['--import', 'data:text/javascript,Object.defineProperty(process,"platform",{value:"linux"})'], /only on macOS/],
    [{ FAKE_XCODE: '26.4' }, [], /needs Xcode 27\.2 or later, and xcodebuild -version says Xcode 26\.4\./],
    [{ FAKE_IOS: '27.1' }, [], /needs an iOS simulator runtime of 27\.2 or later/],
  ];
  for (const [extra, node, words] of refusals) {
    const run = talkover(['walk', '--bundle-id', 'x'], extra, node);
    assert.equal(run.status, 2);
    assert.equal(run.stdout, '');
    assert.match(run.stderr, words);
    assert.match(run.stderr, /^[^\n]* How to set it up: https:\/\/jeltehomminga\.github\.io\/talkover\/quick-start\/\n$/);
    assert.equal(kept('args'), undefined);
  }
  assert.equal(talkover(['walk', '--bundle-id', 'x'], { FAKE_XCODE: '27.10', FAKE_IOS: '27.10' }).status, 0);
});

test('Android needs no Xcode, and builds in a folder by the version; the UDID of a simulator does need it', () => {
  for (const args of [['walk', '--udid', 'emulator-5554', '--silent'], ['walk', '--android'], ['doctor', '--udid', 'emulator-5554']]) {
    assert.equal(talkover(args, { FAKE_XCODE: 'none' }).status, 0);
    assert.equal(kept('platform'), 'android');
    assert.equal(kept('args'), args.join(' '));
    assert.equal(kept('build-dir'), join(home, 'Library', 'Caches', 'talkover', version));
  }
  reset();
  const linux = ['--import', 'data:text/javascript,Object.defineProperty(process,"platform",{value:"linux"})'];
  assert.equal(talkover(['walk', '--android'], {}, linux).status, 2);
  assert.equal(kept('args'), undefined);
  for (const udid of ['booted', 'AAAAAAAA-0000-0000-0000-00000000000A']) {
    assert.equal(talkover(['walk', '--udid', udid], { FAKE_XCODE: 'none' }).status, 2);
    assert.equal(kept('args'), undefined);
  }
});

test('no simulator is booted: the emulator, with Xcode and without; a booted simulator goes first', () => {
  const emulator = { FAKE_DEVICE: 'emulator-5554', FAKE_BOOTED: 'none' };
  for (const extra of [{ FAKE_XCODE: 'none' }, {}]) {
    for (const command of ['walk', 'doctor']) {
      const run = talkover([command], { ...emulator, ...extra });
      assert.equal(run.status, 0);
      assert.equal(run.stderr, 'No simulator is booted: using the Android emulator emulator-5554.\n');
      assert.equal(kept('platform'), 'android');
      assert.equal(kept('args'), `${command} --udid emulator-5554`);
      assert.equal(kept('build-dir'), join(home, 'Library', 'Caches', 'talkover', version));
    }
  }
  assert.equal(talkover(['walk'], { FAKE_DEVICE: 'emulator-5554' }).stderr, '');
  assert.equal(kept('platform'), 'ios');
  assert.equal(kept('args'), 'walk');
});

test('only a phone, and no Xcode: the guard, and how to walk the phone', () => {
  const run = talkover(['walk'], { FAKE_DEVICE: 'R5CT1234', FAKE_XCODE: 'none' });
  assert.equal(run.status, 2);
  assert.match(run.stderr, /^adb shows a phone .* add --android .*\nTalkOver needs Xcode 27\.2 or later/);
  assert.equal(kept('args'), undefined);
});

test('the oldest version comes from run.sh', () => {
  setOldest('28.0');
  const run = talkover(['walk', '--bundle-id', 'x'], { FAKE_XCODE: '27.10' });
  assert.equal(run.status, 2);
  assert.match(run.stderr, /needs Xcode 28\.0 or later/);
});

test('cache clear removes ~/Library/Caches/talkover and names it', () => {
  const cache = join(home, 'Library', 'Caches', 'talkover');
  mkdirSync(join(cache, '27C5040e', '0.7.0'), { recursive: true });
  const run = talkover(['cache', 'clear']);
  assert.equal(run.status, 0);
  assert.equal(run.stderr, `Removed ${cache}.\n`);
  assert.equal(existsSync(cache), false);
  assert.match(talkover(['cache', 'clear']).stderr, /^Nothing to remove/);
});

test('--version, and --help with the exit codes and the docs', () => {
  assert.equal(talkover(['--version']).stdout, `${version}\n`);
  const run = talkover(['--help']);
  assert.equal(run.status, 0);
  assert.match(run.stdout, /\n  2      not ready: /);
  for (const word of ['--open <link>', '--captions shows', '--text', 'TALKOVER_UDID']) assert.ok(run.stdout.includes(word), word);
  assert.match(run.stdout, /https:\/\/jeltehomminga\.github\.io\/talkover\/\n$/);
});

test('--help and -h after a command: the same help, no device or Xcode is asked for, and nothing starts or is removed', () => {
  const help = talkover(['--help']).stdout;
  const cache = join(home, 'Library', 'Caches', 'talkover');
  mkdirSync(cache, { recursive: true });
  for (const args of [['walk', '--help'], ['walk', '--udid', 'x', '--text', '-h'], ['walk', '--captions', '-h'], ['walk', '--android', '--help'], ['audit', '-h'], ['tree', '--help'],
    ['turn', '--help'], ['doctor', '-h'], ['cache', '--help'], ['cache', 'clear', '-h']]) {
    const run = talkover(args, { FAKE_XCODE: 'none', FAKE_DEVICE: 'emulator-5554', FAKE_BOOTED: 'none' });
    assert.deepEqual([run.status, run.stdout, run.stderr], [0, help, ''], args.join(' '));
    assert.equal(kept('asked'), undefined);
    assert.equal(kept('args'), undefined);
  }
  assert.ok(existsSync(cache));
});

test('the value of an option stays a value, also -h', () => {
  for (const args of [['walk', '--out', '-h'], ['walk', '--out', '--help']]) {
    assert.equal(talkover(args).status, 0);
    assert.equal(kept('argv'), args.join('\n'));
  }
});

test("package.json has the version of Run.swift and of the README's CI line", () => {
  const swift = /static let version = "([^"]+)"/.exec(readFileSync(join(repo, 'ios', 'TalkOverRunner', 'Run.swift'), 'utf8'));
  assert.equal(version, swift?.[1]);
  const readme = /uses: jeltehomminga\/talkover@v([\d.]+)/.exec(readFileSync(join(repo, 'README.md'), 'utf8'));
  assert.equal(version, readme?.[1]);
});

test('the packed files: dist, both run.sh and what they build, and nothing else', () => {
  const packed = JSON.parse(execFileSync('npm', ['pack', '--dry-run', '--json', '--ignore-scripts'], { cwd: repo, encoding: 'utf8' }));
  const sources = execFileSync('git', ['ls-files', 'bin/talkover', 'lib/diff.zsh', 'android/run.sh', 'android/device.sh',
    'android/adb.zsh', 'android/helper', 'ios/run.sh', 'ios/TalkOverRunner', 'ios/TalkOver.xcodeproj/project.pbxproj', 'ios/TalkOver.xcodeproj/xcshareddata', 'schema', 'LICENSE', 'NOTICE',
    'README.md', 'package.json'], { cwd: repo, encoding: 'utf8' }).trim().split('\n');
  const built = (names: string[]) => [...names.flatMap((name) => [`${name}.d.ts`, `${name}.js`]), 'root.cjs', 'root.d.cts'];
  const dist = [...built(['cache', 'cli', 'engine', 'environment', 'index']),
    ...[...built(['cache', 'engine', 'environment', 'index']), 'package.json'].map((file) => `cjs/${file}`)];
  const expected = [...sources, ...dist.map((file) => `dist/${file}`)].sort();
  assert.deepEqual(packed[0].files.map((file: { path: string }) => file.path).sort(), expected);
});
