// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
package dev.talkover.helper;

import android.content.pm.PackageManager;
import android.media.AudioFormat;
import android.speech.tts.SynthesisCallback;
import android.speech.tts.SynthesisRequest;
import android.speech.tts.TextToSpeech;
import android.speech.tts.TextToSpeechService;
import org.json.JSONException;
import org.json.JSONObject;

/** The speech engine that TalkBack hands its texts to: it notes each one and answers with silence. */
public final class Speech extends TextToSpeechService {
  private static final int RATE = 16000;
  // 10 ms. With no sound at all, TalkBack can take the engine for broken and go to another one.
  private static final byte[] SILENCE = new byte[RATE / 100 * 2];

  private volatile String[] language = {"eng", "USA", ""};

  @Override
  protected int onIsLanguageAvailable(String lang, String country, String variant) {
    return TextToSpeech.LANG_COUNTRY_AVAILABLE;
  }

  @Override
  protected String[] onGetLanguage() {
    return language;
  }

  @Override
  protected int onLoadLanguage(String lang, String country, String variant) {
    language = new String[] {lang, country, variant};
    return TextToSpeech.LANG_COUNTRY_AVAILABLE;
  }

  @Override
  protected void onStop() {
    Voice.hush();
  }

  @Override
  protected void onSynthesizeText(SynthesisRequest request, SynthesisCallback callback) {
    try {
      // An app can speak by itself too, and that is not TalkBack.
      if (request.getCallerUid() == getPackageManager().getPackageUid(Reader.TALKBACK, 0)) {
        Notes.add("speech", new JSONObject().put("text", request.getCharSequenceText().toString()));
        Reader.said();
        Voice.say(request.getCharSequenceText(), request);
      }
    } catch (JSONException | PackageManager.NameNotFoundException e) {
      throw new IllegalStateException(e);
    }
    callback.start(RATE, AudioFormat.ENCODING_PCM_16BIT, 1);
    callback.audioAvailable(SILENCE, 0, SILENCE.length);
    callback.done();
  }
}
