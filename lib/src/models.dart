import 'package:flutter/foundation.dart';

/// How natural a [Voice] sounds, as reported by the platform.
enum VoiceQuality { standard, enhanced, premium }

/// Gender of a [Voice]. Android does not report it, so voices there are always [unspecified].
enum VoiceGender { unspecified, male, female }

/// A voice installed on the device.
@immutable
class Voice {
  const Voice({
    required this.id,
    required this.name,
    required this.locale,
    this.quality = VoiceQuality.standard,
    this.gender = VoiceGender.unspecified,
    this.requiresNetwork = false,
    this.installed = true,
  });

  /// Builds a voice from the map sent by the native side.
  factory Voice.fromMap(Map<Object?, Object?> map) {
    return Voice(
      id: map['id']! as String,
      name: (map['name'] as String?) ?? map['id']! as String,
      locale: ((map['locale'] as String?) ?? '').replaceAll('_', '-'),
      quality: switch (map['quality']) {
        'premium' => VoiceQuality.premium,
        'enhanced' => VoiceQuality.enhanced,
        _ => VoiceQuality.standard,
      },
      gender: switch (map['gender']) {
        'male' => VoiceGender.male,
        'female' => VoiceGender.female,
        _ => VoiceGender.unspecified,
      },
      requiresNetwork: (map['requiresNetwork'] as bool?) ?? false,
      installed: (map['installed'] as bool?) ?? true,
    );
  }

  /// Stable platform identifier. Pass the voice back in [SpeechOptions.voice].
  final String id;

  /// Human-readable name.
  final String name;

  /// BCP-47 language tag, for example `en-US`.
  final String locale;

  /// How natural the voice sounds, as far as the platform says.
  final VoiceQuality quality;

  /// The voice's gender, where the platform reports one.
  final VoiceGender gender;

  /// Whether the voice needs a network connection to synthesize.
  final bool requiresNetwork;

  /// False for a voice the engine offers but whose data has not been downloaded yet (Android). It cannot speak until the user installs it;
  /// `FluentTts().voices()` leaves such voices out unless asked.
  final bool installed;

  /// Whether this voice speaks [languageTag].

  /// `en` matches `en-US` and `en-GB`; `en-US` matches only `en-US`.
  bool speaks(String languageTag) {
    final want = languageTag.replaceAll('_', '-').toLowerCase();
    final have = locale.toLowerCase();
    return have == want || have.startsWith('$want-');
  }

  @override
  bool operator ==(Object other) => other is Voice && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'Voice($name, $locale, ${quality.name})';
}

/// What to do when [SpeechOptions.language] is set and the device has no voice for that language.

/// "Related" languages are Serbian, Montenegrin, Bosnian and Croatian: a voice of one can read the others (see `FluentTts.relatedLanguages`).
enum VoiceFallback {
  /// The default. If a voice of a related language is installed, it reads
  /// the text, on every platform: an app in Serbian is read by an installed
  /// Bosnian voice, for example. Serbian Cyrillic is converted to Latin for a voice that needs it.

  /// If no related voice is installed either, the utterance fails with a
  /// [VoiceUnavailableException], so the app can show the user how to install a voice.
  automatic,

  /// Like [automatic], but a related voice is only used after the user has
  /// agreed to it. Until then the utterance fails with a
  /// [VoiceUnavailableException] that lists the related voices; the dialog
  /// in `package:fluent_tts/widgets.dart` offers them, and its button calls
  /// `FluentTts.allowRelatedVoice`.
  askFirst,

  /// Never substitute: fail with a [VoiceUnavailableException].
  none,

  /// Hand the text to the platform anyway. Most platforms then read it with
  /// their default voice, usually in the wrong language.
  platformDefault,
}

/// Settings for a single utterance.
///
/// Options travel with the utterance instead of living in global engine
/// state, so two utterances in the queue can use different voices or speeds.
@immutable
class SpeechOptions {
  const SpeechOptions({
    this.voice,
    this.language,
    this.rate = 1.0,
    this.pitch = 1.0,
    this.volume = 1.0,
    this.voiceFallback = VoiceFallback.automatic,
  }) : assert(rate > 0, 'rate must be positive'),
       assert(pitch > 0, 'pitch must be positive'),
       assert(volume >= 0 && volume <= 1, 'volume must be between 0 and 1');

  /// Voice to speak with. Wins over [language] when both are set.
  final Voice? voice;

  /// BCP-47 language tag (`fr-FR`) used to pick a default voice when [voice] is null. When both are null the device default voice is used.

  /// If no voice for this language is installed, [voiceFallback] decides what happens.
  final String? language;

