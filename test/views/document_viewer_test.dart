import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:trippy/core/theme/app_theme.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/offline/pdf_preview.dart';
import 'package:trippy/state/travel_wallet_providers.dart';
import 'package:trippy/views/common/attachment_card.dart';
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

    /// Lets the PDF library work, which it does outside of the test's clock
    Future<void> until(WidgetTester tester, Finder finder) async {
      for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(finder, findsOneWidget);
    }

    const url = 'https://firebasestorage.googleapis.com/test_trip/e_visa.pdf';

    testWidgets('a PDF shows its pages right away', (tester) async {
      await cacheService.cacheBytesDirectly(
          url, File('test/fixtures/booking.pdf').readAsBytesSync());
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: DocumentViewerScreen(documents: const [
            ViewedDocument(url,
                title: 'Vietnam eVisa', source: 'Trip', code: 'V-1')
          ]),
        ),
      ));
      await until(tester, find.byType(PdfViewer));
      final viewer = tester.widget<PdfViewer>(find.byType(PdfViewer));
      for (var i = 0; i < 100 && !viewer.controller!.isReady; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(viewer.controller!.pageCount, 2);
      expect(find.text('Vietnam eVisa'), findsOneWidget);
      expect(find.text('Trip'), findsOneWidget);
      expect(find.text('Open document'), findsNothing);
      expect(find.byTooltip('Open in another app'), findsOneWidget);
      expect(find.text('Copy code'), findsOneWidget);
      expect(find.text('Directions'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('PDFs scroll and zoom, and swipe to the next document',
        (tester) async {
      const other = 'https://firebasestorage.googleapis.com/test_trip/b.pdf';
      final pdf = File('test/fixtures/booking.pdf').readAsBytesSync();
      tester.view.physicalSize = const Size(390, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final address in [url, other]) {
        await cacheService.cacheBytesDirectly(address, pdf);
      }
      Future<void> work([int times = 30]) async {
        for (var i = 0; i < times; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(
          home: DocumentViewerScreen(documents: [
            ViewedDocument(url, title: 'First'),
            ViewedDocument(other, title: 'Second'),
          ]),
        ),
      ));
      await work();
      final viewer = find.byType(PdfViewer);
      final pages = tester.widget<PdfViewer>(viewer).controller!;
      final top = pages.visibleRect.top;
      await tester.timedDrag(viewer, const Offset(0, -300),
          const Duration(milliseconds: 300));
      await work();
      expect(pages.visibleRect.top, greaterThan(top + 100));
      expect(find.text('First'), findsOneWidget);

      // Zoomed in, a swipe moves the page
      await tester.runAsync(() async {
        pages.setZoom(pages.centerPosition, pages.currentZoom * 2,
            duration: Duration.zero);
      });
      await work();
      await tester.timedDrag(viewer, const Offset(-250, 0),
          const Duration(milliseconds: 200));
      await work();
      expect(find.text('First'), findsOneWidget);

      await tester.runAsync(() async {
        pages.setZoom(pages.centerPosition, pages.currentZoom / 2,
            duration: Duration.zero);
      });
      await work();
      await tester.timedDrag(viewer, const Offset(-250, 0),
          const Duration(milliseconds: 200));
      await work();
      expect(find.text('Second'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a PDF that cannot be shown can be opened elsewhere',
        (tester) async {
      await cacheService.cacheBytesDirectly(
          url, Uint8List.fromList([37, 80, 68, 70])); // %PDF
      await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(
          home: DocumentViewerScreen(documents: [ViewedDocument(url)]),
        ),
      ));
      await until(tester, find.text('Open document'));
      expect(find.text('Saved on this device'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });

    test('the preview is the top of the first page', () async {
      final pdf = File('test/fixtures/booking.pdf').readAsBytesSync();
      final png = await drawPdfPreview(pdf);
      expect(png, isNotNull);
      final image = await decodeImageFromList(png!);
      expect((image.width, image.height), (900, 900));
      expect(await drawPdfPreview(Uint8List.fromList([37, 80])), isNull);
    });

    testWidgets('cards show the preview of a PDF', (tester) async {
      await cacheService.cacheBytesDirectly(
          url, Uint8List.fromList([37, 80, 68, 70]));
      final picture = base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');
      await tester.pumpWidget(ProviderScope(
        overrides: [
          pdfPreviewDrawerProvider.overrideWithValue((_) async => picture),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: AttachmentCard(
                attachment: url,
                category: AttachmentCategory.other,
                isPinned: false,
                onOpen: () {}),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      expect(find.byIcon(Icons.picture_as_pdf_rounded), findsNothing);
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
