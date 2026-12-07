import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// Removes everything this app keeps on the phone for one user (database and PDF books). Behind an
/// interface so tests need no phone.
abstract class LocalWipe {
  Future<void> wipe(String userId);
}

class DeviceWipe implements LocalWipe {
  @override
  Future<void> wipe(String userId) async {
    final safe = userId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final root = (await getApplicationDocumentsDirectory()).path;
    for (final suffix in ['.sqlite', '.sqlite-wal', '.sqlite-shm', '.sqlite-journal']) {
      final f = File('$root/learivo_$safe$suffix');
      try {
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    final books = Directory('$root/learivo_books/$safe');
    try {
      if (await books.exists()) await books.delete(recursive: true);
    } catch (_) {}
  }
}

final localWipeProvider = Provider<LocalWipe>((ref) => DeviceWipe());
