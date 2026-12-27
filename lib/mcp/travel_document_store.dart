import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../core/utils/countries.dart';
import '../models/models.dart';
import 'attachment_files.dart';
import 'firestore_rest_client.dart';
import 'group_store.dart';
import 'picture_data.dart';

/// Nothing there, or nothing for this user: the answer is the same
class DocumentNotFound extends ToolProblem {
  const DocumentNotFound() : super('This document was not found.');
}

/// What a request wants to know or keep about a passport or document. A field
/// that is missing stays as it is, and one that is null is removed.
typedef DocumentFields = Map<String, Object?>;

typedef _Kept = ({
  TravelDocument value,
  String path,
  String version,
  Map<String, dynamic> secret,
  String secretVersion,
  Trip? trip,
});

/// Passports of accounts, and passports, visas and other documents of trips.
///
/// Only this server writes them and gives out numbers, birth dates and files.
/// The database lets it do everything, so each method checks what the user may
/// do, on data it just read. The app and assistants both come through here;
/// what assistants are told is decided in `document_tools.dart`.
class TravelDocumentStore {
  final GroupStore store;

  /// A guest has no account that could keep a passport
  final bool isGuest;
  final bool isAssistant;

  TravelDocumentStore(this.store, {this.isGuest = false, this.isAssistant = false});

  static const maxPassports = 50;
  static const maxPerTrip = 200;
  static const keptAfterTrip = Duration(days: 30);

  FirestoreRestClient get _db => store.db;
  String get _me => store.userId;

  static String _secretPath(String id) => 'travel_document_secrets/$id';
  static String _accountPath(String userId, [String id = '']) =>
      'users/$userId/passports${id.isEmpty ? '' : '/$id'}';
  static String _tripPath(String tripId, [String id = '']) =>
      'trips/$tripId/travel_documents${id.isEmpty ? '' : '/$id'}';

  static String _random() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  /// Who did what with which document, and never what is in it
  void _log(String action, String id, {String? tripId}) =>
      stderr.writeln(jsonEncode({
        'event': 'travel_document',
        'action': action,
        'document': id,
        'trip': ?tripId,
        'user': _me,
        'assistant': isAssistant,
        'time': store.now().toUtc().toIso8601String(),
      }));

  // --- Who may do what ---

  /// Owner and Editors. Whoever is here as a coordinator must also still
  /// coordinate the group, as leaving it may not have reached the trip.
  Future<bool> mayManage(Trip trip) async {
    if (!trip.canUserEdit(_me)) return false;
    if (trip.ownerId == _me || !trip.coordinatorIds.contains(_me)) return true;
    final groupId = trip.groupId;
    if (groupId == null || groupId.isEmpty) return false;
    final group = (await store.group(groupId))?.value;
    return group != null && !group.isDissolved && group.isCoordinator(_me);
  }

  /// A traveler has their own documents, also as Viewer
  Future<bool> _mayOpen(Trip trip, String travelerId) async =>
      trip.travelerIdOf(_me) == travelerId || await mayManage(trip);

  Future<Trip> tripOf(String tripId) async {
    final trip = (await store.trip(tripId))?.value;
    if (trip == null || trip.getRole(_me) == null) {
      throw const ToolProblem('This trip was not found.');
    }
    return trip;
  }

  /// The traveler [travelerId] of [trip], or the only one
  DocumentTraveler travelerOf(Trip trip, String? travelerId) {
    final travelers = trip.documentTravelers;
    final id = travelerId ??
        (travelers.length == 1 ? travelers.single.id : null);
    final found = travelers.where((t) => t.id == id).firstOrNull;
    if (found != null) return found;
    final list = [for (final t in travelers) '${t.name} (${t.id})'].join(', ');
    throw ToolProblem(id == null
        ? 'Say whom it is for with "travelerId". The travelers are: $list.'
        : 'This traveler was not found. The travelers are: $list.');
  }

