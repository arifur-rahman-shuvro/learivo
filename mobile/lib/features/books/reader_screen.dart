import 'dart:ui' as ui;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../data/book_files.dart';
import '../../data/books_repository.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../domain/pdf_ink.dart';
import '../../domain/pdf_marks.dart';
import 'ink_layer.dart';
import '../../domain/reading_clock.dart';
import '../../domain/reading_theme.dart';

/// Reads one book: scroll, zoom, select text, search, highlights, bookmarks and pen writing. Remembers the page.
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.bookId});
  final String bookId;
  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> with WidgetsBindingObserver {
  final _clock = ReadingClock(DateTime.now);
  Timer? _flushTimer;
  final _controller = PdfViewerController();
  late final PdfTextSearcher _searcher = PdfTextSearcher(_controller)..addListener(_onSearch);
  final _query = TextEditingController();
  Book? _book;
  String? _path;
  bool _loaded = false;
  bool _searching = false;
  int? _page;
  List<BookBookmark> _bookmarks = [];
  List<BookHighlight> _highlights = [];
  final Map<String, List<PageRect>> _rects = {};
  PdfTextSelection? _selection;
  ReadingTheme _theme = ReadingTheme.normal;
  late final InkController _ink = InkController(onSave: _saveInk);
  bool _inkOn = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ink.addListener(_inkMessage);
    _clock.start();
    // Save every half minute so little is lost if the phone kills the app.
    _flushTimer = Timer.periodic(const Duration(seconds: 30), (_) => _flushTime());
    _load();
  }

  /// Applies the reading theme over the pages (the tools and buttons are not affected).
  Widget _themed(Widget viewer) {
    final m = _theme.matrix;
    return m == null ? viewer : ColorFiltered(colorFilter: ColorFilter.matrix(m), child: viewer);
  }

  void _saveInk(List<InkStroke> strokes) {
    ref.read(inkRepositoryProvider).save(widget.bookId, strokes).catchError((Object _) {
      if (mounted) _toast('Could not save the writing on this phone.');
    });
  }

  void _inkMessage() {
    final msg = _ink.message;
    if (msg == null) return;
    _ink.message = null;
    if (mounted) _toast(msg);
  }

  void _toggleInk() {
    setState(() => _inkOn = !_inkOn);
    _ink.setTool(_inkOn ? InkTool.pen : null);
  }

  Future<void> _load() async {
    final book = await ref.read(booksRepositoryProvider).get(widget.bookId);
    final path = book == null ? null : await ref.read(bookFilesProvider).pathOf(book.id);
    final theme = await ref.read(booksRepositoryProvider).readerTheme();
    final strokes = book == null ? const <InkStroke>[] : await ref.read(inkRepositoryProvider).load(book.id);
    if (!mounted) return;
    _ink.setStrokes(strokes);
    setState(() {
      _theme = theme;
      _book = book;
      _path = path;
      _loaded = true;
    });
    if (book != null && path != null) {
      await ref.read(booksRepositoryProvider).saveProgress(book.id, book.lastPage);
      await _reloadMarks();
    }
  }

  Future<void> _reloadMarks() async {
    final repo = ref.read(booksRepositoryProvider);
    final b = await repo.bookmarks(widget.bookId);
    final h = await repo.highlights(widget.bookId);
    if (!mounted) return;
    setState(() {
      _bookmarks = b;
      _highlights = h;
      _rects
        ..clear()
        ..addAll({for (final x in h) x.id: BooksRepository.rectsOf(x)});
    });
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _toggleBookmark() async {
    final page = _page ?? _book!.lastPage;
    final on = await ref.read(booksRepositoryProvider).toggleBookmark(widget.bookId, page);
    await _reloadMarks();
    _toast(on ? 'Bookmarked page $page' : 'Bookmark removed from page $page');
  }

  /// Marks the selected text in the chosen colour, one highlight per page it touches.
  Future<void> _highlight(String color) async {
    final sel = _selection;
    final doc = _controller.document;
    if (sel == null || !sel.hasSelectedText) return;
    final ranges = await sel.getSelectedTextRanges();
    final repo = ref.read(booksRepositoryProvider);
    var made = 0;
    for (final range in ranges) {
      final page = doc.pages[range.pageNumber - 1];
      final boxes = <PageRect>[];
      for (var i = range.start; i < range.end && i < range.pageText.charRects.length; i++) {
        final c = range.pageText.charRects[i];
        final r = fromPdfBox(c.left, c.top, c.right, c.bottom, page.width, page.height);
        if (r != null) boxes.add(r);
      }
      final id = await repo.addHighlight(widget.bookId, range.pageNumber, tighten(boxes), range.text, color: color);
      if (id != null) made++;
    }
    await _reloadMarks();
    _toast(made == 0 ? 'Nothing to highlight there' : 'Highlighted');
  }

  void _paintHighlights(ui.Canvas canvas, ui.Rect pageRect, PdfPage page) {
    for (final h in _highlights) {
      if (h.page != page.pageNumber) continue;
      final paint = ui.Paint()..color = ui.Color(highlightArgb[h.color] ?? highlightArgb['yellow']!);
      for (final r in _rects[h.id] ?? const <PageRect>[]) {
        canvas.drawRect(
          ui.Rect.fromLTWH(pageRect.left + r.x * pageRect.width, pageRect.top + r.y * pageRect.height, r.w * pageRect.width, r.h * pageRect.height),
          paint,
        );
      }
    }
  }

  Future<void> _showMarks() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _MarksSheet(
        bookmarks: _bookmarks,
        highlights: _highlights,
        onGo: (page) {
          Navigator.pop(ctx);
          _controller.goToPage(pageNumber: page);
        },
        onDeleteBookmark: (b) async {
          await ref.read(booksRepositoryProvider).deleteBookmark(b.id);
          await _reloadMarks();
          if (ctx.mounted) Navigator.pop(ctx);
        },
        onDeleteHighlight: (h) async {
          await ref.read(booksRepositoryProvider).deleteHighlight(h.id);
          await _reloadMarks();
          if (ctx.mounted) Navigator.pop(ctx);
        },
        onNote: (h) async {
          Navigator.pop(ctx);
          await _editNote(h);
        },
      ),
    );
  }

  Future<void> _editNote(BookHighlight h) async {
    final c = TextEditingController(text: h.note);
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Note on this highlight'),
        content: TextField(controller: c, autofocus: true, maxLines: 4, maxLength: BooksRepository.noteLimit),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Save')),
        ],
      ),
    );
    if (text == null) return;
    await ref.read(booksRepositoryProvider).updateHighlight(h.id, note: text.trim());
    await _reloadMarks();
  }


  void _onSearch() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _clock.start();
    } else {
      _clock.stop();
      _flushTime();
    }
  }

  void _flushTime() {
    final secs = _clock.take();
    if (secs > 0) ref.read(booksRepositoryProvider).addReadingTime(widget.bookId, secs).catchError((Object _) {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _flushTimer?.cancel();
    _clock.stop();
    _flushTime();
    _ink.removeListener(_inkMessage);
    _ink.dispose();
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
          if (!_searching) ...[
            IconButton(
              key: const Key('bookmark-page'),
              tooltip: 'Bookmark this page',
              icon: Icon(_bookmarks.any((b) => b.page == (_page ?? book.lastPage)) ? Icons.bookmark : Icons.bookmark_border),
              onPressed: _toggleBookmark,
            ),
            IconButton(
              key: const Key('toggle-pen'),
              tooltip: _inkOn ? 'Close pen tools' : 'Pen and eraser',
              icon: Icon(_inkOn ? Icons.edit : Icons.edit_outlined),
              onPressed: _toggleInk,
            ),
            IconButton(
              key: const Key('open-marks'),
              tooltip: 'Bookmarks and highlights',
              icon: const Icon(Icons.list_alt),
              onPressed: _showMarks,
            ),
          ],
          PopupMenuButton<ReadingTheme>(
            key: const Key('reader-theme'),
            tooltip: 'Reading theme',
            icon: const Icon(Icons.palette_outlined),
            onSelected: (t) async {
              setState(() => _theme = t);
              await ref.read(booksRepositoryProvider).setReaderTheme(t);
            },
            itemBuilder: (_) => [
              for (final t in ReadingTheme.values)
                CheckedPopupMenuItem(value: t, checked: t == _theme, child: Text(t.label)),
            ],
          ),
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
        _themed(PdfViewer.file(
          _path!,
          controller: _controller,
          params: PdfViewerParams(
            textSelectionParams: PdfTextSelectionParams(
              onTextSelectionChange: (sel) {
                final had = _selection?.hasSelectedText ?? false;
                _selection = sel;
                if (had != sel.hasSelectedText && mounted) setState(() {});
              },
            ),
            pagePaintCallbacks: [_paintHighlights, _searcher.pageTextMatchPaintCallback],
            pageOverlaysBuilder: (context, pageRect, page) => [Positioned.fill(child: InkLayer(controller: _ink, page: page.pageNumber))],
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
        )),
        if (!_inkOn && (_selection?.hasSelectedText ?? false))
          Positioned(
            left: 12,
            right: 12,
            bottom: 56,
            child: Material(
              elevation: 3,
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(24),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  for (final c in highlightColors)
                    IconButton(
                      key: Key('highlight-$c'),
                      tooltip: 'Highlight $c',
                      onPressed: () => _highlight(c),
                      icon: CircleAvatar(radius: 12, backgroundColor: Color(highlightArgb[c]! | 0xFF000000)),
                    ),
                ]),
              ),
            ),
          ),
        if (_inkOn)
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: InkToolbar(controller: _ink, onUndoEmpty: () => _toast('Nothing to undo')),
          ),
        if (_page != null && total != null)
          Positioned(
            right: 12,
            bottom: _inkOn ? 120 : 12,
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

class _MarksSheet extends StatelessWidget {
  const _MarksSheet({
    required this.bookmarks,
    required this.highlights,
    required this.onGo,
    required this.onDeleteBookmark,
    required this.onDeleteHighlight,
    required this.onNote,
  });
  final List<BookBookmark> bookmarks;
  final List<BookHighlight> highlights;
  final void Function(int page) onGo;
  final void Function(BookBookmark) onDeleteBookmark;
  final void Function(BookHighlight) onDeleteHighlight;
  final void Function(BookHighlight) onNote;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.all(16),
        children: [
          Text('Bookmarks', style: text.titleMedium),
          if (bookmarks.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('None yet. Tap the bookmark icon on a page.')),
          for (final b in bookmarks)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.bookmark),
              title: Text(b.label),
              onTap: () => onGo(b.page),
              trailing: IconButton(tooltip: 'Remove bookmark on page ${b.page}', icon: const Icon(Icons.delete_outline), onPressed: () => onDeleteBookmark(b)),
            ),
          const SizedBox(height: 16),
          Text('Highlights', style: text.titleMedium),
          if (highlights.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('None yet. Select some text and pick a colour.')),
          for (final h in highlights)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(radius: 10, backgroundColor: Color((highlightArgb[h.color] ?? highlightArgb['yellow']!) | 0xFF000000)),
              title: Text(h.quote, maxLines: 3, overflow: TextOverflow.ellipsis),
              subtitle: Text('Page ${h.page}${h.note.isEmpty ? '' : '\n${h.note}'}'),
              isThreeLine: h.note.isNotEmpty,
              onTap: () => onGo(h.page),
              trailing: PopupMenuButton<String>(
                tooltip: 'More for this highlight',
                onSelected: (v) => v == 'note' ? onNote(h) : onDeleteHighlight(h),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'note', child: Text('Add or edit note')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
