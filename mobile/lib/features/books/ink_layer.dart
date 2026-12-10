import 'dart:math' as m;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ids.dart';
import '../../domain/pdf_ink.dart';

enum InkTool { pen, eraser }

/// What the pen needs to know, shared by every page: the strokes, the tool, colour and thickness,
/// and the undo list. Page overlays listen to it, so they repaint without rebuilding the PDF viewer.
class InkController extends ChangeNotifier {
  InkController({List<InkStroke> strokes = const [], this.onSave, DateTime Function()? now, String Function()? idFactory})
      : _strokes = List.of(strokes),
        now = now ?? DateTime.now,
        newStrokeId = idFactory ?? newId;

  final void Function(List<InkStroke>)? onSave;
  final DateTime Function() now;
  final String Function() newStrokeId;
  List<InkStroke> _strokes;
  final List<({String? added, List<InkStroke> erased})> _undo = [];

  InkTool? tool;
  String color = 'blue';
  String width = 'medium';
  bool fingerDraws = true;

  /// Set when a stroke could not be added; the screen shows it once.
  String? message;

  List<InkStroke> get strokes => _strokes;
  bool get canUndo => _undo.isNotEmpty;

  void setStrokes(List<InkStroke> s) {
    _strokes = List.of(s);
    _undo.clear();
    notifyListeners();
  }

  void setTool(InkTool? t) {
    tool = t;
    notifyListeners();
  }

  void setColor(String c) {
    color = c;
    notifyListeners();
  }

  void setWidth(String w) {
    width = w;
    notifyListeners();
  }

  void setFingerDraws(bool v) {
    fingerDraws = v;
    notifyListeners();
  }

  void _changed() {
    onSave?.call(_strokes);
    notifyListeners();
  }

  void add(int page, List<Pt> points) {
    if (_strokes.length >= maxStrokes) {
      message = 'This book has a lot of writing already. Erase some to add more.';
      notifyListeners();
      return;
    }
    final s = InkStroke(
      id: newStrokeId(),
      page: page,
      color: color,
      width: width,
      points: simplify(points.length > 4000 ? points.sublist(0, 4000) : points),
      createdAt: now().toUtc().toIso8601String(),
    );
    _strokes = [..._strokes, s];
    _undo.add((added: s.id, erased: const []));
    _changed();
  }

  void erase(List<String> ids) {
    final gone = [for (final s in _strokes) if (ids.contains(s.id)) s];
    if (gone.isEmpty) return;
    _strokes = [for (final s in _strokes) if (!ids.contains(s.id)) s];
    _undo.add((added: null, erased: gone));
    _changed();
  }

  /// Returns false when there was nothing to undo.
  bool undo() {
    if (_undo.isEmpty) return false;
    final last = _undo.removeLast();
    _strokes = last.added != null ? [for (final s in _strokes) if (s.id != last.added) s] : [..._strokes, ...last.erased];
    _changed();
    return true;
  }
}

/// The writing on one page, drawn as lines over the page picture. With no tool selected it only shows
/// the writing and lets every touch through; with the pen or eraser it takes the touch, so the page
/// does not scroll while you write.
class InkLayer extends StatefulWidget {
  const InkLayer({super.key, required this.controller, required this.page});
  final InkController controller;
  final int page;
  @override
  State<InkLayer> createState() => _InkLayerState();
}

class _InkLayerState extends State<InkLayer> {
  int? _pointer;
  final List<Pt> _points = [];
  final Set<String> _erased = {};
  final _live = ValueNotifier<int>(0);

  InkController get c => widget.controller;

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  Pt _at(Offset local, Size size) => Pt((local.dx / size.width).clamp(0.0, 1.0), (local.dy / size.height).clamp(0.0, 1.0));

  void _touch(Pt p, Size size) {
    final hit = strokesNear(c.strokes, widget.page, p, 0.02, size.height / size.width);
    var fresh = false;
    for (final id in hit) {
      if (_erased.add(id)) fresh = true;
    }
    if (fresh) _live.value++;
  }

  void _down(PointerDownEvent e, Size size) {
    if (_pointer != null) return;
    if (e.kind == PointerDeviceKind.touch && !c.fingerDraws) return;
    _pointer = e.pointer;
    final p = _at(e.localPosition, size);
    if (c.tool == InkTool.pen) {
      _points
        ..clear()
        ..add(p);
      _live.value++;
    } else {
      _erased.clear();
      _touch(p, size);
    }
  }

