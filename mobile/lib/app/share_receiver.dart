import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/providers.dart';
import '../platform/shared_files.dart';

/// Adds a PDF shared from another app to Books and says so. Only mounted while signed in, so a file
/// shared before sign-in waits until the student is in.
class ShareReceiver extends ConsumerStatefulWidget {
  const ShareReceiver({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<ShareReceiver> createState() => _ShareReceiverState();
}

class _ShareReceiverState extends ConsumerState<ShareReceiver> {
  StreamSubscription<SharedPdf>? _sub;

  @override
  void initState() {
    super.initState();
    final source = ref.read(sharedPdfSourceProvider);
    _sub = source.incoming.listen(_handle);
    source.takePending().then((p) {
      if (p != null) _handle(p);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _handle(SharedPdf pdf) async {
    String message;
    try {
      final bytes = await pdf.read();
      final book = await ref.read(booksRepositoryProvider).add(pdf.name, bytes);
      message = 'Added "${book.title}" to Books.';
    } on FormatException catch (e) {
      message = e.message;
    } catch (_) {
      message = 'Could not add that PDF. Check there is enough space on the phone.';
    }
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
