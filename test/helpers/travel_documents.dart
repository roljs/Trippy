import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:trippy/mcp/firestore_rest_client.dart';
import 'package:trippy/mcp/group_store.dart';
import 'package:trippy/mcp/travel_document_endpoint.dart';
import 'package:trippy/mcp/travel_document_store.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/documents/document_vault.dart';
import 'package:trippy/services/documents/travel_document_data.dart';
import 'package:trippy/services/documents/travel_document_server.dart';

import 'memory_firestore.dart';

/// The server as the app sees it, with the server's own code behind it and
/// its database in memory
class TestDocumentServer extends TravelDocumentServer {
  final MemoryFirestore db;
  final String user;
  final DateTime Function() now;

  /// Every request, such as `POST use`
  final asked = <String>[];
  bool isOffline = false;
  final _changes = StreamController<void>.broadcast(sync: true);

  TestDocumentServer(this.db, this.user, {DateTime Function()? now})
      : now = now ?? DateTime.now,
        super('http://test', idToken: (() async => 'token'));

  TravelDocumentStore as(String user) =>
      TravelDocumentStore(GroupStore(db, userId: user, now: now));

  void changed() => _changes.add(null);

  @override
  Future<Uint8List> ask(String method, String path,
      {Object? json, Uint8List? bytes, String? fileName}) async {
    final uri = Uri.parse(path);
    asked.add('$method ${json is Map ? json['action'] : uri.pathSegments.skip(2).join()}');
    if (isOffline) throw DocumentsUnavailable();
    final store = as(user);
    Uint8List text(Object? value) =>
        Uint8List.fromList(utf8.encode(jsonEncode(value)));
    try {
      switch ((method, uri.pathSegments.skip(1).toList())) {
        case ('POST', []):
          // As it would arrive
          final sent = jsonDecode(jsonEncode(json)) as Map<String, dynamic>;
          return text(await TravelDocumentEndpoint.act(store, sent));
        case ('PUT', [final id, 'file']):
          final saved = await store.setFile(id, bytes!,
              name: fileName, inTrips: uri.queryParameters['inTrips'] == 'true');
          return text({'document': saved.toMap()});
        case ('GET', [final id]):
          final found = await store.secrets(id);
          return text({
            'number': found.number,
            'birthDate': TravelDocument.dateText(found.birthDate),
          });
        case ('GET', [final id, 'file']):
          return (await store.file(id)).bytes;
        default:
          throw StateError('$method $path');
      }
    } on DocumentNotFound {
      throw const DocumentGone();
    } on StoreUnavailable {
      throw DocumentsUnavailable();
    } on ToolProblem catch (e) {
      throw DocumentProblem(e.text);
    } finally {
      changed();
    }
  }
}

/// What the app reads by itself, from the same database
class TestDocumentData implements TravelDocumentData {
  final TestDocumentServer server;
  TestDocumentData(this.server);

  /// Everything that was asked for, to see that no more is than allowed
  final asked = <String>[];

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    await for (final _ in server._changes.stream) {
      yield read();
    }
  }

  List<Map<String, dynamic>> _in(String collection) => [
        for (final MapEntry(:key, :value) in server.db.docs.entries)
          if (key.startsWith('$collection/') &&
              !key.substring(collection.length + 1).contains('/'))
            {...value.data, '_id': key.split('/').last},
      ];

  @override
  Stream<List<TravelDocument>> watchPassports(String userId) => _watch(() =>
      [for (final d in _in('users/$userId/passports')) TravelDocument.fromMap(d)]);

  @override
  Stream<List<TravelDocument>> watchTrip(String tripId, {String? travelerId}) {
    asked.add('$tripId ${travelerId ?? 'all'}');
    return _watch(() => [
          for (final d in _in('trips/$tripId/travel_documents'))
            if (travelerId == null || d['travelerId'] == travelerId)
              TravelDocument.fromMap(d),
        ]);
  }

  static String _rules(String? tripId, String? groupId) => tripId != null
      ? 'trips/$tripId/entry_rules'
      : 'trip_groups/$groupId/entry_rules';

  @override
  Stream<Map<String, EntryRule>> watchRules(
          {String? tripId, String? groupId}) =>
      _watch(() => {
            for (final d in _in(_rules(tripId, groupId)))
              '${d['_id']}': EntryRule.fromMap('${d['_id']}', d),
          });

  @override
  Future<void> saveRule(EntryRule rule,
      {String? tripId, String? groupId}) async {
    final path = '${_rules(tripId, groupId)}/${rule.country}';
    rule.isEmpty ? server.db.docs.remove(path) : server.db.put(path, rule.toMap());
    server.changed();
  }

  @override
  Future<List<TravelDocument>?> current(String tripId,
      {String? travelerId}) async {
    if (server.isOffline) throw Exception('offline');
    return watchTrip(tripId, travelerId: travelerId).first;
  }
}

/// A phone's encrypted copies, without the encryption
class MemoryVault implements DocumentVault {
  final kept = <String, ({DateTime changed, Uint8List bytes})>{};

  @override
  bool get canSave => true;

  @override
  Future<Map<String, Map<String, DateTime>>> saved() async {
    final found = <String, Map<String, DateTime>>{};
    for (final MapEntry(:key, :value) in kept.entries) {
      final [trip, id] = key.split('/');
      (found[trip] ??= {})[id] = value.changed;
    }
    return found;
  }

  @override
  Future<void> save(TravelDocument d, SavedDocument content) async =>
      kept['${d.tripId}/${d.id}'] =
          (changed: d.updatedAt, bytes: DocumentVault.encode(d, content));

  @override
  Future<SavedDocument?> read(String tripId, String id) async {
    final found = kept['$tripId/$id'];
    return found == null ? null : DocumentVault.decode(found.bytes);
  }

  @override
  Future<void> remove(String tripId, [String? id]) async => kept.removeWhere(
      (key, _) => id == null ? key.startsWith('$tripId/') : key == '$tripId/$id');

  @override
  Future<void> clear() async => kept.clear();
}
