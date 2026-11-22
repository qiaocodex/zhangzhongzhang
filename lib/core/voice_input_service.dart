import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

class VoiceInputService {
  final SpeechToText _speech = SpeechToText();
  bool _initialized = false;

  ValueChanged<String>? _onText;
  ValueChanged<String>? _onError;
  VoidCallback? _onDone;

  Future<bool> start({
    required String localeId,
    required ValueChanged<String> onText,
    required ValueChanged<String> onError,
    required VoidCallback onDone,
  }) async {
    _onText = onText;
    _onError = onError;
    _onDone = onDone;
    if (!_initialized) {
      _initialized = await _speech.initialize(
        onError: (error) => _onError?.call(error.errorMsg),
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            _onDone?.call();
          }
        },
      );
    }
    if (!_initialized || !_speech.isAvailable) return false;
    await _speech.listen(
      onResult: (result) => _onText?.call(result.recognizedWords),
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
        localeId: localeId,
        listenFor: const Duration(seconds: 60),
        pauseFor: const Duration(seconds: 5),
      ),
    );
    return true;
  }

  Future<void> stop() async {
    if (_speech.isListening) await _speech.stop();
  }

  Future<void> cancel() async {
    _onText = null;
    if (_speech.isListening) await _speech.cancel();
  }
}
