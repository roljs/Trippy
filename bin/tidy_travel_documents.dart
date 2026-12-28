import 'dart:io';

import 'package:trippy/mcp/firestore_rest_client.dart';
import 'package:trippy/mcp/group_store.dart';
import 'package:trippy/mcp/travel_document_store.dart';

/// Removes travel documents that have no place any more, once a day: passports
/// 30 days after the end of their trip, documents of deleted trips, and those
/// of people who are not on a trip any more.
///
/// Without `--apply` it only says what it would remove. How it is scheduled:
/// `deployment commands.md`.
Future<void> main(List<String> args) async {
  final apply = args.contains('--apply');
  final project = Platform.environment['TRIPPY_PROJECT_ID'];
  if (project == null) {
    stderr.writeln('Set TRIPPY_PROJECT_ID.');
    exit(2);
  }
  final documents = TravelDocumentStore(
      GroupStore(FirestoreRestClient(projectId: project), userId: 'daily-job'));
  try {
    final (removed: found, :failed) =
        await documents.tidyAll(onlyReport: !apply);
    final count = found.values.fold(0, (sum, ids) => sum + ids.length);
    stdout.writeln('${apply ? 'Removed' : 'Would remove'} $count documents of '
        '${found.length} trips.');
    if (!apply) {
      for (final MapEntry(:key, :value) in found.entries) {
        stdout.writeln('  $key: ${value.length}');
      }
    }
    if (failed.isNotEmpty) {
      stderr.writeln('${failed.length} trips failed: ${failed.join(', ')}');
    }
    exit(failed.isEmpty ? 0 : 1);
  } on StoreUnavailable {
    stderr.writeln('The database or file storage did not answer.');
    exit(1);
  }
}
