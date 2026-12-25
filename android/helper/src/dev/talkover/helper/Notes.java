// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
package dev.talkover.helper;

import android.os.SystemClock;
import java.util.ArrayList;
import org.json.JSONException;
import org.json.JSONObject;

/** What the two services saw, in order. In memory only: nothing of it is written on the device. */
final class Notes {
  private static final ArrayList<JSONObject> notes = new ArrayList<>();

  static synchronized void add(String type, JSONObject note) throws JSONException {
    notes.add(note.put("type", type).put("at", SystemClock.uptimeMillis()));
    Notes.class.notifyAll();
  }

  static synchronized void clear() {
    notes.clear();
  }

  static synchronized int count() {
    return notes.size();
  }

  static synchronized ArrayList<JSONObject> after(int n) {
    return new ArrayList<>(notes.subList(Math.min(n, notes.size()), notes.size()));
  }

  /** For how long TalkBack is on an element that it came to after note n without a word about it; 0 when that is not so. */
  static synchronized long silence(int n, boolean touch) throws JSONException {
    long since = 0;
    for (JSONObject note : after(n)) {
      String type = note.getString("type");
      if (touch && type.equals("down") || type.equals("speech") && !note.getString("text").isBlank()) since = 0;
      if (type.equals("focus")) since = note.getLong("at");
    }
    return since == 0 ? 0 : SystemClock.uptimeMillis() - since + 1;
  }

  /**
   * Waits until TalkBack is done with what came after note n: with `touch` the finger has to be up first. A move
   * without a word has `silent` milliseconds for one. False when `most` milliseconds were not enough.
   */
  static synchronized boolean settle(int n, boolean touch, long most, long silent)
      throws JSONException, InterruptedException {
    long end = SystemClock.uptimeMillis() + most;
    while (true) {
      boolean up = !touch;
      boolean moved = false;
      int texts = 0;
      for (JSONObject note : after(n)) {
        String type = note.getString("type");
        if (touch && type.equals("down")) { // what came before the finger belongs to the element before
          moved = false;
          texts = 0;
        }
        up |= type.equals("up");
        moved |= type.equals("focus");
        // TalkBack sends "" when a finger stops it.
        if (type.equals("speech") && !note.getString("text").isBlank()) texts++;
      }
      long until = Long.MAX_VALUE;
      if (up && count() > n) {
        // A hint follows its words after about 450 ms, more on a busy device. Without a move the app can still be
        // scrolling, and without a word TalkBack can be slow.
        long quiet = !moved ? 2500 : texts == 0 ? silent : texts == 1 ? 1000 : 600;
        until = notes.get(notes.size() - 1).getLong("at") + quiet;
      }
      long left = Math.min(end, until) - SystemClock.uptimeMillis();
      if (left <= 0) return until <= end;
      Notes.class.wait(left);
    }
  }
}