  Future<_Kept> _find(String id) async {
    if (!RegExp(r'^[\w\-]{1,100}$').hasMatch(id)) throw const DocumentNotFound();
    final secret = await _db.readDocument(_secretPath(id));
    final path = secret?.data['path'];
    if (path is! String) throw const DocumentNotFound();
    final doc = await _db.readDocument(path);
    if (doc == null) throw const DocumentNotFound();
    final value = TravelDocument.fromMap(doc.data);
    final tripId = value.tripId;
    return (
      value: value,
      path: path,
      version: doc.version,
      secret: secret!.data,
      secretVersion: secret.version,
      trip: tripId == null ? null : (await store.trip(tripId))?.value,
    );
  }

  /// The document, if the user may open it. With [toDelete], also if they put
  /// it there from their account and may do nothing else on the trip.
  Future<_Kept> _open(String id, {bool toDelete = false}) async {
    final found = await _find(id);
    final doc = found.value;
    final isAllowed = switch (found.trip) {
      final trip? => trip.getRole(_me) != null &&
              await _mayOpen(trip, doc.travelerId) ||
          toDelete && doc.sourceUserId == _me,
      null => doc.tripId == null && found.path == _accountPath(_me, doc.id),
    };
    if (!isAllowed) throw const DocumentNotFound();
    return found;
  }

  // --- Reading ---

  /// A document that the user may open, with its trip
  Future<({TravelDocument document, Trip? trip})> find(String id) async {
    final found = await _open(id);
    return (document: found.value, trip: found.trip);
  }

  Future<List<TravelDocument>> passports() async => isGuest
      ? const []
      : [
          for (final d in await _db.listDocuments(_accountPath(_me)))
            TravelDocument.fromMap(d.data),
        ];

  /// Those of [trip] that the user may open
  Future<List<TravelDocument>> ofTrip(Trip trip) async {
    final all = [
      for (final d in await _db.listDocuments(_tripPath(trip.id)))
        TravelDocument.fromMap(d.data),
    ];
    if (await mayManage(trip)) return all;
    final mine = trip.travelerIdOf(_me);
    return [
      for (final d in all)
        if (mine != null && d.travelerId == mine) d,
    ];
  }

  Future<PassportSecrets> secrets(String id) async {
    final found = await _open(id);
    _log('read', id, tripId: found.trip?.id);
    return (
      number: found.secret['number'] as String?,
      birthDate: DateTime.tryParse('${found.secret['birthDate']}'),
    );
  }

  Future<({Uint8List bytes, String type, String name})> file(String id) async {
    final found = await _open(id);
    final path = found.secret['file'];
    if (path is! String) throw const DocumentNotFound();
    _log('open', id, tripId: found.trip?.id);
    final bytes = await _db.readStoredFile(path);
    if (bytes == null) throw StoreUnavailable();
    return (
      bytes: bytes,
      type: found.value.fileType ?? 'application/octet-stream',
      name: found.value.fileName ?? 'document',
    );
  }

  // --- Checking what was sent ---

  static String? _country(DocumentFields fields, String key) {
    final value = fields[key];
    if (value == null || value == '') return null;
    final found = Country.byCode('$value') ?? Country.byName('$value');
    if (found != null) return found.code;
    final close = [for (final c in Country.similarTo('$value')) c.name];
    throw ToolProblem('"$key": this is not a country of the list.'
        '${close.isEmpty ? '' : ' Did you mean ${close.join(', ')}?'}');
  }

  /// Codes of the countries in [value]
  static List<String> countriesIn(Object? value) {
    if (value is! List || value.length > 60) {
      throw const ToolProblem('"countries" must be a list of countries.');
    }
    return {for (final c in value) _country({'countries': c}, 'countries')!}
        .toList();
  }

  static DateTime? _day(DocumentFields fields, String key) {
    final value = fields[key];
    if (value == null || value == '') return null;
    // Not every text that is a date: 2027-02-31 would become March 3
    final day = DateTime.tryParse('$value');
    if (day == null || TravelDocument.dateText(day) != '$value') {
      throw ToolProblem('"$key" must be a date as YYYY-MM-DD.');
    }
    return day;
  }

