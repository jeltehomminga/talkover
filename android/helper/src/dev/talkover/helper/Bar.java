// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
package dev.talkover.helper;

import android.graphics.Color;
import android.graphics.Insets;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.os.Handler;
import android.os.HandlerThread;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.TextView;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;

/**
 * Shows what TalkBack says, over the app. One window as large as the screen, in which the bar moves: a window that moves
 * itself would be news for TalkBack at each stop. On a thread of its own, so that no note waits for it.
 */
final class Bar extends FrameLayout {
  private final TextView text;
  private final Handler thread;
  private final WindowManager windows;
  private final Reader reader;
  private final Runnable show = this::show;

  private Bar(Reader reader, Handler thread) {
    super(reader);
    this.thread = thread;
    this.reader = reader;
    windows = reader.getSystemService(WindowManager.class);
    setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
    text = new TextView(reader);
    text.setBackgroundColor(0xFF111111);
    text.setTextColor(Color.WHITE);
    text.setTextAlignment(View.TEXT_ALIGNMENT_TEXT_START);
    text.setMaxLines(4);
    text.setEllipsize(TextUtils.TruncateAt.END);
    addView(text, new LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT,
        Gravity.BOTTOM));
  }

  static Bar on(Reader reader) {
    HandlerThread thread = new HandlerThread("bar");
    thread.start();
    Handler handler = new Handler(thread.getLooper());
    Bar bar = new Bar(reader, handler);
    WindowManager.LayoutParams params = new WindowManager.LayoutParams(
        WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE | WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
            | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS
            | WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
        PixelFormat.TRANSLUCENT);
    params.setFitInsetsTypes(0);
    params.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS;
    handler.post(() -> {
      try {
        bar.windows.addView(bar, params);
        bar.show();
      } catch (WindowManager.BadTokenException e) { // the service went off in this moment
        thread.quit();
      }
    });
    return bar;
  }

  void off() {
    thread.post(() -> {
      if (isAttachedToWindow()) windows.removeViewImmediate(this);
      thread.getLooper().quit();
    });
  }

  /** After a note. */
  void update() {
    thread.removeCallbacks(show);
    thread.post(show);
  }

  /** Before a picture can be made: the page can have scrolled since the last note. */
  void settle() throws InterruptedException {
    CountDownLatch drawn = new CountDownLatch(1);
    thread.post(() -> {
      show();
      getViewTreeObserver().registerFrameCommitCallback(drawn::countDown);
      invalidate();
    });
    drawn.await(500, TimeUnit.MILLISECONDS);
  }

  private void show() {
    // This window lies above the system's bars, so Android does not tell it where they are.
    Insets bars = windows.getCurrentWindowMetrics().getWindowInsets()
        .getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
    setPadding(bars.left, bars.top, bars.right, bars.bottom);
    text.setText(Notes.said());
    Rect at = reader.area(); // a question to the app
    if (at == null) return;
    text.measure(MeasureSpec.makeMeasureSpec(getWidth() - bars.left - bars.right, MeasureSpec.EXACTLY),
        MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED));
    LayoutParams params = (LayoutParams) text.getLayoutParams();
    params.gravity = atTop(at.top, at.bottom, text.getMeasuredHeight(), bars.top, getHeight() - bars.bottom) ? Gravity.TOP : Gravity.BOTTOM;
    text.setLayoutParams(params);
  }

  /** The bottom, unless the bar covers more of TalkBack's element there than at the top. */
  static boolean atTop(int top, int bottom, int height, int first, int last) {
    int below = Math.min(bottom, last) - Math.max(top, last - height);
    int above = Math.min(bottom, first + height) - Math.max(top, first);
    return below > 0 && above < below;
  }

  /** Letters that can be read in a picture of 320 pixels wide, also of a tablet. */
  @Override
  protected void onMeasure(int width, int height) {
    float size = Math.min(MeasureSpec.getSize(width) / 20f, MeasureSpec.getSize(height) / 16f);
    if (size != text.getTextSize()) {
      text.setTextSize(TypedValue.COMPLEX_UNIT_PX, size);
      text.setPadding((int) size / 2, (int) size / 4, (int) size / 2, (int) size / 4);
    }
    super.onMeasure(width, height);
  }
}
