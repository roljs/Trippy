import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/services/offline/attachment_cache_service.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_memory.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_platform.dart';
import 'package:trippy/views/common/document_viewer.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall methodCall) async {
        return Directory.systemTemp.path;
      },
    );
  });

  group('Document viewer', () {
    late AttachmentCacheService cacheService;

    setUp(() {
      AttachmentStorage.testOverride = AttachmentStorageMemory();
      cacheService = AttachmentCacheService();
    });

    Future<void> show(WidgetTester tester, ViewedDocument document) async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(home: DocumentViewerScreen(documents: [document])),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('a saved PDF says so and can be opened', (tester) async {
      const url = 'https://firebasestorage.googleapis.com/test_trip/e_visa.pdf';
      await cacheService.cacheBytesDirectly(
          url, Uint8List.fromList([37, 80, 68, 70]), // %PDF
          fileName: 'e_visa.pdf');
      await show(
          tester,
          const ViewedDocument(url,
              title: 'Vietnam eVisa', source: 'Trip', code: 'V-1'));

      expect(find.text('Vietnam eVisa'), findsWidgets);
      expect(find.text('Trip'), findsOneWidget);
      expect(find.text('Saved on this device'), findsOneWidget);
      expect(find.text('Open document'), findsOneWidget);
      expect(find.text('Copy code'), findsOneWidget);
      expect(find.text('Directions'), findsNothing);
    });

    testWidgets('one that is not saved can be tried again', (tester) async {
      // Requests are refused in tests, as without a connection
      await show(
          tester,
          const ViewedDocument('https://example.com/tickets.pdf',
              title: 'Flight Tickets'));

      expect(find.text('Flight Tickets'), findsWidgets);
      expect(find.text('Saved on this device'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
    });
  });
}