  /// Error texts say which field it is, never what was in it
  static String? _text(DocumentFields fields, String key, int most) {
    final value = fields[key];
    if (value == null) return null;
    if (value is! String || value.trim().length > most) {
      throw ToolProblem('"$key" must be a text of up to $most characters.');
    }
    return value.trim();
  }

  static const _details = {
    'fullName', 'nationality', 'issuingCountry', 'issuedOn', 'validUntil', //
  };

  /// The part of [fields] that is saved in the document
  static Map<String, Object?> _checked(DocumentFields fields) {
    final out = <String, Object?>{};
    void put(String key, Object? Function() read) {
      if (fields.containsKey(key)) out[key] = read();
    }

    put('title', () => _text(fields, 'title', 100) ?? '');
    put('personName', () => _text(fields, 'personName', 100) ?? '');
    put('fullName', () => _text(fields, 'fullName', 200) ?? '');
    put('nationality', () => _country(fields, 'nationality'));
    put('issuingCountry', () => _country(fields, 'issuingCountry'));
    put('issuedOn', () => TravelDocument.dateText(_day(fields, 'issuedOn')));
    put('validUntil', () => TravelDocument.dateText(_day(fields, 'validUntil')));
    put('countries', () => countriesIn(fields['countries'] ?? const []));
    put('isForWholeTrip', () => fields['isForWholeTrip'] == true);
    return out;
  }

  /// The part of [fields] that only the server knows
  static Map<String, Object?> _checkedSecrets(DocumentFields fields) => {
        if (fields.containsKey('number'))
          'number': switch (_text(fields, 'number', 50)) {
            '' => null,
            final number => number,
          },
        if (fields.containsKey('birthDate'))
          'birthDate': TravelDocument.dateText(_day(fields, 'birthDate')),
      };

  static void _checkDates(TravelDocument d) {
    final from = d.issuedOn, until = d.validUntil;
    if (from != null && until != null && !until.isAfter(from)) {
      throw const ToolProblem(
          'The document must be valid until a day after it was issued.');
    }
  }

  // --- Changing ---

  Map<String, Object?> _secretOf(TravelDocument d, String path,
          Map<String, Object?> secret, Trip? trip) =>
      {
        ...secret,
        'path': path,
        // To find all that belong to an account or passport
        'refs': {
          if (d.tripId == null) _me,
          ?d.sourceUserId,
          ?d.sourcePassportId,
          ?trip?.documentTravelers
              .where((t) => t.id == d.travelerId)
              .firstOrNull
              ?.userId,
        }.toList(),
        'tripId': ?d.tripId,
      };

  TravelDocument _withSecrets(
          Map<String, Object?> doc, Map<String, Object?> secret) =>
      TravelDocument.fromMap({
        ...doc,
        'hasNumber': secret['number'] != null,
        'hasBirthDate': secret['birthDate'] != null,
        'isByAssistant': isAssistant,
        'updatedAt': store.now().toIso8601String(),
      });

  /// Adds a passport to the account.
  Future<TravelDocument> addPassport(DocumentFields fields, {String? id}) async {
    if (isGuest) {
      throw const ToolProblem('Sign in first. A guest has no account that '
          'could keep a passport.');
    }
    if ((await passports()).length >= maxPassports) {
      throw const ToolProblem('An account can have up to $maxPassports passports.');
    }
    return _add(
      id: id,
      doc: {'kind': TravelDocumentKind.passport.id, ..._checked(fields)}
        ..remove('countries')
        ..remove('isForWholeTrip'),
      secret: _checkedSecrets(fields),
    );
  }

