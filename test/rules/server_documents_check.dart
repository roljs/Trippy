// Checks against the emulator that the MCP server's writes only go through
// when nobody else was faster, which its one-time codes and renewals rely on.
//
//   firebase emulators:exec --only firestore --project demo-trippy "dart run test/rules/server_documents_check.dart"
import 'dart:io';

import 'package:trippy/mcp/firestore_rest_client.dart';

void main() async {
  if (Platform.environment['FIRESTORE_EMULATOR_HOST'] == null) {
    stderr.writeln('Run this through `firebase emulators:exec`.');
    exit(1);
  }
  final store =
      FirestoreRestClient(projectId: 'demo-trippy', initialToken: 'owner');
  var failed = 0;
  void expect(String what, bool ok) {
    stdout.writeln('${ok ? 'ok    ' : 'FAILED'} $what');
    if (!ok) failed++;
  }

  const path = 'mcp_connections/check';
  await store.deleteDocument(path);
  expect('nothing there', await store.readDocument(path) == null);
  expect('nothing to change', !await store.updateDocument(path, {'a': 'x'}));
  await store.createDocument(path, {
    'a': '1',
    'keep': ['x', 'y'],
    'deleteAt': FirestoreTime(DateTime(2030)),
  });
  final first = (await store.readDocument(path))!;
  expect('created', first.data['a'] == '1');
  var second = false;
  try {
    await store.createDocument(path, {'a': 'other'});
    second = true;
  } on StoreUnavailable {
    // As it should be
  }
  expect('cannot be created twice', !second);
  final all = await Future.wait([
    for (var i = 0; i < 6; i++)
      store.updateDocument(path, {'a': 'by $i'}, ifUnchangedSince: first.version),
  ]);
  expect('one of six changes at the same time', all.where((x) => x).length == 1);
  expect('an old version changes nothing',
      !await store.updateDocument(path, {'a': 'late'}, ifUnchangedSince: first.version));
  final last = (await store.readDocument(path))!.data;
  expect('other fields stay', '${last['keep']}' == '[x, y]' && '${last['a']}'.startsWith('by'));
  await store.deleteDocument(path);
  expect('deleted', await store.readDocument(path) == null);
  exit(failed == 0 ? 0 : 1);
}
