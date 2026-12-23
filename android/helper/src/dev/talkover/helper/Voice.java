// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
package dev.talkover.helper;

import android.content.Context;
import android.media.AudioAttributes;
import android.speech.tts.SynthesisRequest;
import android.speech.tts.TextToSpeech;
import android.speech.tts.TextToSpeech.EngineInfo;
import java.util.Locale;

/** Says TalkBack's texts aloud with the engine that was set before. A walk does not wait for it. */
final class Voice {
  private static volatile TextToSpeech voice;

  /** `engine` is "null" on a device where nobody ever chose one. */
  static void use(Context context, String engine) {
    String own = context.getPackageName();
    if (engine.equals("null") || engine.isEmpty() || engine.equals(own)) {
      TextToSpeech any = new TextToSpeech(context, status -> {}, own);
      engine = any.getEngines().stream().map((EngineInfo info) -> info.name).filter(name -> !name.equals(own)).findFirst()
          .orElse(null);
      any.shutdown();
      if (engine == null) return;
    }
    TextToSpeech[] made = new TextToSpeech[1];
    made[0] = new TextToSpeech(context, status -> {
      if (status == TextToSpeech.SUCCESS) voice = made[0];
    }, engine);
    made[0].setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_ACCESSIBILITY)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build());
  }

  static void say(CharSequence text, SynthesisRequest request) {
    TextToSpeech now = voice;
    if (now == null) return;
    now.setLanguage(new Locale(request.getLanguage(), request.getCountry()));
    now.setSpeechRate(request.getSpeechRate() / 100f);
    now.setPitch(request.getPitch() / 100f);
    now.speak(text, TextToSpeech.QUEUE_ADD, null, "talkover");
  }

  /** A finger on the screen stops TalkBack in the middle of a word. */
  static void hush() {
    TextToSpeech now = voice;
    if (now != null) now.stop();
  }

  static void off() {
    TextToSpeech now = voice;
    voice = null;
    if (now != null) now.shutdown();
  }
}
