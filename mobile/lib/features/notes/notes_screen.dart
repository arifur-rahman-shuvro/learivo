import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../data/workspace_repository.dart';
import '../../sync/sync_controller.dart';

/// All notes: free notes and notes attached to a question.
class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key});
  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  List<Note> _notes = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await ref.read(workspaceRepositoryProvider).notes();
    if (!mounted) return;
    setState(() {
      _notes = list;
      _loading = false;
    });
  }

  Future<void> _edit([Note? n]) async {
    await Navigator.of(context, rootNavigator: true)
        .push<void>(MaterialPageRoute(builder: (_) => NoteEditorScreen(noteId: n?.id)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncControllerProvider.select((s) => s.generation), (_, _) => _load());
    return Scaffold(
      appBar: AppBar(title: const Text('Notes')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _edit,
        icon: const Icon(Icons.add),
        label: const Text('New note'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _notes.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No notes yet. Tap New note, or add a note to a question from Study.'),
                  ),
                )
              : ListView.builder(
                  itemCount: _notes.length,
                  itemBuilder: (_, i) {
                    final n = _notes[i];
                    final title = (n.title ?? '').isEmpty ? n.body : n.title!;
                    return ListTile(
                      leading: Icon(n.questionId == null ? Icons.sticky_note_2_outlined : Icons.help_outline),
                      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(n.body, maxLines: 2, overflow: TextOverflow.ellipsis),
                      onTap: () => _edit(n),
                    );
                  },
                ),
    );
  }
}

/// Writes one note. Give [questionId] to write the note for that question.
class NoteEditorScreen extends ConsumerStatefulWidget {
  const NoteEditorScreen({super.key, this.noteId, this.questionId});
  final String? noteId;
  final String? questionId;
  @override
  ConsumerState<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends ConsumerState<NoteEditorScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  String? _noteId;
  String? _questionId;
  String? _error;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _noteId = widget.noteId;
    _questionId = widget.questionId;
    _init();
  }

  Future<void> _init() async {
    final repo = ref.read(workspaceRepositoryProvider);
    Note? n;
    if (widget.noteId != null) {
      n = (await repo.notes()).where((x) => x.id == widget.noteId).firstOrNull;
    } else if (widget.questionId != null) {
      n = await repo.noteForQuestion(widget.questionId!);
    }
    if (n != null) {
      _noteId = n.id;
      _questionId = n.questionId;
      _title.text = n.title ?? '';
      _body.text = n.body;
    }
    if (mounted) setState(() => _ready = true);
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final problem = WorkspaceRepository.validateNote(_title.text, _body.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    await ref
        .read(workspaceRepositoryProvider)
        .saveNote(id: _noteId, questionId: _questionId, title: _title.text, body: _body.text);
    ref.read(syncControllerProvider.notifier).kick();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this note?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || _noteId == null) return;
    await ref.read(workspaceRepositoryProvider).deleteNote(_noteId!);
    ref.read(syncControllerProvider.notifier).kick();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_noteId == null ? 'New note' : 'Note'),
        actions: [
          if (_ready && _noteId != null && (_body.text.isNotEmpty))
            IconButton(tooltip: 'Delete note', onPressed: _delete, icon: const Icon(Icons.delete_outline)),
          TextButton(onPressed: _ready ? _save : null, child: const Text('Save')),
        ],
      ),
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              TextField(
                controller: _title,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Title (optional)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _body,
                minLines: 8,
                maxLines: 20,
                maxLength: 10000,
                decoration: InputDecoration(labelText: 'Note', border: const OutlineInputBorder(), errorText: _error),
              ),
            ]),
    );
  }
}
