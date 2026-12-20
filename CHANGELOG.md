## 0.1.2

- **Changed:** requires Flutter 3.50.3 (was 3.47).
- Sentences are no longer cut at ordinal numbers, abbreviations, titles or
  initials: `20. decembra`, `npr. jabuke`, `dr. Petrović` and
  `J. R. R. Tolkien` stay within one sentence. This affects
  `nextSentence`, `previousSentence`, where Android and Linux resume after a
  pause, and where long texts are split. Dart, Android and Linux follow the
  same rules, tested against one shared set of cases.
- The example's texts have a paragraph to try this out with: dates, titles,
  abbreviations, initials and, in Serbian Cyrillic, words in capitals.
- Serbian Cyrillic words written in capitals are converted with capital
  digraphs: `ЉУБАВ` becomes `LJUBAV`, not `LjUBAV`.
- If the platform's event stream fails or closes, the utterance being
  spoken fails with `engine_unavailable` and the queue moves on, instead of
  waiting forever for an end that will never be reported.
- Android: compiles against SDK 36, and the plugin's Kotlin code has unit
  tests.
- Fixed the repository, issue tracker and example links, which pointed to
  `fluent-tts` instead of `fluent_tts`.

## 0.1.1

- **Changed:** the missing-voice dialog no longer needs `package:material_ui`.
  It is drawn with Flutter's basic widgets, so `FluentTtsScope` works under
  any app widget, including a `MaterialApp` from
  `package:flutter/material.dart`. `dialogBuilder` shows the app's own
  dialog instead.
- `tts.defaults`: the options of every utterance that is given none. Speed
  is `1.0` unless changed.
- `changeRate`, `changeVolume` and `changePitch` change the speech being
  spoken, what is waiting in the queue, and the defaults, keeping the voice
  and everything else. A speed slider calls `changeRate` with its value.
- Changing options while paused no longer starts speech again; the change
  takes effect when speech resumes.
- Changing the app's language cancels the speech that is in the old
  language and leaves the rest of the queue alone.
- `pause()` called before an utterance has begun to sound holds it back, and
  `resume()` speaks it from the beginning. Previously the pause could fail
  and speech started anyway.
- **Changed:** `defaultVoice()` returns the voice of the app's language,
  or a related voice that would read it, instead of the voice selected in
  the device's settings. It now works on every platform.
- Windows: `synthesizeToFile` writes a WAV file (full path required).
- Android: speech that is stopped while the speech engine is still
  starting no longer begins once the engine is up.
- Android: the background-reading notification is labelled in Serbian,
  Croatian, Bosnian, German or Italian when that is the device's language.
- `package:fluent_tts/flutter_tts_compat.dart` now has every `FlutterTts`
  method and enum, including `setIosAudioCategory`,
  `setAudioAttributesForNavigation`, `isLanguageInstalled`,
  `areLanguagesInstalled`, `getDefaultVoice`, `getDefaultEngine`,
  `getMaxSpeechInputLength`, `getSpeechRateValidRange` and `clearVoice`.

## 0.1.0

Initial release.

- Text-to-speech for iOS, macOS, Android, web, Windows and Linux. iOS and
  macOS use Swift Package Manager; no CocoaPods.
- `FluentTtsScope`: wrap the app once and `FluentTts().speak(text)` speaks in
  the app's language.
- Speak, queue, stop, pause and resume on every platform, with silences
  between utterances.
- Reading controls: next and previous sentence, seek, position, and changing
  speed or voice while speaking.
- Word events for highlighting, and events for started, paused, resumed,
  completed, cancelled and failed.
- Voices and languages: list them, check availability, choose voice,
  language, speed, pitch and volume per utterance. Default voice, voices that
  still need downloading and engine selection where the platform has them.
- Serbian, Croatian, Bosnian and Montenegrin: an installed voice for any of
  the four reads all four, with Serbian Cyrillic converted to Latin.
- Missing voices: the utterance fails with `VoiceUnavailableException`
  instead of being read by an unrelated voice. A built-in dialog in Serbian,
  Croatian, Bosnian, Montenegrin and English offers a voice-settings button
  on Android, macOS and Windows, and shows installation instructions
  elsewhere.
- Audio on iOS and Android: audible in silent mode, lowers or mixes with
  other apps' audio, pauses for phone calls, reports when the volume is at
  zero, optional background reading and media controls.
- Synthesis to a file on iOS, macOS and Android.
- `package:fluent_tts/flutter_tts_compat.dart` for switching from
  flutter_tts by changing an import.
- A `TtsPlatform` interface for testing apps against a fake platform.

Requires Flutter 3.47 and Dart 3.13. The widgets use `package:material_ui`,
so the app's `MaterialApp` has to come from it as well.
