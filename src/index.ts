// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
// The JavaScript API: walk() yields what VoiceOver, or TalkBack on Android, says at each stop, walkAll() collects it.
import { createInterface } from 'node:readline';
import { buildEnv } from './cache.js';
import { start } from './engine.js';
import { checkEnvironment, goesTo, TalkOverError } from './environment.js';

export { TalkOverError };

export interface WalkOptions {
  /** A running app, such as com.apple.Preferences; without it, the app in front. On Android the package of the app in front. */
  bundleId?: string;
  /**
   * The simulator, or the serial of an Android emulator. Without it, the one that TALKOVER_UDID in the environment names;
   * without that, the one booted simulator with iOS 27.2 or later, and when none is booted, the one Android emulator that runs.
   */
  udid?: string;
  /**
   * A link that is opened first, such as basket://orders. The walk begins when the app is in front and the screen stands
   * still, or after about 10 seconds all the same; for a web page, as with `url`. The app is not stopped before. When no app opens the link, iOS asks
   * "Open in …?", or Android asks which app, the walk throws a TalkOverError with exitCode 2.
   */
  open?: string;
  /**
   * A web page to walk, such as https://example.com or localhost:3000, in Safari on iOS and in Chrome on Android. The walk
   * goes from its first to its last element, at most 500 moves without `maxSteps`. When the page is not there after 30
   * seconds, or the walk does not get to its end (`stayed`), the walk throws a TalkOverError. Not together with `open`.
   */
  url?: string;
  /** Walk the one Android device that adb shows. Not needed with its serial in `udid`. */
  android?: boolean;
  /** Only on Android: without TalkBack's voice. */
  silent?: boolean;
  /** Shows on the screen of the device what the screen reader says, also in `pictures`. */
  captions?: boolean;
  /** The walk stops after this many moves; 200 by default, 500 on a web page. */
  maxSteps?: number;
  /** Not on Android. */
  maxRepeats?: number;
  /** Not on Android. */
  maxSilent?: number;
  /** Seconds to wait after each stop, from 0 to 10, so that the voice can finish. */
  pause?: number;
  /** A folder for a screenshot of each stop, relative to the current folder. */
  pictures?: string;
  signal?: AbortSignal;
  /** Gets the walk's `end` line, also when that says `error`. Not called after a `break`, which does not wait for it. */
  onEnd?: (end: End) => void;
  /** Gets what was said by itself during the walk, such as a live region of a web page. On Android only on a web page: in an app, the stop has these words. */
  onHeard?: (heard: Heard) => void;
  /** Also run.sh's messages and xcodebuild's output on stderr. Words that TalkBack said too late for a line are there without it too. */
  verbose?: boolean;
}

/** The frame of VoiceOver's ring around the element, in points. On Android that of the element, in dp. */
export interface Ring {
  x: number;
  y: number;
  width: number;
  height: number;
}

/** One `step` line of the walk, as https://jeltehomminga.github.io/talkover/json-output/ describes it. */
export interface Utterance {
  index: number;
  /** What was said, or null when nothing was. */
  utterance: string | null;
  /** Only on Android, when TalkBack said more than one text here: each on its own. `utterance` has them all. */
  texts?: string[];
  /** Only with a text: true when it is exactly 64 UTF-16 units long, where VoiceOver sometimes cuts it off. */
  possiblyTruncated?: boolean;
  /** Only without a text: "noSpeech". */
  error?: string;
  /** Only on Android, and only as true: the element has words in the app, and TalkBack said none of them in time. Walk again. */
  nameNotHeard?: true;
  /** Only above 0: the same text again after a move that the screen could not show. */
  repeat?: number;
  moved: boolean | null;
  ring: Ring | null;
  seconds: number;
  /** Only with `pictures`: the file of the screenshot in that folder. */
  picture?: string;
  /** When your loop got the stop, as an ISO time. */
  timestamp: string;
}

/** One `heard` line of the walk: what came without a move, such as "Your order is here in 26 minutes". */
export interface Heard {
  utterance: string;
  /** The `index` of the stop during which it came. */
  index: number;
  /** When it reached your code, as an ISO time. */
  timestamp: string;
}

