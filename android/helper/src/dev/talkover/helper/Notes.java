// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
package dev.talkover.helper;

import android.os.SystemClock;
import java.util.ArrayList;
import java.util.Locale;
import java.util.function.Supplier;
import java.util.stream.Collectors;
import org.json.JSONException;
import org.json.JSONObject;

/** What the two services saw, in order. In memory only: nothing of it is written on the device. */
final class Notes {
  private static final long NAME = 15000; // on a new, very busy emulator the first word took 10 seconds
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

  /** What came after a note. */
  static final class Move {
    boolean up; // the finger
    boolean moved;
    long came; // when TalkBack came to a new element, or 0
    long last; // when it said something about it, or came to it
    int texts;
    boolean unsaid; // it said nothing at all about an element with a name; known after `patience`
    final StringBuilder said = new StringBuilder();
  }

  static synchronized Move move(int n, boolean touch) throws JSONException {
    Move move = new Move();
    move.up = !touch;
    for (JSONObject note : after(n)) {
      switch (note.getString("type")) {
        case "down" -> {
          if (touch) move = new Move(); // what came before the finger belongs to the element before
        }
        case "up" -> move.up = true;
        case "focus" -> {
          move.moved = true;
          // Drawn again, or an element that cannot be told: neither gets the time of a new one.
          if (note.optBoolean("element") || note.optBoolean("view") && move.came != 0 || !note.has("same")) break;
          move.came = note.getLong("at");
          // A late hint of the element before can come after the finger too.
          if (move.last >= note.optLong("made") && move.texts > 0) break;
          move.last = move.came;
          move.texts = 0;
          move.said.setLength(0);
        }
        case "speech" -> {
          if (note.getString("text").isBlank()) break; // TalkBack sends "" when a finger stops it
          move.last = note.getLong("at");
          move.texts++;
          move.said.append(note.getString("text")).append('\n');
        }
        default -> {}
      }
    }
    return move;
  }

  /**
   * For the bar: what TalkBack said about the element that it is on, with what the app or the page said by itself there.
   * A swipe that did nothing takes nothing away, and what TalkBack says again after it shows once.
   */
  static synchronized String said() {
    ArrayList<JSONObject> said = new ArrayList<>();
    long down = 0; // the last swipe
    boolean moved = false;
    boolean lost = false; // the last element could not be told, so "the one of before" is another one
    for (JSONObject note : notes) {
      switch (note.optString("type")) {
        case "down" -> {
          down = note.optLong("at");
          moved = false;
        }
        case "focus" -> {
          if (note.optBoolean("element") && !lost) break; // drawn again
          if (moved && (note.optBoolean("view") || !note.has("same"))) break; // as in move()
          moved = true;
          lost = !note.has("same");
          said.removeIf(text -> text.optLong("at") < note.optLong("made")); // about the one before, also a late hint
        }
        case "speech" -> {
          String text = note.optString("text");
          if (text.isBlank()) break;
          int i = 0;
          while (i < said.size() && (said.get(i).optLong("at") >= down || !said.get(i).optString("text").equals(text))) i++;
          if (i < said.size()) said.set(i, note); // said again
          else said.add(note);
        }
        default -> {}
      }
    }
    return said.stream().map(note -> note.optString("text").strip().replaceAll("\\s+", " ")).collect(Collectors.joining(". "));
  }

  /**
   * Waits until TalkBack is done with what came after note n: with `touch` the finger has to be up first. Until its next
   * word TalkBack gets `least` milliseconds or more. False when `most` milliseconds were not enough.
   */
  static synchronized boolean settle(int n, boolean touch, long most, long least)
      throws JSONException, InterruptedException {
    long end = SystemClock.uptimeMillis() + most;
    int texts = move(n, touch).texts;
    while (true) {
      Move move = move(n, touch);
      long until = Long.MAX_VALUE;
      if (move.up && count() > n) {
        // A hint follows its words after about 450 ms, more on a busy device. Without a move the app can still be
        // scrolling, and without a word TalkBack can be slow.
        long quiet = !move.moved || move.texts == 0 ? 2500 : move.texts == 1 ? 1000 : 600;
        if (move.texts == texts) quiet = Math.max(quiet, least);
        int last = notes.size() - 1;
        while (last > n && notes.get(last).getString("type").equals("live")) last--; // a page can change all the time
        until = notes.get(last).getLong("at") + quiet;
      }
      long left = Math.min(end, until) - SystemClock.uptimeMillis();
      if (left <= 0) return until <= end;
      Notes.class.wait(left);
    }
  }

  /**
   * How long TalkBack may take for its next word, because it did not say a name of the element that it came to: any line
   * of `names`, which can take a question to the app. 0 when it did, when there is none, and when its time is up.
   */
  static long patience(Move move, Supplier<String> names) {
    long now = SystemClock.uptimeMillis();
    long most = move.texts == 0 ? NAME : 2500;
    boolean over = now - move.came >= NAME || now - move.last >= most;
    if (move.came == 0 || over && move.texts > 0) return 0;
    String said = letters(move.said.toString());
    boolean named = false;
    for (String name : names.get().split("\n")) {
      String letters = letters(name);
      if (letters.isEmpty()) continue; // such as the sign of an icon font
      if (said.contains(letters)) return 0;
      named = true;
    }
    move.unsaid = named && move.texts == 0;
    return named && !over ? most : 0;
  }

  private static String letters(String text) {
    return text.toLowerCase(Locale.ROOT).replaceAll("[^\\p{L}\\p{N}]", "");
  }
}