  /// What to do when no voice for [language] is installed.
  final VoiceFallback voiceFallback;

  /// Speed multiplier where `1.0` is the platform's normal speed on every platform. Clamped to `0.1`–`3.0`. Values above 1 are approximate on
  /// Apple platforms because their rate scale is not linear.
  final double rate;

  /// Pitch multiplier where `1.0` is normal. Clamped to `0.5`–`2.0`.
  final double pitch;

  /// Volume from `0.0` to `1.0`, relative to the device volume.
  final double volume;

  /// A copy with the given fields replaced.
  ///
  /// A field that is not given, or given as null, stays as it is. To take
  /// the voice or the language out, so that the app's language decides again,
  /// set [clearVoice] or [clearLanguage].
  SpeechOptions copyWith({
    Voice? voice,
    String? language,
    double? rate,
    double? pitch,
    double? volume,
    VoiceFallback? voiceFallback,
    bool clearVoice = false,
    bool clearLanguage = false,
  }) {
    assert(voice == null || !clearVoice, 'give a voice or clear it, not both');
    assert(
      language == null || !clearLanguage,
      'give a language or clear it, not both',
    );
    return SpeechOptions(
      voice: clearVoice ? null : voice ?? this.voice,
      language: clearLanguage ? null : language ?? this.language,
      rate: rate ?? this.rate,
      pitch: pitch ?? this.pitch,
      volume: volume ?? this.volume,
      voiceFallback: voiceFallback ?? this.voiceFallback,
    );
  }

  /// Wire format for the native side.
  Map<String, Object?> toMap() => {
    'voiceId': voice?.id,
    'language': language ?? voice?.locale,
    // Whether to fail when the platform turns out not to have the language.
    'languageRequired':
        voice == null &&
        language != null &&
        voiceFallback != VoiceFallback.platformDefault,
    'rate': rate.clamp(0.1, 3.0).toDouble(),
    'pitch': pitch.clamp(0.5, 2.0).toDouble(),
    'volume': volume.clamp(0.0, 1.0).toDouble(),
  };
}

/// Whether the device can speak a language. See `FluentTts().languageStatus`.
enum LanguageStatus {
  /// A voice for it is installed and ready.
  installed,

  /// The engine offers a voice for it, but the voice data has to be
  /// downloaded first (Android).
  downloadable,

  /// No voice for it is installed, and none is known to be on offer.
  unavailable,
}

/// The iOS audio session categories. See Apple's `AVAudioSession.Category`.
enum IosAudioCategory {
  /// Silenced by the silent switch; mixes with other audio.
  ambient,

  /// Silenced by the silent switch; stops other audio.
  soloAmbient,

  /// Plays with the silent switch on. What fluent_tts uses by itself.
  playback,

  /// For apps that also record, such as voice assistants.
  playAndRecord,

  /// Routes to several outputs at once.
  multiRoute,
}

/// Options of an iOS audio session. See Apple's
/// `AVAudioSession.CategoryOptions`.
enum IosAudioOption {
  mixWithOthers,
  duckOthers,
  interruptSpokenAudioAndMixWithOthers,
  allowBluetooth,
  allowBluetoothA2DP,
  allowAirPlay,
  defaultToSpeaker,
}

/// The iOS audio session modes. See Apple's `AVAudioSession.Mode`.
enum IosAudioMode {
  standard,
  spokenAudio,
  voicePrompt,
  voiceChat,
  videoChat,
  gameChat,
  measurement,
  moviePlayback,
  videoRecording,
}

/// Full control of the iOS audio session, for apps whose needs go beyond
/// [AudioConfig.respectSilentMode] and [AudioConfig.otherAudio]: recording
/// while speaking, Bluetooth routing, a particular mode.
///
/// When set (see [AudioConfig.iosSession]) it replaces what fluent_tts would have chosen; those two settings then no longer apply on iOS.
@immutable
class IosAudioSession {
  const IosAudioSession({
    this.category = IosAudioCategory.playback,
    this.options = const <IosAudioOption>{},
    this.mode = IosAudioMode.standard,
  }) : _automatic = false;

  const IosAudioSession._managedByPlugin()
    : category = IosAudioCategory.playback,
      options = const <IosAudioOption>{},
      mode = IosAudioMode.standard,
      _automatic = true;

  /// Hands the session back to fluent_tts: pass this to undo an earlier explicit session.
  static const IosAudioSession automatic = IosAudioSession._managedByPlugin();

  /// The `AVAudioSession` category.
  final IosAudioCategory category;

  /// The category options, such as Bluetooth routing or mixing.
  final Set<IosAudioOption> options;

