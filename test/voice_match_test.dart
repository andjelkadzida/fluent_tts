import 'package:fluent_tts/src/voice_match.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ({String locale, bool isDefault}) voice(
    String locale, {
    bool isDefault = false,
  }) => (locale: locale, isDefault: isDefault);

  test('the only voice of a language is chosen, whatever its region', () {
    final voices = [voice('en-US', isDefault: true), voice('de-DE')];
    expect(chooseVoice('de-DE', voices), 1);
    expect(chooseVoice('de-AT', voices), 1);
    expect(chooseVoice('de', voices), 1);
  });

  test('a voice of the region asked for comes before other regions', () {
    final voices = [voice('de-DE', isDefault: true), voice('de-AT')];
    expect(chooseVoice('de-AT', voices), 1);
  });

  test('among several it is the one the browser marks as default', () {
    final voices = [voice('en-GB'), voice('en-US'), voice('en-US')];
    expect(chooseVoice('en-US', voices), isNull);
    voices[2] = voice('en-US', isDefault: true);
    expect(chooseVoice('en-US', voices), 2);
  });

  test('several of other regions and no default are left to the browser', () {
    expect(chooseVoice('de-AT', [voice('de-DE'), voice('de-CH')]), isNull);
  });

  test('tags are compared without regard to case or separator', () {
    expect(chooseVoice('sr-Latn-RS', [voice('SR_rs')]), 0);
    expect(chooseVoice('pt_BR', [voice('pt-PT'), voice('pt_BR')]), 1);
  });

  test('a language without a voice is left to the browser', () {
    expect(chooseVoice('hr-HR', [voice('en-US', isDefault: true)]), isNull);
    expect(chooseVoice('hr-HR', []), isNull);
  });
}
