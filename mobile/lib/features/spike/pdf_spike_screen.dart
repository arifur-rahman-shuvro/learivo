import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import 'sample_pdf.dart';

/// Phase 1.6 spike: can the PDF package render, select text, search and paint over pages?
class PdfSpikeScreen extends StatefulWidget {
  const PdfSpikeScreen({super.key});
  @override
  State<PdfSpikeScreen> createState() => _PdfSpikeScreenState();
}

class _PdfSpikeScreenState extends State<PdfSpikeScreen> {
  final controller = PdfViewerController();
  late final PdfTextSearcher searcher = PdfTextSearcher(controller)..addListener(_onSearch);
  final bytes = buildSamplePdf('Learivo PDF spike: select, search and highlight this text');

  void _onSearch() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    searcher.removeListener(_onSearch);
    searcher.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('PDF spike'),
        actions: [
          IconButton(
            tooltip: 'Search "spike"',
            icon: const Icon(Icons.search),
            onPressed: () => searcher.startTextSearch('spike'),
          ),
          Center(child: Text('${searcher.matches.length} matches')),
          const SizedBox(width: 12),
        ],
      ),
      body: PdfViewer.data(
        bytes,
        sourceName: 'sample.pdf',
        controller: controller,
        params: PdfViewerParams(
          textSelectionParams: const PdfTextSelectionParams(),
          pagePaintCallbacks: [searcher.pageTextMatchPaintCallback],
        ),
      ),
    );
  }
}
