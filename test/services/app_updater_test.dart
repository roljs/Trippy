import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trippy/services/app_update/app_updater.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('The website', () {
    AppUpdater site(int newest, {int status = 200}) => AppUpdater(
      client: MockClient((request) async {
        expect(request.url.path, '/version.json');
        return http.Response(
          jsonEncode({'version': '1.1.0', 'build_number': '$newest'}),
          status,
        );
      }),
      ownBuild: () async => 31,
    );

    test('stays when it is the newest', () async {
      expect(await site(31).updatePage(), UpdateOutcome.upToDate);
    });

    test('loads a newer version', () async {
      expect(await site(32).updatePage(), UpdateOutcome.updating);
    });

    test('says so when it cannot look', () async {
      expect(await site(32, status: 404).updatePage(), UpdateOutcome.failed);
      final offline = AppUpdater(
        client: MockClient((_) => throw http.ClientException('offline')),
        ownBuild: () async => 31,
      );
      expect(await offline.updatePage(), UpdateOutcome.failed);
    });
  });

  group('Google Play', () {
    const channel = MethodChannel('de.ffuf.in_app_update/methods');
    late List<String> asked;

    void play({required int availability, Object? update}) {
      asked = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            asked.add(call.method);
            if (call.method == 'checkForUpdate') {
              if (update is PlatformException && availability < 0) throw update;
              return {
                'updateAvailability': availability,
                'immediateAllowed': true,
                'flexibleAllowed': true,
                'availableVersionCode': 32,
                'installStatus': 0,
                'packageName': 'com.roljs.trippy',
                'updatePriority': 0,
              };
            }
            if (update is PlatformException) throw update;
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
    }

    test('installs a newer version right away', () async {
      play(availability: 2);
      expect(await AppUpdater().updateFromPlay(), UpdateOutcome.updating);
      expect(asked, ['checkForUpdate', 'performImmediateUpdate']);
    });

    test('stays when it is the newest', () async {
      play(availability: 1);
      expect(await AppUpdater().updateFromPlay(), UpdateOutcome.upToDate);
      expect(asked, ['checkForUpdate']);
    });

    test('the user may say not now', () async {
      play(
        availability: 2,
        update: PlatformException(code: 'USER_DENIED_UPDATE'),
      );
      expect(await AppUpdater().updateFromPlay(), UpdateOutcome.declined);
    });

    test('looking in the background starts nothing', () async {
      play(availability: 2);
      expect(await AppUpdater().hasNewer(), isTrue);
      expect(asked, ['checkForUpdate']);
      play(availability: 1);
      expect(await AppUpdater().hasNewer(), isFalse);
      play(
        availability: -1,
        update: PlatformException(code: 'TASK_FAILURE', message: 'offline'),
      );
      expect(await AppUpdater().hasNewer(), isFalse);
    });

    test('a copy that Play did not install cannot update itself', () async {
      play(
        availability: -1,
        update: PlatformException(
          code: 'TASK_FAILURE',
          message:
              '-10: Install Error(-10): The app is not owned by any '
              'user on this device. (ERROR_APP_NOT_OWNED)',
        ),
      );
      expect(await AppUpdater().updateFromPlay(), UpdateOutcome.notFromStore);
    });
  });
}