  /// The `AVAudioSession` mode.
  final IosAudioMode mode;
  final bool _automatic;

  /// Whether this is [automatic].
  bool get isAutomatic => _automatic;

  /// Wire format for the native side; null means "choose for me".
  Map<String, Object?>? toMap() => _automatic
      ? null
      : {
          'category': category.name,
          'options': [for (final option in options) option.name],
          'mode': mode.name,
        };

  @override
  bool operator ==(Object other) =>
      other is IosAudioSession &&
      other._automatic == _automatic &&
      other.category == category &&
      other.mode == mode &&
      other.options.length == options.length &&
      other.options.containsAll(options);

  @override
  int get hashCode =>
      Object.hash(_automatic, category, mode, Object.hashAllUnordered(options));
}

/// A speech engine installed on an Android device (Google, Samsung, ...).
@immutable
class SpeechEngineInfo {
  const SpeechEngineInfo({
    required this.id,
    required this.name,
    this.isDefault = false,
  });

  /// The engine's package name. Pass it to `FluentTts().setEngine`.
  final String id;

  /// Human-readable name.
  final String name;

  /// Whether this is the engine the user chose as the system default.
  final bool isDefault;

  @override
  String toString() => 'SpeechEngineInfo($name, $id)';
}

/// What happens to utterances that are already speaking or waiting.
enum QueueMode {
  /// Stop everything and speak the new utterance now.
  flush,

  /// Speak the new utterance after the ones already waiting.
  add,
}

/// How an utterance ended.
enum SpeechOutcome {
  /// The whole text was spoken (or written to the file).
  completed,

  /// It was stopped, or replaced by a [QueueMode.flush] utterance.
  cancelled,
}

/// What happens to audio from other apps (music, podcasts) while speaking.
/// Applies to iOS and Android; other platforms always mix.
enum OtherAudio {
  /// Lower it while speaking and restore it afterwards. The default.
  duck,

  /// Leave it alone and speak over it.
  mix,

  /// Pause it while speaking and let it continue afterwards.
  interrupt,
}

/// How speech interacts with the device's sound settings.
///
/// Read the current value from `FluentTts().audioConfig`; change it with
/// `FluentTts().configureAudio(...)`, which only touches what you pass.
@immutable
class AudioConfig {
  const AudioConfig({
    this.respectSilentMode = false,
    this.otherAudio = OtherAudio.duck,
    this.manageAudioSession = true,
    this.showVolumePanelWhenMuted = true,
    this.mediaControls = false,
    this.mediaTitle,
    this.navigationGuidance = false,
    this.iosSession = IosAudioSession.automatic,
    this.backgroundPlayback = false,
    this.pauseWhenUnplugged = true,
  });

  /// Stay quiet when the phone is in silent mode (iOS silent switch, Android
  /// silent or vibrate). The utterance still runs and reports its events.
  /// On iOS this also means speech always mixes with other audio.
  final bool respectSilentMode;

  /// What other apps' audio does while speaking.
  final OtherAudio otherAudio;

  /// iOS only. Set to false if another plugin owns the audio session and
  /// this one should leave it alone.
  final bool manageAudioSession;

  /// Android only. When speech starts at zero media volume, show the system
  /// volume slider so the user sees why nothing is heard.
  final bool showVolumePanelWhenMuted;

  /// iOS, macOS and Android. Let headset and Bluetooth buttons, and the
  /// system's media controls, pause and continue speech.
  final bool mediaControls;

  /// What the system's media controls show as the title while speaking.
  /// Defaults to the beginning of the text.
  final String? mediaTitle;

  /// Android only. Mark speech as turn-by-turn navigation guidance, so the
  /// system treats it the way it treats a navigation app's prompts (in cars
  /// and over other audio). It still plays at the media volume.
  final bool navigationGuidance;

  /// Keep reading when the app goes to the background or the screen turns
  /// off (iOS and Android). The app has to declare that it does this:
  ///
  /// * **Android:** two permissions and one `<service>` entry in
  ///   `AndroidManifest.xml`. A notification with a pause button is shown
  ///   while reading, as Android requires.
  /// * **iOS:** the `audio` background mode in `Info.plist`.
  ///
  /// If the declaration is missing, `configureAudio` fails with a
  /// [TtsException] whose code is `background_not_set_up` and whose message
  /// is the exact text to add. Also turns [mediaControls] on.
  final bool backgroundPlayback;

