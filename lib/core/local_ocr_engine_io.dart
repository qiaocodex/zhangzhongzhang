import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class LocalOcrEngine {
  static bool get isSupported => Platform.isAndroid || Platform.isIOS;

  static Future<String> recognize(String path) async {
    if (!isSupported) {
      throw UnsupportedError('On-device OCR requires Android or iOS');
    }
    final recognizer = TextRecognizer(script: TextRecognitionScript.chinese);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(path),
      );
      return result.text.trim();
    } finally {
      await recognizer.close();
    }
  }
}