  /// Adds a document to [tripId].
  Future<TravelDocument> addToTrip(
      String tripId, TravelDocumentKind kind, DocumentFields fields,
      {String? travelerId, String? id}) async {
    final trip = await tripOf(tripId);
    final traveler = await _travelerToManage(trip, travelerId);
    final checked = _checked(fields)..remove('personName');
    if (kind == TravelDocumentKind.other && '${checked['title'] ?? ''}'.isEmpty) {
      throw const ToolProblem('A document of this kind needs a name.');
    }
    if (kind != TravelDocumentKind.passport) {
      checked.removeWhere(
          (key, _) => _details.contains(key) && key != 'validUntil');
    }
    if ((await ofTrip(trip)).length >= maxPerTrip) {
      throw const ToolProblem('A trip can have up to $maxPerTrip documents.');
    }
    return _add(
      id: id,
      doc: {
        'kind': kind.id,
        // Without countries, it is for all of them
        'isForWholeTrip': (checked['countries'] as List? ?? const []).isEmpty,
        ...checked,
        'tripId': trip.id,
        'travelerId': traveler.id,
        'knownUserIds': trip.documentReaders(traveler.id).toList(),
      },
      secret:
          kind == TravelDocumentKind.passport ? _checkedSecrets(fields) : const {},
      trip: trip,
    );
  }

  /// The traveler, if the user may change their documents
  Future<DocumentTraveler> _travelerToManage(Trip trip, String? travelerId) async {
    final mine = trip.travelerIdOf(_me);
    final manages = await mayManage(trip);
    if (!manages && mine == null) {
      throw const ToolProblem(
          'Permission denied: only the Owner, Editors and the traveler can '
          'see or change travel documents.');
    }
    if (!manages && travelerId != null && travelerId != mine) {
      throw const ToolProblem(
          'Permission denied: a Viewer can only change their own documents.');
    }
    return travelerOf(trip, manages ? travelerId : mine);
  }

  Future<TravelDocument> _add({
    String? id,
    required Map<String, Object?> doc,
    required Map<String, Object?> secret,
    Trip? trip,
  }) async {
    if (id != null && !RegExp(r'^[\w\-]{16,100}$').hasMatch(id)) {
      throw const ToolProblem('"id" is not valid.');
    }
    final newId = id ?? _random();
    final path =
        trip == null ? _accountPath(_me, newId) : _tripPath(trip.id, newId);
    final value = _withSecrets({...doc, 'id': newId}, secret);
    _checkDates(value);
    if (!await _db.commitAll([
      StoreWrite.create(path, value.toMap()),
      StoreWrite.create(
          _secretPath(newId), _secretOf(value, path, secret, trip)),
    ])) {
      // The same request again, after its answer was lost
      if (id != null) return (await _open(id)).value;
      throw StoreUnavailable();
    }
    _log('add', newId, tripId: trip?.id);
    return value;
  }

  /// Changes details. With [inTrips], also in trips that are not over.
  Future<TravelDocument> change(String id, DocumentFields fields,
      {bool inTrips = false}) async {
    final changed = await store.retry(() async {
      final found = await _open(id);
      final doc = _checked(fields);
      if (found.trip == null) {
        doc
          ..remove('countries')
          ..remove('isForWholeTrip');
      } else {
        doc.remove('personName');
      }
      if (!found.value.isPassport) {
        doc.removeWhere((key, _) => _details.contains(key) && key != 'validUntil');
      }
      if (found.value.kind == TravelDocumentKind.other && doc['title'] == '') {
        throw const ToolProblem('A document of this kind needs a name.');
      }
      final secret = {
        ...found.secret,
        if (found.value.isPassport) ..._checkedSecrets(fields),
      };
      final after = _withSecrets({...found.value.toMap(), ...doc}, secret);
      _checkDates(after);
      return await _save(found, after, secret) ? after : null;
    });
    _log('change', id, tripId: changed.tripId);
    if (inTrips && changed.tripId == null) await _updateCopies(id);
    return changed;
  }

  Future<bool> _save(
          _Kept before, TravelDocument after, Map<String, Object?> secret) =>
      _db.commitAll([
        // All fields, so that one without a value goes away
        StoreWrite.update(before.path, _allFields(after),
            version: before.version),
        StoreWrite.update(
            _secretPath(after.id),
            {
              'number': null,
              'birthDate': null,
              'file': null,
              ..._secretOf(after, before.path, secret, before.trip),
            },
            version: before.secretVersion),
      ]);

  static Map<String, Object?> _allFields(TravelDocument d) => {
        for (final key in const [
          'nationality', 'issuingCountry', 'issuedOn', 'validUntil', //
          'fileName', 'fileType', 'sourceUserId', 'sourcePassportId',
        ])
          key: null,
        ...d.toMap(),
      };

