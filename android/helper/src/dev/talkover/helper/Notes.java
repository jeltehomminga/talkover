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

  /**
   * Waits until TalkBack is done with what came after note n: with `touch` the finger has to be up first. At most
   * `most` milliseconds.
   */
  static synchronized void settle(int n, boolean touch, long most) throws JSONException, InterruptedException {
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
        if (type.equals("speech")) texts++;
      }
      long until = end;
      if (up && count() > n) {
        // A hint follows its words after about 450 ms, more on a busy device. Without a move the app can still be
        // scrolling, and without a word TalkBack can be slow.
        long quiet = !moved || texts == 0 ? 2500 : texts == 1 ? 1000 : 600;
        until = Math.min(end, notes.get(notes.size() - 1).getLong("at") + quiet);
      }
      long left = until - SystemClock.uptimeMillis();
      if (left <= 0) return;
      Notes.class.wait(left);
    }
  }
}
