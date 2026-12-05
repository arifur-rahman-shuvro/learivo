import 'dart:convert';

import 'package:drift/drift.dart';

import '../core/ids.dart';
import 'db/app_database.dart';

const nodeKinds = ['subject', 'chapter', 'topic', 'subtopic'];

/// Subjects (a tree up to four levels), tags and collections, and how questions link to them.
/// Every change is written locally and queued in one transaction. Last change wins.
class StructureRepository {
  StructureRepository(this.db, {DateTime Function()? now, String Function()? idFactory})
      : _now = now ?? DateTime.now,
        _newId = idFactory ?? newId;
  final AppDatabase db;
  final DateTime Function() _now;
  final String Function() _newId;

  /// Replaces whatever is waiting for this item, so only the newest change is sent.
  Future<void> _queue(String entity, String id, String op, Map<String, dynamic> payload) async {
    await (db.delete(db.outbox)..where((t) => t.entity.equals(entity) & t.entityId.equals(id))).go();
    await db.into(db.outbox).insert(OutboxCompanion.insert(
          entity: entity,
          entityId: id,
          op: op,
          payload: jsonEncode(payload),
          createdAt: _now().toUtc(),
        ));
  }

  static String? _checkName(String name, int max, String what) {
    final n = name.trim();
    if (n.isEmpty) return 'Enter a name for the $what.';
    if (n.length > max) return 'The name is too long ($max characters at most).';
    return null;
  }

  // ---------- subjects ----------

  Future<List<TaxonomyNode>> nodes() => (db.select(db.taxonomyNodes)
        ..orderBy([(t) => OrderingTerm.asc(t.position), (t) => OrderingTerm.asc(t.name)]))
      .get();

  /// The node and everything below it.
  Future<List<String>> subtreeIds(String nodeId) async {
    final all = await nodes();
    final out = <String>[];
    void walk(String id) {
      out.add(id);
      for (final n in all.where((n) => n.parentId == id)) {
        walk(n.id);
      }
    }

    walk(nodeId);
    return out;
  }

  Future<String> addNode(String? parentId, String name) async {
    final problem = _checkName(name, 120, 'subject');
    if (problem != null) throw ArgumentError(problem);
    final clean = name.trim();
    late String id;
    await db.transaction(() async {
      final all = await nodes();
      var depth = 0;
      if (parentId != null) {
        final parent = all.where((n) => n.id == parentId).firstOrNull;
        if (parent == null) throw ArgumentError('That parent no longer exists.');
        depth = nodeKinds.indexOf(parent.kind) + 1;
      }
      if (depth > 3) throw ArgumentError('A subtopic cannot have children.');
      final siblings = all.where((n) => n.parentId == parentId).toList();
      if (siblings.any((n) => n.name.toLowerCase() == clean.toLowerCase())) {
        throw ArgumentError('"$clean" already exists here.');
      }
      id = _newId();
      final position = siblings.isEmpty ? 0 : siblings.map((n) => n.position).reduce((a, b) => a > b ? a : b) + 1;
      await db.into(db.taxonomyNodes).insert(TaxonomyNodesCompanion.insert(
            id: id,
            kind: nodeKinds[depth],
            name: clean,
            parentId: Value(parentId),
            position: Value(position),
          ));
      await _queue('node', id, 'node_save',
          {'id': id, 'parent_id': parentId, 'kind': nodeKinds[depth], 'name': clean, 'position': position});
    });
    return id;
  }

  Future<void> renameNode(String id, String name) async {
    final problem = _checkName(name, 120, 'subject');
    if (problem != null) throw ArgumentError(problem);
    final clean = name.trim();
    await db.transaction(() async {
      final node = await (db.select(db.taxonomyNodes)..where((t) => t.id.equals(id))).getSingleOrNull();
      if (node == null) return;
      final clash = await (db.select(db.taxonomyNodes)
            ..where((t) => t.id.equals(id).not() & t.name.lower().equals(clean.toLowerCase())))
          .get();
      if (clash.any((n) => n.parentId == node.parentId)) throw ArgumentError('"$clean" already exists here.');
      await (db.update(db.taxonomyNodes)..where((t) => t.id.equals(id))).write(TaxonomyNodesCompanion(name: Value(clean)));
      await _queue('node', id, 'node_save',
          {'id': id, 'parent_id': node.parentId, 'kind': node.kind, 'name': clean, 'position': node.position});
    });
  }