  /// Puts a picture or PDF in place of the one that is there.
  Future<TravelDocument> setFile(String id, Uint8List bytes,
      {String? name, bool wasWritten = false, bool inTrips = false}) async {
    // Before looking at the file
    await _open(id);
    final file = _checkedFile(bytes, name: name, wasWritten: wasWritten);
    final path = await _storeFile(id, file);
    String? old;
    try {
      final changed = await store.retry(() async {
        final found = await _open(id);
        old = found.secret['file'] as String?;
        final secret = {...found.secret, 'file': path};
        final after = _withSecrets({
          ...found.value.toMap(),
          'fileName': file.name,
          'fileType': file.mimeType,
        }, secret);
        return await _save(found, after, secret) ? after : null;
      });
      _log('file', id, tripId: changed.tripId);
      if (old case final path?) await _db.removeFile(path);
      if (inTrips && changed.tripId == null) await _updateCopies(id);
      return changed;
    } catch (_) {
      await _db.removeFile(path);
      rethrow;
    }
  }

  static CheckedFile _checkedFile(Uint8List bytes,
      {String? name, bool wasWritten = false}) {
    final CheckedFile file;
    try {
      file = checkFile(bytes, name: name, wasWritten: wasWritten);
    } on FileProblem catch (e) {
      throw ToolProblem(e.text);
    }
    if (!const {
      'image/jpeg', 'image/png', 'image/webp', 'image/heic', 'application/pdf', //
    }.contains(file.mimeType)) {
      throw const ToolProblem(
          'Use a picture (JPEG, PNG, WebP or HEIC) or a PDF.');
    }
    try {
      return (
        bytes: withoutPictureData(file.bytes, file.mimeType),
        name: file.name,
        mimeType: file.mimeType,
      );
    } on UnreadablePicture {
      throw const ToolProblem(
          'This picture is damaged. Take or save it again.');
    }
  }

  Future<String> _storeFile(String id, CheckedFile file) async {
    final path = 'travel_documents/$id/${_random()}';
    if (!await _db.storePrivateFile(path, file.bytes, mimeType: file.mimeType)) {
      throw StoreUnavailable();
    }
    return path;
  }

  /// Removes a document with its file. Of a passport in the account, also the
  /// copies in trips that are not over, with [inTrips].
  Future<void> delete(String id, {bool inTrips = false}) async {
    final found = await _open(id, toDelete: true);
    if (inTrips && found.value.tripId == null) {
      for (final copy in await _copiesInUse(id)) {
        await _remove(copy.value.id, copy.path, copy.secret);
      }
    }
    await _remove(id, found.path, found.secret);
    _log('delete', id, tripId: found.value.tripId);
  }

  /// The file first: if that fails, the rest is still there to try again.
  Future<void> _remove(
      String id, String? path, Map<String, dynamic> secret) async {
    if (secret['file'] case final String file) {
      if (!await _db.removeFile(file)) throw StoreUnavailable();
    }
    if (!await _db.commitAll([
      if (path != null) StoreWrite.delete(path),
      StoreWrite.delete(_secretPath(id)),
    ])) {
      throw StoreUnavailable();
    }
  }

  // --- Passports of the account in trips ---

  bool _isOver(Trip trip, [Duration after = Duration.zero]) {
    final last = trip.endDate;
    // It is still that day somewhere for twelve more hours
    return store.now().toUtc().isAfter(
        DateTime.utc(last.year, last.month, last.day + 1, 12).add(after));
  }

  /// The copies of an account's passport in trips that are not over
  Future<List<_Kept>> _copiesInUse(String passportId) async {
    final found = <_Kept>[];
    for (final secret in await _db.findDocuments(
        'travel_document_secrets', 'refs', passportId)) {
      if (secret.data['tripId'] == null) continue;
      try {
        final copy = await _find(secret.path.split('/').last);
        final trip = copy.trip;
        if (copy.value.sourceUserId == _me && trip != null && !_isOver(trip)) {
          found.add(copy);
        }
      } on DocumentNotFound {
        // Being removed right now
      }
    }
    return found;
  }

