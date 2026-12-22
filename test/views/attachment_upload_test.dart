import 'dart:typed_data';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/utils/attachment_upload_helper.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_memory.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_platform.dart';
import 'package:trippy/views/common/docs_and_links_section.dart';

void main() {
  setUp(() => AttachmentStorage.testOverride = AttachmentStorageMemory());

  Future<String> upload(int size) => AttachmentUploadHelper.uploadBytes(
      bytes: Uint8List(size), fileName: 'visa.pdf', tripId: 't');
  Matcher fails(String message) => throwsA(isA<AttachmentUploadException>()
      .having((e) => e.message, 'message', contains(message)));

  test('a failed upload is an error, not an attachment', () async {
    // Firebase is not set up in tests, so this cannot succeed.
    await expectLater(upload(10), fails('could not be uploaded'));
    await expectLater(upload(0), fails('empty'));
    await expectLater(upload(25 * 1024 * 1024), fails('25 MB'));
  });

  test('a refusal by the storage rules is explained', () {
    final error = AttachmentUploadException.from(
        FirebaseException(plugin: 'firebase_storage', code: 'unauthorized'));
    expect('$error', contains('not allowed'));
  });

  for (final canUpload in [true, false]) {
    testWidgets('upload buttons when canUpload is $canUpload', (tester) async {
      await tester.pumpWidget(ProviderScope(child: MaterialApp(
        home: Scaffold(
          body: DocsAndLinksSection(
            links: const [],
            onLinksChanged: (_) {},
            attachments: const ['Visa|https://example.com/visa.pdf'],
            onAttachmentsChanged: (_) {},
            canUpload: canUpload,
          ),
        ),
      )));
      final found = canUpload ? findsOneWidget : findsNothing;
      expect(find.byKey(const ValueKey('attachment_upload_button')), found);
      expect(find.byKey(const ValueKey('attachment_paste_button')), found);
      expect(find.text('Visa'), findsOneWidget);
    });
  }
}