  /// iOS, macOS and Android. Pause when headphones are unplugged or a
  /// Bluetooth headset disconnects, so that a text read privately is not
  /// suddenly read to the whole room. The utterance reports `SpeechPaused`, and
  /// `resume` continues it on the loudspeaker. Turn it off for short prompts
  /// that should be heard either way; with [navigationGuidance] on, Android
  /// never pauses for this.
  final bool pauseWhenUnplugged;

  /// iOS only. An explicit audio session that replaces the one fluent_tts
  /// would choose from [respectSilentMode] and [otherAudio]. Leave it at
  /// [IosAudioSession.automatic] unless you need what those cannot express.
  final IosAudioSession iosSession;

  /// A copy with the given settings replaced. `FluentTts.configureAudio`
  /// uses it to change only the settings it is passed. [clearMediaTitle]
  /// takes the title out, so that the beginning of the text is shown again.
  AudioConfig copyWith({
    bool? respectSilentMode,
    OtherAudio? otherAudio,
    bool? manageAudioSession,
    bool? showVolumePanelWhenMuted,
    bool? mediaControls,
    String? mediaTitle,
    bool? navigationGuidance,
    IosAudioSession? iosSession,
    bool? backgroundPlayback,
    bool? pauseWhenUnplugged,
    bool clearMediaTitle = false,
  }) {
    assert(
      mediaTitle == null || !clearMediaTitle,
      'give a media title or clear it, not both',
    );
    return AudioConfig(
      respectSilentMode: respectSilentMode ?? this.respectSilentMode,
      otherAudio: otherAudio ?? this.otherAudio,
      manageAudioSession: manageAudioSession ?? this.manageAudioSession,
      showVolumePanelWhenMuted:
          showVolumePanelWhenMuted ?? this.showVolumePanelWhenMuted,
      mediaControls: mediaControls ?? this.mediaControls,
      mediaTitle: clearMediaTitle ? null : mediaTitle ?? this.mediaTitle,
      navigationGuidance: navigationGuidance ?? this.navigationGuidance,
      iosSession: iosSession ?? this.iosSession,
      backgroundPlayback: backgroundPlayback ?? this.backgroundPlayback,
      pauseWhenUnplugged: pauseWhenUnplugged ?? this.pauseWhenUnplugged,
    );
  }

  /// Wire format for the native side.
  Map<String, Object?> toMap() => {
    'respectSilentMode': respectSilentMode,
    'otherAudio': otherAudio.name,
    'manageAudioSession': manageAudioSession,
    'showVolumePanelWhenMuted': showVolumePanelWhenMuted,
    'mediaControls': mediaControls,
    'mediaTitle': mediaTitle,
    'navigationGuidance': navigationGuidance,
    'iosSession': iosSession.toMap(),
    'backgroundPlayback': backgroundPlayback,
    'pauseWhenUnplugged': pauseWhenUnplugged,
  };

  @override
  bool operator ==(Object other) =>
      other is AudioConfig &&
      other.respectSilentMode == respectSilentMode &&
      other.otherAudio == otherAudio &&
      other.manageAudioSession == manageAudioSession &&
      other.showVolumePanelWhenMuted == showVolumePanelWhenMuted &&
      other.mediaControls == mediaControls &&
      other.mediaTitle == mediaTitle &&
      other.navigationGuidance == navigationGuidance &&
      other.iosSession == iosSession &&
      other.backgroundPlayback == backgroundPlayback &&
      other.pauseWhenUnplugged == pauseWhenUnplugged;

  @override
  int get hashCode => Object.hash(
    respectSilentMode,
    otherAudio,
    manageAudioSession,
    showVolumePanelWhenMuted,
    mediaControls,
    mediaTitle,
    navigationGuidance,
    iosSession,
    backgroundPlayback,
    pauseWhenUnplugged,
  );
}

/// The values of [TtsException.code].
///
/// ```dart
/// try {
///   await tts.speak(text).done;
/// } on TtsException catch (error) {
///   if (error.code == TtsErrorCodes.notAllowed) showTapToListenButton();
/// }
/// ```
abstract final class TtsErrorCodes {
  /// There is no speech engine, it could not be started, or it stopped
  /// working and could not be started again.
  static const String engineUnavailable = 'engine_unavailable';

  /// No voice for the language is installed. The exception is a
  /// [VoiceUnavailableException].
  static const String voiceUnavailable = 'voice_unavailable';

  /// The browser does not allow speech yet: the user has to interact with the
  /// page first, by pressing a button for example.
  static const String notAllowed = 'not_allowed';

  /// The voice works over the network, and that failed.
  static const String network = 'network';

  /// The sound could not be played: there is no audio device, or it is busy.
  static const String outputFailed = 'output_failed';

  /// The audio file could not be written.
  static const String fileFailed = 'file_failed';

