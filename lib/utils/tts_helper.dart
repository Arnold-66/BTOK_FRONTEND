import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Applies the same voice/rate/pitch settings used on the Text-to-Speech page
/// (see lib/text_to_speech_page.dart) so speech sounds consistent across the app.
Future<void> applySavedVoiceSettings(FlutterTts tts) async {
  final prefs = await SharedPreferences.getInstance();
  final voiceGender = prefs.getString('voice_gender') ?? 'Female';
  final speechRate = prefs.getDouble('speech_rate') ?? 0.5;
  final speechPitch = prefs.getDouble('speech_pitch') ?? 1.0;

  await tts.setLanguage("en-US");
  await tts.setSpeechRate(speechRate);
  await tts.setPitch(speechPitch);

  if (voiceGender == "Male") {
    await tts.setVoice({"name": "en-us-x-tpd-network", "locale": "en-US"});
  } else {
    await tts.setVoice({"name": "en-us-x-sfg-network", "locale": "en-US"});
  }
}
