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
import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.concurrent.atomic.AtomicReference;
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
 *                                 `unsaid`: it said nothing about the element it came to, which has words; `frame`:
 *                                 where its element is now
 *   round n touch|start most      the same; `now` also says whether the last move went round to the start
 *   tree package page|-           the elements with a label that the package shows, with `page` those of the web page only;
 *                                 where TalkBack is now is the start
 *   page package                  whether a web page shows in this browser, or only the browser's toolbar, how many elements
 *                                 the page has, what the browser says when it could not get it, and the words of a question
 *                                 of the browser over the page, also when that is gone again since the last time this was
 *                                 asked; from now on also notes of what changes in a live region
 *   voice engine                  from now on, say the texts aloud with that engine
 *   captions                      from now on, show the texts in a bar on the screen
 * </pre>
 */
public final class Reader extends AccessibilityService {
  static final String TALKBACK = "com.google.android.marvin.talkback";
  private static final int ENOUGH = 500;

  // After an update of this app Android can bind the service twice: only the newest one counts.
  private static volatile Reader current;
  private volatile AccessibilityNodeInfo before;
  private volatile AccessibilityNodeInfo here;
  private volatile AccessibilityNodeInfo start;
  private volatile String startWords;
  private volatile String browser; // in a walk of a web page
  private final AtomicReference<String> over = new AtomicReference<>(); // the question of the browser that TalkBack was in
  private volatile Bar bar; // in a walk with captions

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
      if (bar != null) bar.off();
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
        case AccessibilityEvent.TYPE_VIEW_ACCESSIBILITY_FOCUSED -> {
          Notes.add("focus", focus(event));
          said();
        }
        case AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED -> live(event);
        default -> {}
      }
    } catch (JSONException e) {
      throw new IllegalStateException(e);
    }
  }

  /** There is something new to show. */
  static void said() {
    Reader reader = current;
    if (reader != null && reader.bar != null) reader.bar.update();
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
    if (String.valueOf(event.getPackageName()).equals(browser)) {
      Object inPage = inPage(node);
      note.put("page", inPage).put("words", words(node));
      if (Boolean.FALSE.equals(inPage)) {
        AccessibilityWindowInfo window = node.getWindow();
        String question = question(window == null ? null : window.getRoot());
        if (question != null) over.set(question);
      }
    }
    if (!same) before = here; // Android can name an element twice in one move
    here = node;
    return note;
  }

  /** A text that a page changed in a live region: TalkBack says it, wherever it is. */
  private void live(AccessibilityEvent event) throws JSONException {
    if (!String.valueOf(event.getPackageName()).equals(browser)) return;
    for (AccessibilityNodeInfo node = event.getSource(); node != null; node = node.getParent()) {
      if (node.getLiveRegion() == View.ACCESSIBILITY_LIVE_REGION_NONE) continue;
      Notes.add("live", new JSONObject().put("words", words(node)).put("here", node.equals(here)));
      return;
    }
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

  /**
   * Where TalkBack's element is now: the event comes before the screen has scrolled. Null when it is gone, or when its
   * view may be another row by now.
   */
  private Object place() throws JSONException {
    if (here == null) return JSONObject.NULL;
    AccessibilityNodeInfo now = new AccessibilityNodeInfo(here); // `here` itself stays as the next event finds it
    return now.refresh() && (browser != null || sameWords(now, here, true)) ? frame(now) : JSONObject.NULL;
  }

  /** The same for the bar, which needs a place also when the words have changed, such as those of a clock. */
  Rect area() {
    if (here == null) return null;
    AccessibilityNodeInfo now = new AccessibilityNodeInfo(here);
    now.refresh(); // when it is gone, this is its place of before
    Rect area = new Rect();
    now.getBoundsInScreen(area);
    return area;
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

  private static boolean isPage(AccessibilityNodeInfo node) {
    return "android.webkit.WebView".contentEquals(String.valueOf(node.getClassName()));
  }

  /** Whether the element is part of a web page, and not one of the browser's own; null when it is gone already. */
  private static Object inPage(AccessibilityNodeInfo node) {
    AccessibilityNodeInfo top = node;
    for (AccessibilityNodeInfo n = node; n != null; n = n.getParent()) {
      if (isPage(n)) return true;
      top = n;
    }
    AccessibilityWindowInfo window = node.getWindow();
    return window != null && top.equals(window.getRoot()) ? false : JSONObject.NULL;
  }

  /** The web page that shows under this element, or null. */
  private static AccessibilityNodeInfo page(AccessibilityNodeInfo node) {
    if (node == null || !node.isVisibleToUser()) return null;
    if (isPage(node)) return node;
    for (int i = 0; i < node.getChildCount(); i++) {
      AccessibilityNodeInfo found = page(node.getChild(i));
      if (found != null) return found;
    }
    return null;
  }

  /** The elements under this one, up to ENOUGH: Android breaks off an answer after 5 seconds. */
  private static void under(AccessibilityNodeInfo node, ArrayList<AccessibilityNodeInfo> all) {
    for (int i = 0; i < node.getChildCount() && all.size() < ENOUGH; i++) {
      AccessibilityNodeInfo child = node.getChild(i);
      if (child == null) continue;
      all.add(child);
      under(child, all);
    }
  }

  /** The words of what the browser asks over the page, such as an alert or whether the page may know the place; or null. */
  private String question(AccessibilityNodeInfo root) {
    if (root == null) return null;
    for (AccessibilityNodeInfo dialog : root.findAccessibilityNodeInfosByViewId(browser + ":id/modal_dialog_view")) {
      ArrayList<AccessibilityNodeInfo> all = new ArrayList<>();
      under(dialog, all);
      LinkedHashSet<String> texts = new LinkedHashSet<>();
      for (AccessibilityNodeInfo node : all) {
        boolean isText = "android.widget.TextView".contentEquals(String.valueOf(node.getClassName()));
        if (isText && node.getText() != null) texts.add(node.getText().toString());
      }
      return texts.isEmpty() ? "a question without words" : String.join("\n", texts);
    }
    return null;
  }

  /** What the browser shows. In a page an element has its id of the HTML, and Chrome's own page of an error has these. */
  private JSONObject page() throws JSONException {
    AccessibilityNodeInfo page = null;
    boolean toolbar = false;
    String question = over.getAndSet(null);
    for (AccessibilityWindowInfo window : getWindows()) {
      AccessibilityNodeInfo root = window.isActive() ? window.getRoot() : null;
      if (root == null || !browser.equals(String.valueOf(root.getPackageName()))) continue;
      page = page(root);
      if (question == null) question = question(root);
      toolbar = !root.findAccessibilityNodeInfosByViewId(browser + ":id/toolbar").isEmpty();
    }
    ArrayList<AccessibilityNodeInfo> all = new ArrayList<>();
    if (page != null) under(page, all);
    JSONObject answer = new JSONObject().put("page", page != null).put("toolbar", toolbar).put("elements", all.size())
        .put("over", question);
    HashSet<String> ids = new HashSet<>();
    StringBuilder texts = new StringBuilder();
    for (AccessibilityNodeInfo node : all) {
      if ("main-frame-error".equals(node.getViewIdResourceName())) answer.put("error", words(node));
      ids.add(node.getViewIdResourceName());
      if (node.getText() != null) texts.append(node.getText()).append('\n');
    }
    // A warning, such as for a certificate. All three, because a page of someone else can have one of them.
    boolean isWarning = ids.contains("primary-button") && ids.contains("learn-more-link")
        && (ids.contains("details-button") || ids.contains("proceed-button"));
    return isWarning ? answer.put("error", texts.toString()) : answer;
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
            .put("front", front()).put("frame", place()).put("more", least > 0).put("unsaid", move.unsaid));
        if (bar != null) bar.settle();
      }
      case "tree" -> {
        start = here;
        startWords = words(here);
        for (AccessibilityWindowInfo window : getWindows()) {
          AccessibilityNodeInfo root = window.getRoot();
          if (window.isActive() && root != null && args[1].equals(String.valueOf(root.getPackageName()))) {
            labels(args[2].equals("page") ? page(root) : root, out);
          }
        }
      }
      case "page" -> {
        if (!args[1].equals(browser)) {
          browser = args[1];
          AccessibilityServiceInfo info = getServiceInfo();
          info.eventTypes |= AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED; // not in a walk of an app, which would be slower
          setServiceInfo(info);
        }
        out.println(page());
      }
      case "voice" -> Voice.use(this, args[1]);
      case "captions" -> bar = Bar.on(this);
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