  /// The text is too long for the engine.
  static const String textTooLong = 'text_too_long';

  /// The engine could not speak the text, for a reason it did not give or
  /// that none of the other codes describes.
  static const String synthesisFailed = 'synthesis_failed';

  /// This platform does not offer what was asked for.
  static const String unsupported = 'unsupported';

  /// fluent_tts has no implementation for this platform.
  static const String unsupportedPlatform = 'unsupported_platform';

  /// Background reading was asked for, but the app has not declared it. The
  /// message says what to add.
  static const String backgroundNotSetUp = 'background_not_set_up';

  /// The platform did not accept the arguments.
  static const String badArguments = 'bad_arguments';

  /// Anything else.
  static const String unknown = 'unknown';
}

/// Thrown, or delivered through [SpeechFailed], when the platform engine
/// cannot do what was asked.
class TtsException implements Exception {
  const TtsException(this.code, this.message);

  /// Short machine-readable code: one of [TtsErrorCodes].
  final String code;

  /// Human-readable description of what went wrong.
  final String message;

  @override
  String toString() => 'TtsException($code): $message';
}

/// The utterance asked for a language that has no installed voice.
///
/// Its [code] is `voice_unavailable`. Show the user their options:
/// installing the voice (`FluentTts().openVoiceSettings()` takes them to the
/// right screen) or, when [relatedVoices] is not empty, using one of those.
/// `showMissingVoiceDialog` and `MissingVoicePrompt` from
/// `package:fluent_tts/widgets.dart` do exactly that.
class VoiceUnavailableException extends TtsException {
  VoiceUnavailableException(
    this.language, {
    this.relatedVoices = const <Voice>[],
    this.downloadable = false,
    this.settingsOpened = false,
    this.text,
    this.options,
  }) : super(
         'voice_unavailable',
         downloadable
             ? 'The voice for "$language" has not been downloaded yet.'
             : 'No voice for "$language" is installed on this device.',
       );

  /// The language that was asked for.
  final String language;

  /// Whether the engine offers a voice for the language that only needs to
  /// be downloaded (Android).
  final bool downloadable;

  /// What was going to be spoken, and how, so that it can be spoken again
  /// once the user has decided what to do.
  final String? text;

  /// The options [text] was to be spoken with.
  final SpeechOptions? options;

  /// Installed voices of related languages that could read the text
  /// instead, best match first. Only filled in for
  /// [VoiceFallback.askFirst], where using one is the user's decision;
  /// empty if there are none.
  final List<Voice> relatedVoices;

  /// Whether the plugin already opened the system's voice settings for the
  /// user (see `FluentTts.openSettingsWhenVoiceMissing`).
  final bool settingsOpened;
}

/// Something that happened to an utterance.
///
/// The class is sealed, so a `switch` over it is checked for exhaustiveness.
sealed class SpeechEvent {
  const SpeechEvent(this.utteranceId);

  /// Id of the utterance this event belongs to.
  final String utteranceId;
}

/// Audio started playing.
final class SpeechStarted extends SpeechEvent {
  const SpeechStarted(super.utteranceId);
}

/// The engine is about to speak the word at [start]..[end] of the text.
///
/// Offsets are UTF-16 code units, the same units as Dart `String` indices,
/// and always refer to the full text that was passed to `speak`.
final class SpeechWord extends SpeechEvent {
  const SpeechWord(
    super.utteranceId, {
    required this.start,
    required this.end,
    required this.word,
  });

  /// Offset in the text where the word starts.
  final int start;

  /// Offset in the text just past the word's end.
  final int end;

  /// The word itself: the text from [start] to [end].
  final String word;
}

/// The device's media volume is at zero, so this utterance cannot be heard.
///
/// Sent once, before [SpeechStarted], on Android and iOS. The utterance
/// still runs; show the user a hint to turn the volume up.
final class SpeechMuted extends SpeechEvent {
  const SpeechMuted(super.utteranceId);
}

final class SpeechPaused extends SpeechEvent {
  const SpeechPaused(super.utteranceId);
}

final class SpeechResumed extends SpeechEvent {
  const SpeechResumed(super.utteranceId);
}

final class SpeechCompleted extends SpeechEvent {
  const SpeechCompleted(super.utteranceId);
}

final class SpeechCancelled extends SpeechEvent {
  const SpeechCancelled(super.utteranceId);
}

/// The utterance could not be spoken; [error] says why. Terminal.
final class SpeechFailed extends SpeechEvent {
  const SpeechFailed(super.utteranceId, this.error);

  /// What went wrong.
  final TtsException error;
}
