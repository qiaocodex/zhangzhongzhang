import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

class PickedBinaryFile {
  final String name;
  final Uint8List bytes;
  final String? path;

  const PickedBinaryFile({required this.name, required this.bytes, this.path});
}

Future<List<PickedBinaryFile>> pickBinaryFiles({
  required List<String> extensions,
  bool allowMultiple = false,
}) async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: extensions,
    allowMultiple: allowMultiple,
    withData: true,
  );
  if (result == null) return const [];
  return [
    for (final file in result.files)
      if (file.bytes != null)
        PickedBinaryFile(name: file.name, bytes: file.bytes!, path: file.path),
  ];
}

Future<Uint8List?> pickFileBytes({required List<String> extensions}) async {
  final files = await pickBinaryFiles(extensions: extensions);
  return files.isEmpty ? null : files.first.bytes;
}

Future<String?> pickTextFile({required List<String> extensions}) async {
  final bytes = await pickFileBytes(extensions: extensions);
  if (bytes == null) return null;
  return utf8.decode(bytes, allowMalformed: true);
}

Future<bool> saveTextFile({
  required String fileName,
  required String content,
  required String extension,
  bool withBom = false,
}) async {
  final text = withBom ? '\uFEFF$content' : content;
  return saveBinaryFile(
    fileName: fileName,
    bytes: Uint8List.fromList(utf8.encode(text)),
    extension: extension,
  );
}

Future<bool> saveBinaryFile({
  required String fileName,
  required Uint8List bytes,
  required String extension,
}) async {
  final path = await FilePicker.platform.saveFile(
    dialogTitle: fileName,
    fileName: fileName,
    type: FileType.custom,
    allowedExtensions: [extension],
    bytes: bytes,
  );
  return path != null;
}
