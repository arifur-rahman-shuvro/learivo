import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

/// A text file the student chose.
class PickedText {
  const PickedText(this.name, this.text);
  final String name, text;
}

/// Opening and sharing files, behind one small interface so screens can be tested without the phone.
abstract class FileGateway {
  /// Null when the student cancels. Throws [FormatException] for a file that is too big.
  Future<PickedText?> pickText();
  Future<void> shareText(String fileName, String mimeType, String content);
}

const maxImportBytes = 10 * 1024 * 1024;

class DeviceFileGateway implements FileGateway {
  @override
  Future<PickedText?> pickText() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['json', 'csv', 'txt']);
    if (f == null) return null;
    final size = await f.length();
    if (size != null && size > maxImportBytes) {
      throw const FormatException('That file is larger than 10 MB. Split it into smaller files.');
    }
    final bytes = await f.readAsBytes();
    if (bytes.length > maxImportBytes) {
      throw const FormatException('That file is larger than 10 MB. Split it into smaller files.');
    }
    return PickedText(f.name, utf8.decode(bytes, allowMalformed: true));
  }

  @override
  Future<void> shareText(String fileName, String mimeType, String content) async {
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(utf8.encode(content), mimeType: mimeType)],
      fileNameOverrides: [fileName],
    ));
  }
}

final fileGatewayProvider = Provider<FileGateway>((ref) => DeviceFileGateway());
