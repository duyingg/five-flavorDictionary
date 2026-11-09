import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/features/data/preference_transactions.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel =
      MethodChannel('com.duyingg.fiveflavordictionary/preference_transactions');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('native ownership is released even when the write fails', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'acquire' ? 17 : null;
    });
    await expectLater(
        PreferenceTransactions.write<void>('favorites', (_) async {
          throw StateError('disk failed');
        }),
        throwsStateError);
    expect(calls.map((call) => call.method), ['acquire', 'release']);
    expect(calls.last.arguments, {'token': 17});
  });

  test(
      'local transactions serialize read-modify-write and recover after errors',
      () async {
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    Future<int> increment() =>
        PreferenceTransactions.write('counter', (prefs) async {
          final next = (prefs.getInt('count') ?? 0) + 1;
          await prefs.setInt('count', next);
          return next;
        });
    final failure = expectLater(
        PreferenceTransactions.write<void>('counter', (_) async {
          throw StateError('failed operation');
        }),
        throwsStateError);
    expect(await Future.wait([increment(), increment()]), [1, 2]);
    await failure;
    expect((await PreferenceTransactions.fresh()).getInt('count'), 2);
  });
}
