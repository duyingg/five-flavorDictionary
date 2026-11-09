import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Unit/widget tests have no Android engine. Use the real Dart serialization
/// fallback; platform ownership tests replace this handler with their contract.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel(
                'com.duyingg.fiveflavordictionary/preference_transactions'),
            (_) async => null);
  });
  await testMain();
}
