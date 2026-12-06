import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../data/book_files.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';

/// Reads one book: scroll, zoom, select text, search. Remembers the page. Highlights and pen are not here yet.
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.bookId});
  final String bookId;
  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  final _controller = PdfViewerController();
  late final PdfTextSearcher _searcher = PdfTextSearcher(_controller)..addListener(_onSearch);
  final _query = TextEditingController();
  Book? _book;
  String? _path;
  bool _loaded = false;
  bool _searching = false;
  int? _page;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final book = await ref.read(booksRepositoryProvider).get(widget.bookId);
    final path = book == null ? null : await ref.read(bookFilesProvider).pathOf(book.id);
    if (!mounted) return;
    setState(() {
      _book = book;
      _path = path;
      _loaded = true;
    });
    if (book != null && path != null) await ref.read(booksRepositoryProvider).saveProgress(book.id, book.lastPage);
  }

  void _onSearch() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _searcher.removeListener(_onSearch);
    _searcher.dispose();
    _query.dispose();
    super.dispose();
  }

  void _search(String q) {
    final t = q.trim();
    if (t.isEmpty) {
      _searcher.resetTextSearch();
    } else {
      _searcher.startTextSearch(t);
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    if (!_loaded) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    if (book == null || _path == null) {
      return Scaffold(
        appBar: AppBar(title: Text(book?.title ?? 'Book')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(book == null ? 'This book no longer exists.' : 'The PDF file is missing from this phone. Remove it from Books and add it again.'),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Back to Books')),
          ]),
        ),
      );
    }
    final total = _controller.isReady ? _controller.pageCount : null;
    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                key: const Key('reader-search'),
                controller: _query,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(hintText: 'Search in this book', border: InputBorder.none),
                onSubmitted: _search,
              )
            : Text(book.title, overflow: TextOverflow.ellipsis),
        actions: [
          if (_searching) ...[
            Center(child: Text(_searcher.isSearching ? 'Searching' : '${_searcher.matches.isEmpty ? 0 : (_searcher.currentIndex ?? 0) + 1} of ${_searcher.matches.length}')),
            IconButton(tooltip: 'Previous match', icon: const Icon(Icons.keyboard_arrow_up), onPressed: _searcher.matches.isEmpty ? null : _searcher.goToPrevMatch),
            IconButton(tooltip: 'Next match', icon: const Icon(Icons.keyboard_arrow_down), onPressed: _searcher.matches.isEmpty ? null : _searcher.goToNextMatch),
          ],
          IconButton(
            tooltip: _searching ? 'Close search' : 'Search',
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () {
              setState(() => _searching = !_searching);
              if (!_searching) {
                _query.clear();
                _searcher.resetTextSearch();
              }
            },
          ),
        ],
      ),
      body: Stack(children: [
        PdfViewer.file(
          _path!,
          controller: _controller,
          params: PdfViewerParams(
            textSelectionParams: const PdfTextSelectionParams(),
            pagePaintCallbacks: [_searcher.pageTextMatchPaintCallback],
            calculateInitialPageNumber: (doc, controller) => book.lastPage.clamp(1, doc.pages.length),
            onViewerReady: (doc, controller) {
              if (mounted) setState(() {});
            },
            onPageChanged: (page) {
              if (page == null) return;
              _page = page;
              ref.read(booksRepositoryProvider).saveProgress(book.id, page);
              if (mounted) setState(() {});
            },
          ),
        ),
        if (_page != null && total != null)
          Positioned(
            right: 12,
            bottom: 12,
            child: Material(
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(16),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: Text('Page $_page of $total')),
            ),
          ),
      ]),
    );
  }
}