  /// Trips that are not over and use this passport of the account
  Future<List<({Trip trip, TravelDocument document})>> usesOf(
      String passportId) async {
    await _open(passportId);
    return [
      for (final copy in await _copiesInUse(passportId))
        (trip: copy.trip!, document: copy.value),
    ];
  }

  /// Details and file of the account's passport, for a copy in a trip
  Future<({Map<String, Object?> doc, Map<String, Object?> secret})> _copyOf(
      _Kept passport, String id) async {
    String? file;
    if (passport.secret['file'] case final String path) {
      final bytes = await _db.readStoredFile(path);
      if (bytes == null) throw StoreUnavailable();
      file = await _storeFile(id, (
        bytes: bytes,
        name: passport.value.fileName ?? '',
        mimeType: passport.value.fileType!,
      ));
    }
    final data = passport.value.toMap();
    return (
      doc: {
        for (final key in [..._details, 'fileName', 'fileType']) key: data[key],
      },
      secret: {
        'number': passport.secret['number'],
        'birthDate': passport.secret['birthDate'],
        'file': file,
      },
    );
  }

  Future<void> _updateCopies(String passportId) async {
    final passport = await _open(passportId);
    for (final copy in await _copiesInUse(passportId)) {
      final id = copy.value.id;
      final fresh = await _copyOf(passport, id);
      final after =
          _withSecrets({...copy.value.toMap(), ...fresh.doc}, fresh.secret);
      if (await _save(copy, after, fresh.secret)) {
        if (copy.secret['file'] case final String old) await _db.removeFile(old);
        _log('update', id, tripId: copy.trip!.id);
      } else if (fresh.secret['file'] case final String unused) {
        await _db.removeFile(unused);
        throw StoreUnavailable();
      }
    }
  }

  /// Uses a passport for [countries] of a trip, or for all of them if null:
  /// one from the account, which is copied, or one that the trip has already.
  Future<TravelDocument> use(String passportId, String tripId,
      {String? travelerId, List<String>? countries}) async {
    final trip = await tripOf(tripId);
    final traveler = await _travelerToManage(trip, travelerId);
    if (countries != null && countries.isEmpty) {
      throw const ToolProblem('Choose at least one country.');
    }
    final passport = await _open(passportId);
    if (!passport.value.isPassport ||
        passport.value.tripId != null && passport.value.tripId != trip.id) {
      throw const DocumentNotFound();
    }
    final inTrip = [
      for (final d in await ofTrip(trip))
        if (d.isPassport && d.travelerId == traveler.id) d,
    ];
    var chosen = inTrip
        .where((d) => d.id == passportId || d.sourcePassportId == passportId)
        .firstOrNull;
    if (chosen == null) {
      if (passport.value.tripId != null) {
        throw const ToolProblem('This passport is of another traveler.');
      }
      if (_isOver(trip)) {
        throw const ToolProblem('This trip is over, and passports are removed '
            'from trips that are.');
      }
      final id = _random();
      final copy = await _copyOf(passport, id);
      final path = _tripPath(trip.id, id);
      final value = _withSecrets({
        ...copy.doc,
        'id': id,
        'kind': TravelDocumentKind.passport.id,
        'tripId': trip.id,
        'travelerId': traveler.id,
        'countries': countries ?? const <String>[],
        'isForWholeTrip': countries == null,
        'sourceUserId': _me,
        'sourcePassportId': passportId,
        'knownUserIds': trip.documentReaders(traveler.id).toList(),
      }, copy.secret);
      final saved = await _db.commitAll([
        StoreWrite.create(path, value.toMap()),
        StoreWrite.create(
            _secretPath(id), _secretOf(value, path, copy.secret, trip)),
      ]);
      if (!saved) throw StoreUnavailable();
      _log('use', id, tripId: trip.id);
      chosen = value;
    } else {
      final before = chosen;
      chosen = await _setCountries(
          before.id,
          (d) => (
                countries: countries == null
                    ? const []
                    : {...d.countries, ...countries}.toList(),
                isForWholeTrip: countries == null || d.isForWholeTrip,
              ));
    }
    for (final other in inTrip.where((d) => d.id != chosen!.id)) {
      final left = countries == null
          ? const <String>[]
          : other.countries.where((c) => !countries.contains(c)).toList();
      final isForWholeTrip = countries != null && other.isForWholeTrip;
      if (left.length == other.countries.length &&
          isForWholeTrip == other.isForWholeTrip) {
        continue;
      }
      if (left.isEmpty && !isForWholeTrip && other.sourcePassportId != null) {
        // The account still has it
        final found = await _find(other.id);
        await _remove(other.id, found.path, found.secret);
      } else {
        await _setCountries(
            other.id, (_) => (countries: left, isForWholeTrip: isForWholeTrip));
      }
    }
    return chosen;
  }

