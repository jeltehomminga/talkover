// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import assert from 'node:assert/strict';
import { ChildProcess } from 'node:child_process';
import { copyFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { after, beforeEach, test } from 'node:test';
import { inspect } from 'node:util';
import type { End, Heard } from '../src/index.ts';
import { cleanup, env, kept, pkg, repo, reset } from './fakes.ts';

after(cleanup);
beforeEach(() => {
  reset();
  delete process.env.FAKE_RUN;
  delete process.env.FAKE_XCODE;
  delete process.env.FAKE_DEVICE;
  delete process.env.FAKE_STDERR;
});
Object.assign(process.env, env);
const { walk, walkAll, TalkOverError } = (await import(join(pkg, 'dist', 'index.js'))) as typeof import('../src/index.ts');

const gone = (pid: number) => {
  try {
    process.kill(pid, 0);
    return false;
  } catch {
    return true;
  }
};

test('walkAll: the arguments, one stop per step line without type and schemaVersion, no stay line', async () => {
  const stops = await walkAll({ bundleId: 'x', udid: 'U', maxSteps: 5, pause: 0.5 });
  assert.equal(kept('args'), 'walk --udid U --bundle-id x --max-steps 5 --pause 0.5');
  assert.deepEqual(stops.map(({ timestamp, ...stop }) => stop), [
    { index: 1, utterance: 'Stop 1', possiblyTruncated: false, moved: true, ring: { x: 16, y: 119.67, width: 133, height: 40.67 }, seconds: 0.5 },
    { index: 2, utterance: null, error: 'noSpeech', moved: null, ring: null, seconds: 1.5, picture: '002.png' },
  ]);
  assert.ok(stops.every((stop) => !Number.isNaN(Date.parse(stop.timestamp))));
});

test('walkAll without options: the app in front, which run.sh finds', async () => {
  await walkAll();
  assert.equal(kept('args'), 'walk');
});

test('Android: without Xcode, with --android and --silent, the texts of a stop, and what was missed between stops', async () => {
  Object.assign(process.env, { FAKE_XCODE: 'none', FAKE_RUN: 'texts' });
  let end: End | undefined;
  const [stop] = await walkAll({ android: true, silent: true, onEnd: (line) => (end = line) });
  assert.equal(kept('args'), 'walk --android --silent');
  assert.deepEqual(stop.texts, ['Pay. Button', 'Double-tap to activate']);
  assert.deepEqual(end?.notReached?.between?.map(({ label }) => label), ['Milk']);
  await walkAll({ udid: 'emulator-5554' });
  assert.equal(kept('args'), 'walk --udid emulator-5554');
  process.env.FAKE_DEVICE = 'emulator-5556';
  await walkAll();
  assert.equal(kept('args'), 'walk --udid emulator-5556');
});

test('captions: the option, on iOS and on Android', async () => {
  await walkAll({ udid: 'U', captions: true });
  assert.equal(kept('args'), 'walk --udid U --captions');
  await walkAll({ udid: 'emulator-5554', captions: true, pictures: 'p' });
  assert.equal(kept('args'), 'walk --udid emulator-5554 --pictures p --captions');
  await walkAll({ udid: 'U', captions: false });
  assert.equal(kept('args'), 'walk --udid U');
});

test('open: the link as one argument, and exit code 2 when it does not open', async () => {
  await walkAll({ open: `shop://a b?q="1"&r='$(x)'` });
  assert.equal(kept('argv'), `walk\n--open\nshop://a b?q="1"&r='$(x)'`);
  process.env.FAKE_RUN = 'not-opened';
  await assert.rejects(walkAll({ open: 'none://' }), { name: 'TalkOverError', exitCode: 2, message: 'No app opens the link.' });
});

test('url: the address as the first argument, never an option, and not together with open', async () => {
  await walkAll({ url: `https://example.com/?q='$(x)'&b=1 2`, udid: 'emulator-5554' });
  assert.equal(kept('argv'), `walk\nhttps://example.com/?q='$(x)'&b=1 2\n--udid\nemulator-5554`);
  reset();
  for (const options of [{ url: 'https://example.com', open: 'shop://' }, { url: '--out' }, { url: '' }, { url: 'https://me:secret@example.com/\0' }]) {
    await assert.rejects(walkAll(options), { name: 'TalkOverError', exitCode: 1, message: /^(Give url or open, not both\.|url has to be a web page, such as https:\/\/example\.com\.$)/ });
    assert.equal(kept('args'), undefined);
  }
});

const withoutAddress = (message: RegExp) => (error: InstanceType<typeof TalkOverError>) => {
  assert.ok(error instanceof TalkOverError);
  assert.equal(error.exitCode, 1);
  assert.match(error.message, message);
  assert.doesNotMatch(inspect(error), /secret/);
  return true;
};

test('no address in the error when bin/talkover fails', async () => {
  const command = join(pkg, 'bin', 'talkover');
  writeFileSync(command, 'print -r -u 2 -- "$@"; exit 3');
  try {
    for (const options of [{ url: 'https://me:secret@example.com' }, { open: 'shop://me:secret@basket' }]) {
      await assert.rejects(walkAll(options), withoutAddress(/^TalkOver could not find out .* failed \(3\)\.$/));
    }
  } finally {
    copyFileSync(join(repo, 'bin', 'talkover'), command);
  }
});

test('no address in the error for a null byte', async () => {
  await assert.rejects(walkAll({ open: 'shop://me:secret@basket/\0' }), withoutAddress(/^No option can have a null byte\.$/));
});

test('no address in the error when the walk cannot start', async (t) => {
  const { spawn } = ChildProcess.prototype as unknown as { spawn(options: object): number };
  t.mock.method(ChildProcess.prototype as unknown as { spawn: typeof spawn }, 'spawn', function (this: ChildProcess, options: object) {
    return spawn.call(this, { ...options, file: '/none' });
  });
  await assert.rejects(walkAll({ url: 'https://me:secret@example.com' }), withoutAddress(/^TalkOver did not start: spawn \/none ENOENT\.$/));
});

test('onHeard: what was said by itself, with the stop it came at; the stops are as they were', async () => {
  process.env.FAKE_RUN = 'heard';
  const heard: Heard[] = [];
  let end: End | undefined;
  const stops = await walkAll({ url: 'localhost:3000', onHeard: (line) => heard.push(line), onEnd: (line) => (end = line) });
  assert.deepEqual(heard.map(({ timestamp, ...line }) => line), [{ utterance: 'In 26 minutes', index: 1 }]);
  assert.ok(!Number.isNaN(Date.parse(heard[0].timestamp)));
  assert.equal(end?.reason, 'page-end');
  assert.deepEqual(stops.map(({ index, utterance }) => [index, utterance]), [[1, 'Stop 1'], [2, 'Stop 2']]);
  assert.equal((await walkAll({ url: 'localhost:3000' })).length, 2);
});

test('an error leaves out the message that the walk was busy', async () => {
  process.env.FAKE_RUN = 'busy';
  await assert.rejects(walkAll(), { message: 'Installing the helper.\nThe walk did not start: TalkBack did not come on.' });
});

test('late words on stderr: only their lines, whole and once, also cut in two or without a newline; with verbose everything', async (t) => {
  const late = (words: string) => `After step 12 TalkBack also said ${words}, too late for its line. No line has these words.`;
  const shown = [late('"Pay"'), late(`"it's \u2028 ${late('"x"')}"`), late('"Last"')];
  const said = [
    'Building the helper first.',
    `The app says ${late('"Pay"')}`,
    `${late('"Pay"')} Walk again.`,
    late('"Pay"').replace('12', 'x'),
    'After step 12 TalkBack went off.',
    ...shown,
  ].join('\n');
  let written: Buffer[] = [];
  t.mock.method(process.stderr, 'write', (chunk: string | Uint8Array) => written.push(Buffer.from(chunk as string)) > 0);
  process.env.FAKE_STDERR = said.replace('TalkBack also said "it', 'TalkBack al|so said "it');
  await walkAll();
  assert.equal(Buffer.concat(written).toString(), `${shown.join('\n')}\n`);
  written = [];
  await walkAll({ verbose: true });
  assert.equal(Buffer.concat(written).toString(), said);
});

test('late words: a character that comes in two pieces', async (t) => {
  const written: string[] = [];
  t.mock.method(process.stderr, 'write', (chunk: string) => written.push(chunk) > 0);
  process.env.FAKE_RUN = 'cut-character';
  await walkAll();
  assert.deepEqual(written, ['After step 1 TalkBack also said "Café", too late for its line. No line has these words.\n']);
});

test('onEnd: why the walk ended', async () => {
  let end: unknown;
  await walkAll({ bundleId: 'x', onEnd: (line) => (end = line) });
  assert.deepEqual(end, { reason: 'limit', steps: 2 });
});

test('an end line with an error, or none: a TalkOverError with the message from stderr and the exit code', async () => {
  process.env.FAKE_RUN = 'error';
  await assert.rejects(walkAll({ bundleId: 'x' }), { name: 'TalkOverError', exitCode: 1, message: /The app "x" is not running\./ });
  process.env.FAKE_RUN = 'no-end';
  await assert.rejects(walkAll({ bundleId: 'x' }), TalkOverError);
});

test('not ready: a TalkOverError with exit code 2, and nothing started', async () => {
  process.env.FAKE_XCODE = '26.4';
  await assert.rejects(walkAll({ bundleId: 'x' }), { name: 'TalkOverError', exitCode: 2 });
  assert.equal(kept('args'), undefined);
});

test('break: run.sh gets SIGINT, the loop ends after run.sh, and nothing runs on', async () => {
  process.env.FAKE_RUN = 'long';
  for await (const stop of walk({ bundleId: 'x' })) {
    assert.equal(stop.index, 1);
    break;
  }
  assert.equal(kept('signal'), 'INT');
  assert.equal(kept('ended'), '');
  assert.ok(gone(Number(kept('pid'))));
});

test('abort: the same, and the loop throws an AbortError', async () => {
  process.env.FAKE_RUN = 'long';
  const controller = new AbortController();
  const stops: number[] = [];
  await assert.rejects(async () => {
    for await (const stop of walk({ bundleId: 'x', signal: controller.signal })) {
      stops.push(stop.index);
      if (stop.index === 2) controller.abort();
    }
  }, { name: 'AbortError' });
  assert.equal(kept('signal'), 'INT');
  assert.equal(kept('ended'), '');
  assert.ok(gone(Number(kept('pid'))));
  assert.deepEqual(stops, [1, 2]);
});