  /// Removes the subject and everything below it. Questions stay and become unclassified.
  Future<void> deleteNode(String id) async {
    await db.transaction(() async {
      final ids = await subtreeIds(id);
      await (db.update(db.questions)..where((t) => t.taxonomyNodeId.isIn(ids)))
          .write(const QuestionsCompanion(taxonomyNodeId: Value(null)));
      await (db.delete(db.taxonomyNodes)..where((t) => t.id.isIn(ids))).go();
      await (db.delete(db.outbox)..where((t) => t.entity.equals('node') & t.entityId.isIn(ids))).go();
      await _queue('node', id, 'node_delete', {'id': id});
    });
  }

  /// Puts a question under a subject (or none). Last change wins.
  Future<void> setQuestionNode(String questionId, String? nodeId) async {
    await db.transaction(() async {
      await (db.update(db.questions)..where((t) => t.id.equals(questionId)))
          .write(QuestionsCompanion(taxonomyNodeId: Value(nodeId)));
      await _queue('qnode', questionId, 'classify', {'question_id': questionId, 'taxonomy_node_id': nodeId});
    });
  }

  /// Finds (ignoring capitals) or creates the chain subject > chapter > ... and returns the last id.
  Future<String?> ensurePath(List<String> path) async {
    String? parent;
    late String id;
    var any = false;
    for (final name in path.take(4)) {
      final all = await nodes();
      final found = all.where((n) => n.parentId == parent && n.name.toLowerCase() == name.trim().toLowerCase()).firstOrNull;
      id = found?.id ?? await addNode(parent, name);
      parent = id;
      any = true;
    }
    return any ? id : null;
  }

  /// Finds (ignoring capitals) or creates a tag.
  Future<String> ensureTag(String name) async {
    final found = (await db.select(db.tags).get()).where((t) => t.name.toLowerCase() == name.trim().toLowerCase()).firstOrNull;
    return found?.id ?? await addTag(name);
  }

  // ---------- tags ----------

  Future<List<({Tag tag, int count})>> tags() async {
    final all = await (db.select(db.tags)..orderBy([(t) => OrderingTerm.asc(t.name)])).get();
    final links = await db.select(db.questionTags).get();
    return [for (final t in all) (tag: t, count: links.where((l) => l.tagId == t.id).length)];
  }

  Future<String> addTag(String name) async {
    final problem = _checkName(name, 40, 'tag');
    if (problem != null) throw ArgumentError(problem);
    final clean = name.trim();
    late String id;
    await db.transaction(() async {
      if ((await db.select(db.tags).get()).any((t) => t.name.toLowerCase() == clean.toLowerCase())) {
        throw ArgumentError('The tag "$clean" already exists.');
      }
      id = _newId();
      await db.into(db.tags).insert(TagsCompanion.insert(id: id, name: clean));
      await _queue('tag', id, 'tag_save', {'id': id, 'name': clean});
    });
    return id;
  }

  Future<void> renameTag(String id, String name) async {
    final problem = _checkName(name, 40, 'tag');
    if (problem != null) throw ArgumentError(problem);
    final clean = name.trim();
    await db.transaction(() async {
      final others = await (db.select(db.tags)..where((t) => t.id.equals(id).not())).get();
      if (others.any((t) => t.name.toLowerCase() == clean.toLowerCase())) {
        throw ArgumentError('The tag "$clean" already exists.');
      }
      await (db.update(db.tags)..where((t) => t.id.equals(id))).write(TagsCompanion(name: Value(clean)));
      await _queue('tag', id, 'tag_save', {'id': id, 'name': clean});
    });
  }

  Future<void> deleteTag(String id) async {
    await db.transaction(() async {
      final links = await (db.select(db.questionTags)..where((t) => t.tagId.equals(id))).get();
      await (db.delete(db.questionTags)..where((t) => t.tagId.equals(id))).go();
      await (db.delete(db.outbox)
            ..where((t) => t.entity.equals('qtag') & t.entityId.isIn([for (final l in links) '${l.questionId}:$id'])))
          .go();
      await (db.delete(db.tags)..where((t) => t.id.equals(id))).go();
      await _queue('tag', id, 'tag_delete', {'id': id});
    });
  }

