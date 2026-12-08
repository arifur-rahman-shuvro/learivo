import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/providers.dart';
import '../platform/shared_files.dart';
import '../sync/sync_controller.dart';

/// The note title: the sender's subject, else the first line of the text.
String shareNoteTitle(SharedText t) {
  final base = t.subject.trim().isNotEmpty ? t.subject.trim() : t.text.trim().split('\n').first.trim();
  return base.length <= 80 ? base : '${base.substring(0, 77)}...';
}

/// Adds a PDF shared from another app to Books, or text to Notes, and says so. Only mounted while signed in, so a file
/// shared before sign-in waits until the student is in.
class ShareReceiver extends ConsumerStatefulWidget {
  const ShareReceiver({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<ShareReceiver> createState() => _ShareReceiverState();
}

class _ShareReceiverState extends ConsumerState<ShareReceiver> {
  StreamSubscription<SharedItem>? _sub;

  @override
  void initState() {
    super.initState();
    final source = ref.read(sharedSourceProvider);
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

  Future<void> _handle(SharedItem item) async {
    String message;
    try {
      switch (item) {
        case SharedPdf pdf:
          final bytes = await pdf.read();
          final book = await ref.read(booksRepositoryProvider).add(pdf.name, bytes);
          message = 'Added "${book.title}" to Books.';
        case SharedText t:
          if (t.text.trim().length > 10000) {
            message = 'That text is longer than 10,000 characters, so it was not saved. Share a shorter piece.';
          } else {
            await ref.read(workspaceRepositoryProvider).saveNote(title: shareNoteTitle(t), body: t.text);
            try {
              ref.read(syncControllerProvider.notifier).kick();
            } catch (_) {}
            message = 'Saved as a note. Open Notes to see it.';
          }
      }
    } on FormatException catch (e) {
      message = e.message;
    } catch (_) {
      message = 'Could not save that. Check there is enough space on the phone.';
    }
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