  Future<TravelDocument> _setCountries(
          String id,
          ({List<String> countries, bool isForWholeTrip}) Function(
                  TravelDocument)
              choose) =>
      store.retry(() async {
        final found = await _find(id);
        final to = choose(found.value);
        final after = found.value.copyWith(
            countries: to.countries, isForWholeTrip: to.isForWholeTrip);
        return await _save(found, after, found.secret) ? after : null;
      });

  /// The traveler saw who can open their documents now.
  Future<void> acknowledge(String tripId) async {
    final trip = await tripOf(tripId);
    final mine = trip.travelerIdOf(_me);
    if (mine == null) return;
    for (final d in await _db.listDocuments(_tripPath(tripId))) {
      if (d.data['travelerId'] != mine) continue;
      await _db.updateDocument(
          d.path, {'knownUserIds': trip.documentReaders(mine).toList()});
    }
  }

  // --- Old attachments ---

  /// Moves a passport or visa that was kept as an attachment. Its file is
  /// stored again without a link, and the old one is deleted.
  Future<TravelDocument> moveAttachment(
    String tripId, {
    required String targetType,
    required String targetId,
    required String attachment,
    required TravelDocumentKind kind,
    String? travelerId,
    DocumentFields fields = const {},
  }) async {
    final trip = await tripOf(tripId);
    if (!await mayManage(trip)) {
      throw const ToolProblem('Permission denied: only the Owner and Editors '
          'can move documents.');
    }
    final traveler = travelerOf(trip, travelerId);
    final collection = switch (targetType) {
      'trip' => '',
      'flight' => 'flights',
      'stay' => 'stays',
      'activity' => 'activities',
      _ => throw const ToolProblem('"targetType" is not valid.'),
    };
    if (!RegExp(r'^[\w\-]{1,100}$').hasMatch(targetId)) {
      throw const DocumentNotFound();
    }
    var holder =
        collection.isEmpty ? 'trips/$tripId' : 'trips/$tripId/$collection/$targetId';
    var item = await _db.readDocument(holder);
    if (item == null && trip.isInGroup && collection.isNotEmpty) {
      holder = 'trip_groups/${trip.groupId}/$collection/$targetId';
      item = await _db.readDocument(holder);
      if (item?.data['ownerTripId'] != tripId) item = null;
    }
    if (item == null ||
        !(item.data['attachments'] as List? ?? const []).contains(attachment)) {
      throw const DocumentNotFound();
    }
    final path =
        _db.storedPathOf(attachment.substring(attachment.indexOf('|') + 1));
    if (path == null || !path.startsWith('trips/$tripId/attachments/')) {
      throw const ToolProblem('This file is not stored in Trippy. Add it again '
          'as a travel document, and remove it here.');
    }
    final bytes = await _db.readStoredFile(path);
    if (bytes == null) throw const DocumentNotFound();
    final label = attachment.contains('|')
        ? attachment.substring(0, attachment.indexOf('|'))
        : '';
    final made = await addToTrip(tripId, kind, {
      ...fields,
      if (kind == TravelDocumentKind.other && fields['title'] == null)
        'title': label.isEmpty ? 'Document' : label,
    }, travelerId: traveler.id);
    final TravelDocument moved;
    try {
      moved = await setFile(made.id, bytes, name: path.split('/').last);
    } catch (_) {
      await delete(made.id);
      rethrow;
    }
    await store.retry(() async {
      final now = await _db.readDocument(holder);
      if (now == null) return true;
      final left = [
        for (final a in now.data['attachments'] as List? ?? const [])
          if (a != attachment) '$a',
      ];
      return await _db.updateDocument(
              holder,
              {
                'attachments': left,
                'attachmentMeta': AttachmentMeta.mapToJson(
                    AttachmentMeta.mapFrom(now.data['attachmentMeta'])
                        .keepFor(left)),
              },
              ifUnchangedSince: now.version)
          ? true
          : null;
    });
    // From here on, the old link does not work any more
    if (!await _db.removeFile(path)) throw StoreUnavailable();
    return moved;
  }

