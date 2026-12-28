import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../models/models.dart';
import 'document_vault_stub.dart'
    if (dart.library.io) 'document_vault_io.dart' as platform;

/// A travel document kept on this phone
typedef SavedDocument = ({PassportSecrets secrets, Uint8List? file});

/// Travel documents of saved trips, encrypted on phones so that they open
/// without a connection. Never in a browser, where others may use it next.
abstract class DocumentVault {
  static DocumentVault create() =>
      kIsWeb ? const NoVault() : platform.createVault();

  bool get canSave;

  /// The IDs of the documents by the trip they were saved for, with when each
  /// was changed last
  Future<Map<String, Map<String, DateTime>>> saved();

  Future<void> save(TravelDocument document, SavedDocument content);

  /// Null if it is not here
  Future<SavedDocument?> read(String tripId, String id);
  Future<void> remove(String tripId, [String? id]);

  /// Everything, and the key
  Future<void> clear();

  static Uint8List encode(TravelDocument d, SavedDocument content) {
    final head = utf8.encode(jsonEncode({
      'number': ?content.secrets.number,
      'birthDate': ?TravelDocument.dateText(content.secrets.birthDate),
      'hasFile': content.file != null,
    }));
    return Uint8List.fromList([
      head.length >> 8, head.length & 255, ...head, ...?content.file, //
    ]);
  }

  static SavedDocument decode(Uint8List bytes) {
    final start = 2 + (bytes[0] << 8 | bytes[1]);
    final head = jsonDecode(utf8.decode(bytes.sublist(2, start))) as Map;
    return (
      secrets: (
        number: head['number'] as String?,
        birthDate: DateTime.tryParse('${head['birthDate']}'),
      ),
      file: head['hasFile'] == true ? bytes.sublist(start) : null,
    );
  }
}

class NoVault implements DocumentVault {
  const NoVault();

  @override
  bool get canSave => false;
  @override
  Future<Map<String, Map<String, DateTime>>> saved() async => const {};
  @override
  Future<void> save(TravelDocument document, SavedDocument content) async {}
  @override
  Future<SavedDocument?> read(String tripId, String id) async => null;
  @override
  Future<void> remove(String tripId, [String? id]) async {}
  @override
  Future<void> clear() async {}
}
