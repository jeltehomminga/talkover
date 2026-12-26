// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
package dev.talkover.helper;

import android.accessibilityservice.AccessibilityService;
import android.accessibilityservice.AccessibilityServiceInfo;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Rect;
import android.hardware.display.DisplayManager;
import android.os.Build;
import android.os.ParcelFileDescriptor;
import android.os.SystemClock;
import android.view.View;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityManager;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityWindowInfo;
import java.io.FileDescriptor;
import java.io.IOException;
import java.io.PrintWriter;
import java.util.ArrayList;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Sees where TalkBack goes, next to TalkBack itself. run.sh asks it with `dumpsys activity service`, which Android
 * allows only the shell and the system; the answers are JSON lines:
 *
 * <pre>
 *   about                         the versions, the screen, whether it reads from right to left, and the notes so far
 *   on                            whether TalkBack is on and takes the touches, so that no swipe reaches the app
 *   wait n touch|start most       waits until TalkBack is done, then the notes after number n and a `now` line; with
 *                                 `more` in it TalkBack is not done, and the same question has to come again;
 *                                 `unsaid`: it said nothing about the element it came to, which has words
 *   round n touch|start most      the same; `now` also says whether the last move went round to the start
 *   tree package                  the elements with a label that the package shows; where TalkBack is now is the start
 *   voice engine                  from now on, say the texts aloud with that engine
 * </pre>
 */
public final class Reader extends AccessibilityService {
  static final String TALKBACK = "com.google.android.marvin.talkback";

  // After an update of this app Android can bind the service twice: only the newest one counts.
  private static volatile Reader current;
  private volatile AccessibilityNodeInfo before;
  private volatile AccessibilityNodeInfo here;
  private volatile AccessibilityNodeInfo start;
  private volatile String startWords;

  @Override
  protected void onServiceConnected() {
    Notes.clear(); // Android can keep this process between two runs
    current = this;
  }

  @Override
  public boolean onUnbind(Intent intent) {
    if (this == current) {
      current = null;
      Voice.off();
    }
    return false;
  }

  @Override
  public void onAccessibilityEvent(AccessibilityEvent event) {
    if (this != current) return;
    try {
      switch (event.getEventType()) {
        case AccessibilityEvent.TYPE_TOUCH_INTERACTION_START -> {
          Voice.hush();
          Notes.add("down", new JSONObject());
        }
        case AccessibilityEvent.TYPE_TOUCH_INTERACTION_END -> Notes.add("up", new JSONObject());
        case AccessibilityEvent.TYPE_TOUCH_EXPLORATION_GESTURE_START -> Notes.add("explore", new JSONObject());
        case AccessibilityEvent.TYPE_VIEW_ACCESSIBILITY_FOCUSED -> Notes.add("focus", focus(event));
        default -> {}
      }
    } catch (JSONException e) {
      throw new IllegalStateException(e);
    }
  }

  private JSONObject focus(AccessibilityEvent event) throws JSONException {
    JSONObject note = new JSONObject().put("package", String.valueOf(event.getPackageName()))
        .put("made", event.getEventTime()); // this service can hear of it later than TalkBack
    AccessibilityNodeInfo node = event.getSource();
    if (node == null) return note.put("frame", JSONObject.NULL);
    JSONObject frame = frame(node);
    boolean same = node.equals(here) && frame.toString().equals(frame(here).toString());
    note.put("frame", frame).put("same", same).put("view", node.equals(here))
        .put("element", node.equals(here) && sameWords(node, here, same));
    if (!same) before = here; // Android can name an element twice in one move
    here = node;
    return note;
  }

  /**
   * A list uses a view again for another row. Only the words at hand: a question to the app would hold up the notes. An
   * element without any, such as a row with its words in its children, counts as another one at another place.
   */
  private static boolean sameWords(AccessibilityNodeInfo a, AccessibilityNodeInfo b, boolean samePlace) {
    String words = a.getText() + "\n" + a.getContentDescription();
    return words.equals(b.getText() + "\n" + b.getContentDescription()) && (samePlace || !words.equals("null\nnull"));
  }

  private static JSONObject frame(AccessibilityNodeInfo node) throws JSONException {
    Rect r = new Rect();
    node.getBoundsInScreen(r);
    return new JSONObject().put("x", r.left).put("y", r.top).put("width", r.width()).put("height", r.height());
  }

  /** Whether TalkBack is where it started. The words too, because a list uses a view again for another row. */
  private boolean atStart() {
    return start != null && start.equals(here) && words(here).equals(startWords);
  }

  private static String words(AccessibilityNodeInfo node) {
    if (node == null) return "";
    StringBuilder words = new StringBuilder();
    for (CharSequence some : new CharSequence[] {node.getText(), node.getContentDescription(), node.getHintText()}) {
      words.append(some == null ? "" : some).append('\n'); // Flutter gives the name of a text field as its hint
    }
    for (int i = 0; i < node.getChildCount(); i++) words.append(words(node.getChild(i)));
    return words.toString();
  }

