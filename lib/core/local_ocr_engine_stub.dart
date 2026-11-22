class LocalOcrEngine {
  static bool get isSupported => false;

  static Future<String> recognize(String path) async {
    throw UnsupportedError('On-device OCR requires Android or iOS');
  }
}
