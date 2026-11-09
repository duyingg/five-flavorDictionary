import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/app/storage_providers.dart';
import 'package:wuwei_dictionary/core/privacy/privacy_policy.dart';
import 'package:wuwei_dictionary/features/domain/privacy_consent.dart';
import 'package:wuwei_dictionary/features/privacy/privacy_notice_gate.dart';

class _Consent implements PrivacyConsentRepository {
  bool failRead = false;
  bool failWrite = false;
  PrivacyConsent? value;
  int writes = 0;
  Completer<void>? pendingWrite;
  @override
  Future<PrivacyConsent?> read() async {
    if (failRead) throw StateError('read failed');
    return value;
  }

  @override
  Future<PrivacyConsent> accept(String version) async {
    writes++;
    if (failWrite) throw StateError('write failed');
    await pendingWrite?.future;
    return value = PrivacyConsent(policyVersion: version);
  }
}

Widget _app(_Consent storage) {
  final navigator = GlobalKey<NavigatorState>();
  return ProviderScope(
      overrides: [privacyConsentRepositoryProvider.overrideWithValue(storage)],
      child: MaterialApp(
          navigatorKey: navigator,
          builder: (_, child) =>
              PrivacyNoticeGate(navigatorKey: navigator, child: child!),
          home: const Scaffold(body: Text('正文'))));
}

void main() {
  testWidgets('consent committed under a new route removes only its own dialog',
      (tester) async {
    final storage = _Consent()..pendingWrite = Completer<void>();
    await tester.pumpWidget(_app(storage));
    await tester.pumpAndSettle();
    final dialogContext = tester.element(find.byType(PrivacyDecisionDialog));
    final navigator = Navigator.of(dialogContext);
    await tester.tap(find.text('同意并继续'));
    await tester.pump();
    unawaited(navigator.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('平台启动的新页面')))));
    await tester.pumpAndSettle();
    storage.pendingWrite!.complete();
    await tester.pumpAndSettle();
    expect(find.text('平台启动的新页面'), findsOneWidget);
    expect(
        find.byType(PrivacyDecisionDialog, skipOffstage: false), findsNothing);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('正文'), findsOneWidget);
    expect(find.text('隐私政策提示'), findsNothing);
    expect(storage.writes, 1);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'retrying a read of already accepted consent closes the dialog without writing again',
      (tester) async {
    final storage = _Consent()
      ..failRead = true
      ..value = const PrivacyConsent(policyVersion: PrivacyPolicy.version);
    await tester.pumpWidget(_app(storage));
    await tester.pumpAndSettle();
    expect(find.text('隐私政策提示'), findsOneWidget);
    storage.failRead = false;
    await tester.tap(find.text('确认状态读取失败，点击重试'));
    await tester.pumpAndSettle();
    expect(find.text('隐私政策提示'), findsNothing);
    expect(storage.writes, 0);
    expect(find.text('正文'), findsOneWidget);
  });
  testWidgets(
      'failed consent commit stays visible and can retry without restarting',
      (tester) async {
    final storage = _Consent()..failWrite = true;
    await tester.pumpWidget(_app(storage));
    await tester.pumpAndSettle();
    expect(find.text('隐私政策提示'), findsOneWidget);
    await tester.tap(find.text('同意并继续'));
    await tester.pumpAndSettle();
    expect(find.text('确认状态保存失败，请重试。'), findsOneWidget);
    expect(storage.value, isNull);
    storage.failWrite = false;
    await tester.tap(find.text('同意并继续'));
    await tester.pumpAndSettle();
    expect(find.text('隐私政策提示'), findsNothing);
    expect(storage.value!.policyVersion, PrivacyPolicy.version);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'unreadable consent cannot be overwritten and read failure can retry',
      (tester) async {
    final storage = _Consent()..failRead = true;
    await tester.pumpWidget(_app(storage));
    await tester.pumpAndSettle();
    expect(find.text('确认状态读取失败，点击重试'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
    storage.failRead = false;
    await tester.tap(find.text('确认状态读取失败，点击重试'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull);
    expect(storage.value, isNull);
    expect(tester.takeException(), isNull);
  });
}
