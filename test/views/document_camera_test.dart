import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/theme/app_theme.dart';
import 'package:trippy/views/documents/document_camera.dart';

class _NoCamera extends CameraPlatform {
  final String? refusal;
  var asked = 0;
  _NoCamera({this.refusal});

  @override
  Future<List<CameraDescription>> availableCameras() async {
    asked++;
    if (refusal case final code?) throw CameraException(code, null);
    return const [];
  }
}

void main() {
  Future<void> open(WidgetTester tester, _NoCamera camera) async {
    CameraPlatform.instance = camera;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
          builder: (context) => TextButton(
              onPressed: () => DocumentCamera.open(context, ofPassport: true),
              child: const Text('form'))),
    ));
    await tester.tap(find.text('form'));
    await tester.pumpAndSettle();
  }

  testWidgets('without permission: says how to go on, and asks again later',
      (tester) async {
    final camera = _NoCamera(refusal: 'CameraAccessDenied');
    await open(tester, camera);
    expect(find.text('Picture of your passport'), findsOneWidget);
    expect(find.textContaining('may not use the camera'), findsOneWidget);
    expect(find.byKey(const ValueKey('camera_take')), findsNothing);
    // Back from the settings of the phone
    for (final state in [
      AppLifecycleState.inactive, AppLifecycleState.hidden, //
      AppLifecycleState.paused, AppLifecycleState.hidden,
      AppLifecycleState.inactive, AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(camera.asked, 2);
    await tester.tap(find.byKey(const ValueKey('camera_back')));
    await tester.pumpAndSettle();
    expect(find.text('form'), findsOneWidget);
  });

  testWidgets('without a camera, on a small phone with large text',
      (tester) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, _NoCamera());
    expect(find.text('This device has no camera.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