  // --- What must go ---

  /// Removes what has no place in [tripId] any more, whoever asks: everything
  /// if the trip is gone, documents of people who are not on it, passports of
  /// accounts that left it, and all passports 30 days after its end. Returns
  /// what it removed, or with [onlyReport] what it would remove.
  Future<List<String>> tidy(String tripId, {bool onlyReport = false}) async {
    if (!RegExp(r'^[\w\-]{1,100}$').hasMatch(tripId)) return const [];
    final trip = (await store.trip(tripId))?.value;
    final removed = <String>[];
    for (final doc in await _db.listDocuments(_tripPath(tripId))) {
      final d = TravelDocument.fromMap(doc.data);
      if (trip != null &&
          !_isGone(trip, d) &&
          !(d.isPassport && _isOver(trip, keptAfterTrip))) {
        continue;
      }
      removed.add(d.id);
      if (onlyReport) continue;
      final secret = await _db.readDocument(_secretPath(d.id));
      await _remove(d.id, doc.path, secret?.data ?? const {});
      _log('tidy', d.id, tripId: tripId);
    }
    if (trip == null && !onlyReport) {
      for (final rule in await _db.listDocuments('trips/$tripId/entry_rules')) {
        await _db.deleteDocument(rule.path);
      }
    }
    return removed;
  }

  static bool _isGone(Trip trip, TravelDocument d) {
    final source = d.sourceUserId;
    if (source != null && trip.getRole(source) == null) return true;
    // Somebody who was on it before it had named travelers still is
    return trip.travelers.every((t) => t.id != d.travelerId) &&
        trip.getRole(d.travelerId) == null;
  }

  /// Removes everything of an account that is being deleted: its passports,
  /// and in every trip what came from it or is for its user.
  Future<void> removeAccount() async {
    for (final secret
        in await _db.findDocuments('travel_document_secrets', 'refs', _me)) {
      await _remove(secret.path.split('/').last,
          secret.data['path'] as String?, secret.data);
    }
    // Added for them before they joined
    for (final trip in await _db.findDocuments('trips', 'memberIds', _me)) {
      final mine = Trip.fromMap(trip.data).travelerIdOf(_me);
      if (mine == null) continue;
      for (final doc
          in await _db.listDocuments('${trip.path}/travel_documents')) {
        if (doc.data['travelerId'] != mine) continue;
        final id = doc.path.split('/').last;
        final secret = await _db.readDocument(_secretPath(id));
        await _remove(id, doc.path, secret?.data ?? const {});
      }
    }
    _log('remove_account', '');
  }

  /// For the daily job: [tidy] for every trip with documents. A trip that fails
  /// does not keep the documents of others.
  Future<({Map<String, List<String>> removed, List<String> failed})> tidyAll(
      {bool onlyReport = true}) async {
    final trips = {
      for (final secret in await _db.listDocuments('travel_document_secrets'))
        if (secret.data['tripId'] case final String id) id,
    };
    final removed = <String, List<String>>{};
    final failed = <String>[];
    for (final id in trips) {
      try {
        final ids = await tidy(id, onlyReport: onlyReport);
        if (ids.isNotEmpty) removed[id] = ids;
      } catch (_) {
        failed.add(id);
      }
    }
    return (removed: removed, failed: failed);
  }
}