/** An element of the app's tree that VoiceOver or TalkBack was not on. */
export interface MissedElement {
  /** Apple's name of the kind, such as "button"; on Android the last part of the class, such as "Button". */
  type: string;
  label: string;
  identifier: string;
  /** In points, on Android in dp. */
  frame: Ring;
}

/** The `end` line of a walk. `limit`: it was cut off at maxSteps, so the screen may go on. `page-end`: it got to the end of the web page. */
export interface End {
  reason: 'stayed' | 'page-end' | 'repeat' | 'silent' | 'limit' | 'error';
  steps: number;
  /** Only with `error`. */
  message?: string;
  /** Only when elements were missed: those above the first stop and below the last one, and on Android those `between` or beside them. Without it, some can still be missed. */
  notReached?: { before: MissedElement[]; after: MissedElement[]; between?: MissedElement[] };
}

const flags = (options: WalkOptions) => [
  ...(options.url === undefined ? [] : [options.url]),
  ...(
    [
      ['--udid', options.udid],
      ['--bundle-id', options.bundleId],
      ['--open', options.open],
      ['--max-steps', options.maxSteps],
      ['--max-repeats', options.maxRepeats],
      ['--max-silent', options.maxSilent],
      ['--pause', options.pause],
      ['--pictures', options.pictures],
    ] as const
  ).flatMap(([flag, value]) => (value === undefined ? [] : [flag, String(value)])),
  ...(options.android ? ['--android'] : []),
  ...(options.silent ? ['--silent'] : []),
  ...(options.captions ? ['--captions'] : []),
];

/**
 * Walks the screen with VoiceOver, or TalkBack on Android, and yields one Utterance per stop. Throws a TalkOverError
 * when the walk cannot run or ends with an error. An abort, a `break` or a throw in the loop stops the walk as
 * Ctrl+C does, and waits until VoiceOver or TalkBack is off again.
 */
export async function* walk(options: WalkOptions = {}): AsyncGenerator<Utterance, void, undefined> {
  options.signal?.throwIfAborted();
  // As a word without an option, it must not become one.
  if (options.url !== undefined && !/^[a-z0-9][^\0]*$/i.test(options.url)) throw new TalkOverError('url has to be a web page, such as https://example.com.', 1);
  if (options.url !== undefined && options.open !== undefined) throw new TalkOverError('Give url or open, not both.', 1);
  const args = ['walk', ...flags(options)];
  const goes = goesTo(args);
  const run = start(args, {
    env: { TALKOVER_GOES: goes, ...buildEnv(checkEnvironment(goes)) },
    stdout: 'pipe',
    verbose: options.verbose,
  });
  const abort = () => void run.stop();
  options.signal?.addEventListener('abort', abort, { once: true });
  let end: End | undefined;
  let index = 0;
  try {
    for await (const text of createInterface({ input: run.child.stdout!, crlfDelay: Infinity })) {
      const { type, schemaVersion, ...line } = JSON.parse(text);
      const timestamp = new Date().toISOString();
      // After an abort, the lines up to the end are read but no longer yielded.
      if (type === 'step' && !options.signal?.aborted) {
        index = line.index;
        yield { ...line, timestamp };
      }
      if (type === 'heard' && !options.signal?.aborted) options.onHeard?.({ ...line, index, timestamp });
      if (type === 'end') {
        end = line as End;
        options.onEnd?.(end);
      }
    }
    const code = await run.exited;
    options.signal?.throwIfAborted();
    if (code !== 0 || !end || end.reason === 'error') {
      const said = run.stderr().replace(/^(Output of xcodebuild: |The walk is still busy: ).*(\n|$)/gm, '').trim();
      throw new TalkOverError(said || end?.message || `The walk ended with exit code ${code}.`, code || 1);
    }
  } finally {
    options.signal?.removeEventListener('abort', abort);
    await run.stop();
  }
}

/** Walks the screen and returns every stop. */
export async function walkAll(options: WalkOptions = {}): Promise<Utterance[]> {
  const stops: Utterance[] = [];
  for await (const stop of walk(options)) stops.push(stop);
  return stops;
}