  /**
   * Whether TalkBack's element comes before the one it was on, in the order of the window's tree. For a start that is
   * not there any more, such as a row of a list that scrolled.
   */
  private boolean wentBack() {
    AccessibilityNodeInfo from = before;
    AccessibilityNodeInfo to = here;
    if (from == null || to == null || !from.refresh()) return false; // gone, for instance after a scroll
    ArrayList<AccessibilityNodeInfo> a = path(to);
    ArrayList<AccessibilityNodeInfo> b = path(from);
    int i = 0;
    while (i < a.size() && i < b.size() && a.get(i).equals(b.get(i))) i++;
    if (i == 0) return false; // another window
    if (i == a.size() || i == b.size()) return i == a.size() && i < b.size();
    AccessibilityNodeInfo parent = a.get(i - 1);
    for (int c = 0; c < parent.getChildCount(); c++) {
      AccessibilityNodeInfo child = parent.getChild(c);
      if (a.get(i).equals(child)) return true;
      if (b.get(i).equals(child)) return false;
    }
    return false;
  }

  private static ArrayList<AccessibilityNodeInfo> path(AccessibilityNodeInfo node) {
    ArrayList<AccessibilityNodeInfo> path = new ArrayList<>();
    for (AccessibilityNodeInfo n = node; n != null; n = n.getParent()) path.add(0, n);
    return path;
  }

  private static void labels(AccessibilityNodeInfo node, PrintWriter out) throws JSONException {
    if (node == null) return;
    CharSequence label = node.getContentDescription() != null ? node.getContentDescription() : node.getText();
    if (label != null && !label.toString().isBlank() && node.isVisibleToUser()) {
      String kind = String.valueOf(node.getClassName());
      out.println(new JSONObject().put("type", kind.substring(kind.lastIndexOf('.') + 1)).put("label", label.toString())
          .put("identifier", node.getViewIdResourceName() == null ? "" : node.getViewIdResourceName())
          .put("frame", frame(node)));
    }
    for (int i = 0; i < node.getChildCount(); i++) labels(node.getChild(i), out);
  }

  private void answer(String[] args, PrintWriter out) throws Exception {
    switch (args[0]) {
      case "about" -> out.println(new JSONObject().put("android", Build.VERSION.RELEASE).put("talkback", talkback())
          .put("density", getResources().getConfiguration().densityDpi / 160.0)
          .put("rotation", rotation()).put("n", Notes.count())
          .put("rtl", getResources().getConfiguration().getLayoutDirection() == View.LAYOUT_DIRECTION_RTL));
      case "on" -> {
        AccessibilityManager manager = getSystemService(AccessibilityManager.class);
        boolean on = manager.isTouchExplorationEnabled();
        boolean talkback = manager.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK).stream()
            .anyMatch(service -> service.getId().equals(TALKBACK + "/.TalkBackService"));
        out.println(new JSONObject().put("on", on && talkback));
      }
      case "wait", "round" -> {
        int n = Integer.parseInt(args[1]);
        boolean touch = args[2].equals("touch");
        long end = SystemClock.uptimeMillis() + Long.parseLong(args[3]);
        Notes.settle(n, touch, end - SystemClock.uptimeMillis(), 0);
        Notes.Move move;
        long least;
        while ((least = Notes.patience(move = Notes.move(n, touch), () -> words(here))) > 0
            && Notes.settle(n, touch, end - SystemClock.uptimeMillis(), least)) {}
        ArrayList<JSONObject> notes = Notes.after(n);
        for (JSONObject note : notes) out.println(note);
        out.println(new JSONObject().put("type", "now").put("at", SystemClock.uptimeMillis()).put("n", Math.min(n, Notes.count()) + notes.size())
            .put("round", args[0].equals("round") && (atStart() || wentBack())).put("rotation", rotation())
            .put("front", front()).put("more", least > 0).put("unsaid", move.unsaid));
      }
      case "tree" -> {
        start = here;
        startWords = words(here);
        for (AccessibilityWindowInfo window : getWindows()) {
          AccessibilityNodeInfo root = window.getRoot();
          if (window.isActive() && root != null && args[1].equals(String.valueOf(root.getPackageName()))) labels(root, out);
        }
      }
      case "voice" -> Voice.use(this, args[1]);
      default -> out.println("Unknown: " + args[0]);
    }
  }

  private int rotation() {
    return getSystemService(DisplayManager.class).getDisplay(0).getRotation();
  }

  /** The package of the window that has the focus; null when it cannot be told. */
  private Object front() {
    for (AccessibilityWindowInfo window : getWindows()) {
      AccessibilityNodeInfo root = window.isFocused() ? window.getRoot() : null;
      if (root != null) return String.valueOf(root.getPackageName());
    }
    return JSONObject.NULL;
  }

  private String talkback() {
    try {
      return getPackageManager().getPackageInfo(TALKBACK, 0).versionName;
    } catch (PackageManager.NameNotFoundException e) {
      return "none";
    }
  }

  @Override
  public void onInterrupt() {}

  @Override
  protected void dump(FileDescriptor fd, PrintWriter ignored, String[] args) {
    Reader reader = current;
    if (reader == null || args.length == 0) return;
    // On another thread: this one brings the events that `wait` waits for. dumpsys returns when the copy is closed.
    try {
      ParcelFileDescriptor copy = ParcelFileDescriptor.dup(fd);
      new Thread(() -> {
        try (PrintWriter out = new PrintWriter(new ParcelFileDescriptor.AutoCloseOutputStream(copy))) {
          reader.answer(args, out);
        } catch (Exception e) {
          throw new IllegalStateException(e);
        }
      }).start();
    } catch (IOException e) {
      throw new IllegalStateException(e);
    }
  }
}
