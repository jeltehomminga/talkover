// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import assert from 'node:assert/strict';
import { join } from 'node:path';
import { after, beforeEach, test } from 'node:test';
import type { End } from '../src/index.ts';
import { cleanup, env, kept, pkg, reset } from './fakes.ts';

after(cleanup);
beforeEach(() => {
  reset();
  delete process.env.FAKE_RUN;
  delete process.env.FAKE_XCODE;
  delete process.env.FAKE_DEVICE;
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
