import 'package:material_ui/material_ui.dart';

import '../../data/attempts_repository.dart';
import '../../domain/grading.dart';

const _letters = ['A', 'B', 'C', 'D', 'E'];

/// Answer input for one question; the shape depends on the question type.
class ResponseInput extends StatefulWidget {
  const ResponseInput({super.key, required this.item, required this.onChanged});
  final SessionItem item;
  final void Function(Response? response) onChanged;
  @override
  State<ResponseInput> createState() => _ResponseInputState();
}

class _ResponseInputState extends State<ResponseInput> {
  late List<TextEditingController> _blanks;

  @override
  void initState() {
    super.initState();
    _blanks = _makeBlanks();
  }

  @override
  void didUpdateWidget(covariant ResponseInput old) {
    super.didUpdateWidget(old);
    if (old.item.row.id != widget.item.row.id) {
      for (final c in _blanks) {
        c.dispose();
      }
      _blanks = _makeBlanks();
    }
  }

  List<TextEditingController> _makeBlanks() {
    final spec = widget.item.answer;
    if (widget.item.qtype != QuestionType.fillBlank) return [];
    final given = widget.item.response?.blanks ?? const <String>[];
    return [
      for (var i = 0; i < spec.blanks!.length; i++) TextEditingController(text: i < given.length ? given[i] : '')
    ];
  }

  @override
  void dispose() {
    for (final c in _blanks) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final options = (item.answerJson['options'] as List?) ?? const [];
    switch (item.qtype) {
      case QuestionType.sba:
      case QuestionType.singleChoice:
        final picked = item.response?.choices ?? const <int>[];
        return Column(children: [
          for (var i = 0; i < options.length; i++)
            ListTile(
              key: ValueKey('option-$i'),
              leading: Icon(picked.contains(i) ? Icons.radio_button_checked : Icons.radio_button_unchecked),
              title: Text('${_letters[i]}.  ${(options[i] as Map)['text']}'),
              onTap: () => widget.onChanged(Response.choices([i])),
            ),
        ]);
      case QuestionType.multiSelect:
        final picked = {...?item.response?.choices};
        return Column(children: [
          for (var i = 0; i < options.length; i++)
            CheckboxListTile(
              key: ValueKey('option-$i'),
              value: picked.contains(i),
              title: Text('${_letters[i]}.  ${(options[i] as Map)['text']}'),
              onChanged: (v) {
                final next = {...picked};
                if (v == true) {
                  next.add(i);
                } else {
                  next.remove(i);
                }
                widget.onChanged(next.isEmpty ? null : Response.choices(next.toList()..sort()));
              },
            ),
        ]);
      case QuestionType.trueFalse:
        final marks = List<bool?>.from(item.response?.marks ?? List<bool?>.filled(options.length, null));
        return Column(children: [
          for (var i = 0; i < options.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Expanded(child: Text('${_letters[i]}.  ${(options[i] as Map)['text']}')),
                ChoiceChip(
                  key: ValueKey('true-$i'),
                  label: const Text('True'),
                  selected: marks[i] == true,
                  onSelected: (_) => _setMark(marks, i, marks[i] == true ? null : true),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  key: ValueKey('false-$i'),
                  label: const Text('False'),
                  selected: marks[i] == false,
                  onSelected: (_) => _setMark(marks, i, marks[i] == false ? null : false),
                ),
              ]),
            ),
        ]);
      case QuestionType.fillBlank:
        return Column(children: [
          for (var i = 0; i < _blanks.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: TextField(
                key: ValueKey('blank-$i'),
                controller: _blanks[i],
                decoration: InputDecoration(labelText: 'Blank ${i + 1}', border: const OutlineInputBorder()),
                onChanged: (_) {
                  final values = [for (final c in _blanks) c.text];
                  widget.onChanged(values.every((v) => v.trim().isEmpty) ? null : Response.blanks(values));
                },
              ),
            ),
        ]);
    }
  }

  void _setMark(List<bool?> marks, int i, bool? v) {
    marks[i] = v;
    widget.onChanged(marks.every((m) => m == null) ? null : Response.marks(marks));
  }
}
