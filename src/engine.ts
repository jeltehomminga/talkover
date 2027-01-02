// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
// Starts bin/talkover, which hands the command to ios/run.sh or android/run.sh, and stops it as Ctrl+C does:
// run.sh then turns VoiceOver or TalkBack off before it ends.
import { spawn, type ChildProcess } from 'node:child_process';
import { closeSync, openSync, readSync } from 'node:fs';
import { constants } from 'node:os';
import { join } from 'node:path';
import { StringDecoder } from 'node:string_decoder';
import { root, TalkOverError } from './environment.js';

export interface Run {
  child: ChildProcess;
  /** run.sh's exit code, or 128+n when signal n ended it. */
  exited: Promise<number>;
  /** What run.sh wrote on stderr so far; empty when stderr was passed through. */
  stderr(): string;
  /** Sends run.sh SIGINT unless it has ended, and waits for its end. */
  stop(): Promise<number>;
}

export interface StartOptions {
  env?: Record<string, string>;
  /** Also xcodebuild's output on stderr, from the log that run.sh names. */
  verbose?: boolean;
  /** pipe: the caller reads stdout, and stderr is kept for an error message; only late words are shown at once. */
  stdout: 'inherit' | 'pipe';
}

// android/run.sh's message about words that no line has. The words come from the app, so they can hold anything.
const lateWords = /^After step \d+ TalkBack also said .*, too late for its line\. No line has these words\.$/s;

export function start(args: string[], options: StartOptions): Run {
  const piped = options.stdout === 'pipe';
  // /bin/zsh -f, so that bin/talkover needs no executable bit; npm keeps that of both run.sh and lib/diff.zsh.
  const child = spawn('/bin/zsh', ['-f', join(root, 'bin', 'talkover'), ...args], {
    env: { ...process.env, ...options.env },
    stdio: [piped ? 'ignore' : 'inherit', options.stdout, piped || options.verbose ? 'pipe' : 'inherit'],
  });
  const showLate = piped && !options.verbose;
  const decoder = new StringDecoder(); // a chunk can end in the middle of a character
  let said = '';
  let unfinished = '';
  let tail: (() => void) | undefined;
  child.stderr?.on('data', (chunk: Buffer) => {
    const text = decoder.write(chunk);
    said += text;
    if (said.length > 65536) said = said.substring(said.length - 65536);
    if (!piped || options.verbose) process.stderr.write(chunk);
    const log = options.verbose && !tail && /^Output of xcodebuild: (.+)$/m.exec(said)?.[1];
    if (log) tail = follow(log);
    if (!showLate) return;
    const lines = (unfinished + text).split('\n');
    unfinished = lines.pop()!;
    for (const line of lines) if (lateWords.test(line)) process.stderr.write(`${line}\n`);
  });
  child.stderr?.once('end', () => {
    if (lateWords.test(unfinished)) process.stderr.write(`${unfinished}\n`);
  });
  const exited = new Promise<number>((resolve, reject) => {
    // Not Node's own error: it has the arguments, and an address among them can hold a password.
    child.once('error', ({ message }) => reject(new TalkOverError(`TalkOver did not start: ${message}.`, 1)));
    child.once('close', (code, signal) => {
      tail?.();
      resolve(code ?? 128 + (signal ? constants.signals[signal] : 0));
    });
  });
  exited.catch(() => {}); // a caller that awaits it still gets the error; no unhandled rejection before that
  return {
    child,
    exited,
    stderr: () => said,
    stop() {
      if (child.exitCode === null && child.signalCode === null) child.kill('SIGINT');
      child.stdout?.resume(); // the end line still comes; nobody reads it
      return exited;
    },
  };
}

/** Copies what is added to the file to stderr, every 200 ms, until the returned function is called. */
function follow(file: string): () => void {
  let fd: number | undefined;
  const buffer = Buffer.alloc(65536);
  const copy = () => {
    try {
      fd ??= openSync(file, 'r');
      let read: number;
      while ((read = readSync(fd, buffer)) > 0) process.stderr.write(buffer.subarray(0, read));
    } catch {
      // the log is not there yet
    }
  };
  const timer = setInterval(copy, 200);
  return () => {
    clearInterval(timer);
    copy();
    if (fd !== undefined) closeSync(fd);
  };
}
