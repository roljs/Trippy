import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/services/documents/document_cipher.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final key = Uint8List.fromList(List.generate(32, (i) => i));
  final about = utf8.encode('t1~p1');
  final plain = utf8.encode('specimen');

  test('opens the sample that the iPhone check opens too', () async {
    const sample = 'sIUoVRBmSq7ISaDbCh5hc3n2A3IHhY8pQhFwsL2QjxNtgLxz';
    expect(File('tool/ios_cipher/main.swift').readAsStringSync(),
        contains(sample));
    const cipher = DartCipher();
    expect(await cipher.open(base64.decode(sample), key, about), plain);
    expect(await cipher.open(base64.decode(sample), key, utf8.encode('t1~p2')),
        isNull);
    expect(await cipher.open(Uint8List(20), key, about), isNull);
  });

  test('keys are 32 bytes, and new each time', () {
    expect(DocumentCipher.newKey(), hasLength(32));
    expect(DocumentCipher.newKey(), isNot(DocumentCipher.newKey()));
  });

  test('an iPhone is asked with the data, key and place', () async {
    final asked = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(AppleCipher.channel, (call) async {
      asked.add(call);
      return call.method == 'seal' ? Uint8List.fromList([1, 2]) : null;
    });
    addTearDown(
        () => messenger.setMockMethodCallHandler(AppleCipher.channel, null));
    const cipher = AppleCipher();
    expect(await cipher.seal(plain, key, about), [1, 2]);
    expect(await cipher.open(Uint8List(3), key, about), isNull);
    expect([for (final c in asked) c.method], ['seal', 'open']);
    expect(asked.first.arguments, {'data': plain, 'key': key, 'about': about});
  });
}
