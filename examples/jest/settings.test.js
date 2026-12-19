// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
// Walks Apple's Settings app with VoiceOver: only with TALKOVER_E2E=1, with Settings open on a booted simulator
// (TALKOVER_UDID, or the one booted simulator). VoiceOver speaks aloud.
const { walkAll } = require('talkover');

const walking = process.env.TALKOVER_E2E === '1' ? test : test.skip;

walking('VoiceOver starts at the heading of Settings, and has words for every stop', async () => {
  const stops = await walkAll({
    bundleId: 'com.apple.Preferences',
    udid: process.env.TALKOVER_UDID,
    maxSteps: 5,
    signal: AbortSignal.timeout(110_000), // Jest does not stop the walk when the test runs out of time
  });
  expect(stops[0].utterance).toMatch(/^Settings/);
  for (const stop of stops) expect(stop.utterance).toBeTruthy();
}, 120_000);