  Future<Set<String>> tagIdsFor(String questionId) async => {
        for (final l in await (db.select(db.questionTags)..where((t) => t.questionId.equals(questionId))).get()) l.tagId
      };

  Future<void> setQuestionTag(String questionId, String tagId, bool on) async {
    await db.transaction(() async {
      if (on) {
        await db.into(db.questionTags).insertOnConflictUpdate(QuestionTagsCompanion.insert(questionId: questionId, tagId: tagId));
      } else {
        await (db.delete(db.questionTags)..where((t) => t.questionId.equals(questionId) & t.tagId.equals(tagId))).go();
      }
      await _queue('qtag', '$questionId:$tagId', 'qtag_set', {'question_id': questionId, 'tag_id': tagId, 'on': on});
    });
  }

  // ---------- collections ----------

  Future<List<({Collection collection, int count})>> collections() async {
    final all = await (db.select(db.collections)
          ..orderBy([(t) => OrderingTerm.asc(t.position), (t) => OrderingTerm.asc(t.name)]))
        .get();
    final links = await db.select(db.collectionQuestions).get();
    return [for (final c in all) (collection: c, count: links.where((l) => l.collectionId == c.id).length)];
  }

  Future<String> addCollection(String name) async {
    final problem = _checkName(name, 80, 'collection');
    if (problem != null) throw ArgumentError(problem);
    final clean = name.trim();
    late String id;
    await db.transaction(() async {
      final all = await db.select(db.collections).get();
      if (all.any((c) => c.name.toLowerCase() == clean.toLowerCase())) {
        throw ArgumentError('The collection "$clean" already exists.');
      }
      id = _newId();
      final position = all.isEmpty ? 0 : all.map((c) => c.position).reduce((a, b) => a > b ? a : b) + 1;
      await db.into(db.collections).insert(CollectionsCompanion.insert(id: id, name: clean, position: Value(position)));
      await _queue('collection', id, 'coll_save', {'id': id, 'name': clean, 'position': position});
    });
    return id;
  }

  Future<void> renameCollection(String id, String name) async {
    final problem = _checkName(name, 80, 'collection');
    if (problem != null) throw ArgumentError(problem);
    final clean = name.trim();
    await db.transaction(() async {
      final all = await db.select(db.collections).get();
      if (all.any((c) => c.id != id && c.name.toLowerCase() == clean.toLowerCase())) {
        throw ArgumentError('The collection "$clean" already exists.');
      }
      final cur = all.where((c) => c.id == id).firstOrNull;
      if (cur == null) return;
      await (db.update(db.collections)..where((t) => t.id.equals(id))).write(CollectionsCompanion(name: Value(clean)));
      await _queue('collection', id, 'coll_save', {'id': id, 'name': clean, 'position': cur.position});
    });
  }

  Future<void> deleteCollection(String id) async {
    await db.transaction(() async {
      final links = await (db.select(db.collectionQuestions)..where((t) => t.collectionId.equals(id))).get();
      await (db.delete(db.collectionQuestions)..where((t) => t.collectionId.equals(id))).go();
      await (db.delete(db.outbox)
            ..where((t) => t.entity.equals('qcoll') & t.entityId.isIn([for (final l in links) '$id:${l.questionId}'])))
          .go();
      await (db.delete(db.collections)..where((t) => t.id.equals(id))).go();
      await _queue('collection', id, 'coll_delete', {'id': id});
    });
  }

  Future<Set<String>> collectionIdsFor(String questionId) async => {
        for (final l in await (db.select(db.collectionQuestions)..where((t) => t.questionId.equals(questionId))).get())
          l.collectionId
      };

  Future<void> setQuestionCollection(String questionId, String collectionId, bool on) async {
    await db.transaction(() async {
      var position = 0;
      if (on) {
        position = (await (db.select(db.collectionQuestions)..where((t) => t.collectionId.equals(collectionId))).get()).length;
        await db.into(db.collectionQuestions).insertOnConflictUpdate(CollectionQuestionsCompanion.insert(
            collectionId: collectionId, questionId: questionId, position: Value(position)));
      } else {
        await (db.delete(db.collectionQuestions)
              ..where((t) => t.collectionId.equals(collectionId) & t.questionId.equals(questionId)))
            .go();
      }
      await _queue('qcoll', '$collectionId:$questionId', 'qcoll_set',
          {'collection_id': collectionId, 'question_id': questionId, 'on': on, 'position': position});
    });
  }
}
