import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../features/auth/auth_repository.dart';

/// Where the PDF files themselves live, behind a small interface so tests need no phone.
abstract class BookFiles {
  Future<void> write(String id, Uint8List bytes);

  /// The file's path, or null when it is gone (for example the phone's storage was cleared).
  Future<String?> pathOf(String id);
  Future<void> delete(String id);
}

/// App-private storage, one folder per signed-in user.
class DeviceBookFiles implements BookFiles {
  DeviceBookFiles(this.userId);
  final String userId;

  Future<File> _file(String id) async {
    final root = await getApplicationDocumentsDirectory();
    final safeUser = userId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final safeId = id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final dir = Directory('${root.path}/learivo_books/$safeUser');
    await dir.create(recursive: true);
    return File('${dir.path}/$safeId.pdf');
  }

  @override
  Future<void> write(String id, Uint8List bytes) async => (await _file(id)).writeAsBytes(bytes, flush: true);

  @override
  Future<String?> pathOf(String id) async {
    final f = await _file(id);
    return await f.exists() ? f.path : null;
  }

  @override
  Future<void> delete(String id) async {
    final f = await _file(id);
    if (await f.exists()) await f.delete();
  }
}

final bookFilesProvider = Provider<BookFiles>((ref) {
  final uid = ref.watch(userIdProvider).value;
  if (uid == null) throw StateError('No signed-in user');
  return DeviceBookFiles(uid);
});