  void _move(PointerMoveEvent e, Size size) {
    if (e.pointer != _pointer) return;
    final p = _at(e.localPosition, size);
    if (c.tool == InkTool.pen) {
      if (_points.isEmpty || m.sqrt(m.pow(p.x - _points.last.x, 2) + m.pow(p.y - _points.last.y, 2)) > 0.0008) {
        _points.add(p);
        _live.value++;
      }
    } else {
      _touch(p, size);
    }
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (c.tool == InkTool.pen && _points.isNotEmpty) {
      c.add(widget.page, List.of(_points));
    } else if (c.tool == InkTool.eraser && _erased.isNotEmpty) {
      c.erase(_erased.toList());
    }
    _points.clear();
    _erased.clear();
    _live.value++;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final size = Size(box.maxWidth, box.maxHeight);
      return ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final paint = ValueListenableBuilder<int>(
            valueListenable: _live,
            builder: (_, __, ___) => CustomPaint(
              size: size,
              painter: _InkPainter(
                [for (final s in c.strokes) if (s.page == widget.page && !_erased.contains(s.id)) s],
                c.tool == InkTool.pen && _points.isNotEmpty ? List.of(_points) : const [],
                c.color,
                c.width,
              ),
            ),
          );
          if (c.tool == null) return IgnorePointer(child: paint);
          return RawGestureDetector(
            gestures: {
              EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                () => EagerGestureRecognizer(supportedDevices: c.fingerDraws ? null : {PointerDeviceKind.stylus, PointerDeviceKind.invertedStylus, PointerDeviceKind.mouse, PointerDeviceKind.trackpad}),
                (r) {},
              ),
            },
            child: Listener(
              key: const Key('ink-surface'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => _down(e, size),
              onPointerMove: (e) => _move(e, size),
              onPointerUp: _up,
              onPointerCancel: _up,
              child: paint,
            ),
          );
        },
      );
    });
  }
}

ui.Path strokeToPath(List<Pt> points, double w, double h) {
  final path = ui.Path();
  if (points.isEmpty) return path;
  Offset px(double x, double y) => Offset(x * w, y * h);
  path.moveTo(points[0].x * w, points[0].y * h);
  if (points.length == 1) {
    path.lineTo(points[0].x * w + 0.1, points[0].y * h);
    return path;
  }
  if (points.length == 2) {
    path.lineTo(points[1].x * w, points[1].y * h);
    return path;
  }
  for (var i = 1; i < points.length - 1; i++) {
    final a = points[i], b = points[i + 1];
    final mid = px((a.x + b.x) / 2, (a.y + b.y) / 2);
    path.quadraticBezierTo(a.x * w, a.y * h, mid.dx, mid.dy);
  }
  path.lineTo(points.last.x * w, points.last.y * h);
  return path;
}

class _InkPainter extends CustomPainter {
  _InkPainter(this.strokes, this.live, this.color, this.width);
  final List<InkStroke> strokes;
  final List<Pt> live;
  final String color, width;

  Paint _paint(String color, String width, double pageW) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = Color(penArgb[color]!)
    ..strokeWidth = m.max(1.0, penWidths[width]! * pageW);

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      canvas.drawPath(strokeToPath(s.points, size.width, size.height), _paint(s.color, s.width, size.width));
    }
    if (live.isNotEmpty) canvas.drawPath(strokeToPath(live, size.width, size.height), _paint(color, width, size.width));
  }

  @override
  bool shouldRepaint(covariant _InkPainter old) => true;
}

/// Pen, eraser, colours, thickness, undo and the finger switch.
class InkToolbar extends StatelessWidget {
  const InkToolbar({super.key, required this.controller, required this.onUndoEmpty});
  final InkController controller;
  final VoidCallback onUndoEmpty;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller;
        return Material(
          elevation: 3,
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.center, children: [
              ChoiceChip(key: const Key('ink-tool-pen'), label: const Text('Pen'), selected: c.tool == InkTool.pen, onSelected: (_) => c.setTool(InkTool.pen)),
              ChoiceChip(key: const Key('ink-tool-eraser'), label: const Text('Eraser'), selected: c.tool == InkTool.eraser, onSelected: (_) => c.setTool(InkTool.eraser)),
              if (c.tool == InkTool.pen) ...[
                for (final col in penColors)
                  Semantics(
                    button: true,
                    selected: c.color == col,
                    label: 'Pen colour: $col',
                    child: InkResponse(
                      key: Key('ink-color-$col'),
                      onTap: () => c.setColor(col),
                      child: Container(
                        width: 28,
                        height: 28,
                        margin: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(penArgb[col]!),
                          border: Border.all(width: 3, color: c.color == col ? Theme.of(context).colorScheme.onSurface : Colors.transparent),
                        ),
                      ),
                    ),
                  ),
                for (final w in penWidths.keys)
                  ChoiceChip(key: Key('ink-width-$w'), label: Text(w[0].toUpperCase() + w.substring(1)), selected: c.width == w, onSelected: (_) => c.setWidth(w)),
              ],
              TextButton(
                key: const Key('ink-undo'),
                onPressed: () {
                  if (!c.undo()) onUndoEmpty();
                },
                child: const Text('Undo'),
              ),
              FilterChip(key: const Key('ink-finger'), label: const Text('Finger writes'), selected: c.fingerDraws, onSelected: c.setFingerDraws),
            ]),
          ),
        );
      },
    );
  }
}
