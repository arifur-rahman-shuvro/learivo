import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/widgets/empty_state.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/db/app_database.dart';
import '../../data/file_gateway.dart';
import '../../data/providers.dart';
import '../../domain/reading_clock.dart';
import 'reader_screen.dart';

String sizeText(int bytes) {
  if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
  return '$bytes B';
}

/// PDF books kept on this phone. They are not sent to the cloud.
class BooksScreen extends ConsumerStatefulWidget {
  const BooksScreen({super.key});
  @override
  ConsumerState<BooksScreen> createState() => _BooksScreenState();
}

class _BooksScreenState extends ConsumerState<BooksScreen> {
  List<Book>? _books;
  String? _message;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final b = await ref.read(booksRepositoryProvider).list();
    if (mounted) setState(() => _books = b);
  }

  Future<void> _add() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final f = await ref.read(fileGatewayProvider).pickPdf();
      if (f == null) return;
      await ref.read(booksRepositoryProvider).add(f.name, f.bytes);
      await _load();
    } on FormatException catch (e) {
      if (mounted) setState(() => _message = e.message);
    } catch (_) {
      if (mounted) setState(() => _message = 'Could not add that file. Check there is enough space on the phone.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(Book b) async {
    await Navigator.of(context, rootNavigator: true).push<void>(MaterialPageRoute(builder: (_) => ReaderScreen(bookId: b.id)));
    await _load();
  }

  Future<void> _rename(Book b) async {
    final c = TextEditingController(text: b.title);
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename book'),
        content: TextField(controller: c, autofocus: true, maxLength: 200, decoration: const InputDecoration(labelText: 'Title')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Save')),
        ],
      ),
    );
    if (title == null) return;
    try {
      await ref.read(booksRepositoryProvider).rename(b.id, title);
      await _load();
    } on FormatException catch (e) {
      if (mounted) setState(() => _message = e.message);
    }
  }

  Future<void> _remove(Book b) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove "${b.title}"?'),
        content: const Text('The PDF is deleted from this phone. Your questions and notes are not touched.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(booksRepositoryProvider).remove(b.id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final books = _books;
    return Scaffold(
      appBar: AppBar(title: const Text('Books')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _add,
        icon: const Icon(Icons.add),
        label: const Text('Add a PDF'),
      ),
      body: books == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                Text('PDFs stay on this phone only. They are not sent to the cloud.', style: text.bodySmall),
                if (books.fold<int>(0, (a, b) => a + b.readSeconds) >= 60)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Total reading time: ${readingTimeText(books.fold<int>(0, (a, b) => a + b.readSeconds))}',
                        key: const Key('books-total-time'), style: text.bodySmall),
                  ),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_message!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
                if (books.isEmpty)
                  const Padding(padding: EdgeInsets.only(top: 24), child: EmptyState(art: EmptyArt.books, message: 'No books yet. Tap Add a PDF and choose a file from your phone.')),
                for (final b in books)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.picture_as_pdf_outlined),
                    title: Text(b.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${sizeText(b.sizeBytes)}${b.openedAt != null ? ', stopped on page ${b.lastPage}' : ', not opened yet'}${b.readSeconds >= 60 ? ', read ${readingTimeText(b.readSeconds)}' : ''}'),
                    onTap: () => _open(b),
                    trailing: PopupMenuButton<String>(
                      tooltip: 'More for ${b.title}',
                      onSelected: (v) => v == 'rename' ? _rename(b) : _remove(b),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'rename', child: Text('Rename')),
                        PopupMenuItem(value: 'remove', child: Text('Remove')),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
