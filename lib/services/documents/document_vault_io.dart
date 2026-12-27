import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../../models/models.dart';
import 'document_vault.dart';

DocumentVault createVault() => Platform.isAndroid || Platform.isIOS
    ? EncryptedVault()
    : const NoVault();

/// One file for each document: AES-256 with a key in the Android Keystore or
/// the iOS Keychain. The names of the files hold only IDs and a time.
///
/// Android leaves all files of the app out of backups, by the manifest. On iOS
/// they are where backups never look; the system may remove them there when
/// space is short, and saving the trip again brings them back.
class EncryptedVault implements DocumentVault {
  static const _keyName = 'travel_documents_key';

  final Future<Directory> Function() _folder;
  final FlutterSecureStorage _keys;

  EncryptedVault({Future<Directory> Function()? folder, FlutterSecureStorage? keys})
      : _folder = folder ?? _defaultFolder,
        _keys = keys ??
            const FlutterSecureStorage(
              iOptions: IOSOptions(
                  accessibility: KeychainAccessibility.unlocked_this_device),
            );

  static Future<Directory> _defaultFolder() async {
    final base = Platform.isIOS
        ? await getApplicationCacheDirectory()
        : await getApplicationSupportDirectory();
    return Directory('${base.path}/travel_documents');
  }

  @override
  bool get canSave => true;

  /// Files are named `trip~id~time`
  Future<List<({File file, String tripId, String id, DateTime changed})>>
      _files() async {
    final folder = await _folder();
    if (!await folder.exists()) return const [];
    return [
      await for (final entry in folder.list())
        if (entry is File)
          if (entry.uri.pathSegments.last.split('~')
              case [final trip, final id, final time])
            (
              file: entry,
              tripId: trip,
              id: id,
              changed: DateTime.fromMillisecondsSinceEpoch(int.parse(time)),
            ),
    ];
  }

  @override
  Future<Map<String, Map<String, DateTime>>> saved() async {
    final found = <String, Map<String, DateTime>>{};
    for (final f in await _files()) {
      (found[f.tripId] ??= {})[f.id] = f.changed;
    }
    return found;
  }

  Future<List<int>?> _key({bool create = false}) async {
    final kept = await _keys.read(key: _keyName);
    if (kept != null) return base64.decode(kept);
    if (!create) return null;
    final key =
        await (await AesGcm.with256bits().newSecretKey()).extractBytes();
    await _keys.write(key: _keyName, value: base64.encode(key));
    return key;
  }

  @override
  Future<void> save(TravelDocument document, SavedDocument content) async {
    final tripId = document.tripId!;
    final key = (await _key(create: true))!;
    final plain = DocumentVault.encode(document, content);
    // Its place is part of it, so that files cannot be swapped
    final about = utf8.encode('$tripId~${document.id}');
    final sealed = await Isolate.run(() async {
      final box = await AesGcm.with256bits()
          .encrypt(plain, secretKey: SecretKey(key), aad: about);
      return box.concatenation();
    });
    final folder = await _folder();
    await folder.create(recursive: true);
    final name = '$tripId~${document.id}~'
        '${document.updatedAt.millisecondsSinceEpoch}';
    // Never half a document, if the app is closed while writing
    final draft = File('${folder.path}/draft_$name');
    await draft.writeAsBytes(sealed, flush: true);
    await remove(tripId, document.id);
    await draft.rename('${folder.path}/$name');
  }

  @override
  Future<SavedDocument?> read(String tripId, String id) async {
    final found = (await _files())
        .where((f) => f.tripId == tripId && f.id == id)
        .firstOrNull;
    final key = found == null ? null : await _key();
    if (found == null || key == null) return null;
    final sealed = await found.file.readAsBytes();
    final about = utf8.encode('$tripId~$id');
    try {
      final plain = await Isolate.run(() async => Uint8List.fromList(
          await AesGcm.with256bits().decrypt(
              SecretBox.fromConcatenation(sealed,
                  nonceLength: 12, macLength: 16),
              secretKey: SecretKey(key),
              aad: about)));
      return DocumentVault.decode(plain);
    } catch (e) {
      debugPrint('A saved document cannot be read: ${e.runtimeType}');
      await found.file.delete();
      return null;
    }
  }

  @override
  Future<void> remove(String tripId, [String? id]) async {
    for (final f in await _files()) {
      if (f.tripId == tripId && (id == null || f.id == id)) {
        await f.file.delete();
      }
    }
  }

  @override
  Future<void> clear() async {
    // Without the key, whatever is left of the files cannot be read
    await _keys.delete(key: _keyName);
    final folder = await _folder();
    if (await folder.exists()) await folder.delete(recursive: true);
  }
}
