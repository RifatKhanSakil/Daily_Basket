// Invoice download on Android: bytes and file name go to the native
// "daily_basket/downloads" channel; other platforms fall back (null).

import 'package:daily_basket/invoice_saver.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(downloadsChannel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'savePdf' => 'content://media/external/downloads/42',
        'openPdf' => true,
        _ => null,
      };
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(downloadsChannel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('Android: saves through the native channel', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final bytes = Uint8List.fromList([37, 80, 68, 70]); // %PDF
    final uri = await savePdfToDownloads(bytes, 'DailyBasket_INV-000001.pdf');
    expect(uri, 'content://media/external/downloads/42');
    expect(calls.single.method, 'savePdf');
    expect(calls.single.arguments['fileName'], 'DailyBasket_INV-000001.pdf');
    expect(calls.single.arguments['bytes'], bytes);
  });

  test('other platforms fall back without calling native code', () async {
    for (final p in [
      TargetPlatform.iOS,
      TargetPlatform.windows,
      TargetPlatform.macOS,
    ]) {
      debugDefaultTargetPlatformOverride = p;
      expect(await savePdfToDownloads(Uint8List(4), 'x.pdf'), isNull);
    }
    expect(calls, isEmpty);
  });

  test('openSavedPdf asks native code to open the file', () async {
    expect(await openSavedPdf('content://media/external/downloads/42'), isTrue);
    expect(calls.single.method, 'openPdf');
    expect(
      calls.single.arguments['uri'],
      'content://media/external/downloads/42',
    );
  });

  test('openSavedPdf returns false when native code fails', () async {
    messenger.setMockMethodCallHandler(
      downloadsChannel,
      (call) async => throw PlatformException(code: 'boom'),
    );
    expect(await openSavedPdf('content://x'), isFalse);
  });
}
