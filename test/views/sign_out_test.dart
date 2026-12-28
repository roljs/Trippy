import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/offline/attachment_cache_service.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_memory.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_platform.dart';
import 'package:trippy/state/travel_documents.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/user_account_button.dart';

import '../helpers/account.dart';
import '../helpers/travel_documents.dart';

class _Account extends SignedInForTests {
  int left = 0;
  @override
  Future<void> signOut() async => left++;
}

void main() {
  const file = 'https://example.com/ticket.pdf';
  late _Account account;
  late MemoryVault vault;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AttachmentStorage.testOverride = AttachmentStorageMemory();
    account = _Account();
    vault = MemoryVault();
    await vault.save(
        TravelDocument(
            id: 'd',
            tripId: 't',
            kind: TravelDocumentKind.passport,
            updatedAt: DateTime(2027)),
        (secrets: (number: 'X1', birthDate: null), file: null));
    await AttachmentCacheService()
        .cacheBytesDirectly(file, Uint8List.fromList([1]));
  });
  tearDown(() => AttachmentStorage.testOverride = null);

  Future<void> leave(WidgetTester tester, {required bool isSent}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authServiceProvider.overrideWithValue(account),
        documentVaultProvider.overrideWithValue(vault),
        changesSentProvider.overrideWithValue(() async => isSent),
      ],
      child: MaterialApp(
        home: Consumer(
          builder: (context, ref, _) => TextButton(
              onPressed: () => signOut(context, ref),
              child: const Text('out')),
        ),
      ),
    ));
    await tester.tap(find.text('out'));
    await tester.pumpAndSettle();
  }

  testWidgets('nothing of the user stays on the device', (tester) async {
    expect(await AttachmentCacheService().isCached(file), isTrue);
    await leave(tester, isSent: true);
    expect(account.left, 1);
    expect(vault.kept, isEmpty);
    expect(await AttachmentCacheService().isCached(file), isFalse);
  });

  testWidgets('asks first if changes would be lost', (tester) async {
    await leave(tester, isSent: false);
    expect(find.text('Some changes aren\'t saved yet'), findsOneWidget);
    expect(account.left, 0);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(account.left, 0);
    expect(vault.kept, isNotEmpty);

    await leave(tester, isSent: false);
    await tester.tap(find.text('Leave anyway'));
    await tester.pumpAndSettle();
    expect(account.left, 1);
    expect(vault.kept, isEmpty);
  });
}
