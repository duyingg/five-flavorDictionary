import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/app/storage_providers.dart';
import 'package:wuwei_dictionary/app/storage_status_region.dart';
import 'package:wuwei_dictionary/core/storage/storage_diagnostics.dart';

void main() {
  testWidgets(
      'recovery notices stay visible through a repair until acknowledged',
      (tester) async {
    final diagnostics = StorageDiagnostics();
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(ProviderScope(
        overrides: [
          storageDiagnosticsProvider.overrideWithValue(diagnostics),
        ],
        child: MaterialApp(
            navigatorKey: navigator,
            builder: (_, child) =>
                StorageStatusRegion(navigatorKey: navigator, child: child!),
            home: const Scaffold(body: Text('正常内容')))));
    await tester.pumpAndSettle();
    expect(find.text('本机数据有恢复或加载提示'), findsNothing);
    diagnostics.report(const StorageIssue(
        'test', '猜字进度', StorageIssueKind.recovered, '已从恢复副本读取'));
    diagnostics.resolve('test');
    await tester.pumpAndSettle();
    expect(find.text('正常内容'), findsOneWidget);
    expect(find.text('本机数据有恢复或加载提示'), findsOneWidget);
    await tester.tap(find.text('查看'));
    await tester.pumpAndSettle();
    expect(find.text('已从恢复副本读取'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(diagnostics.issues, isEmpty);
    expect(find.text('本机数据有恢复或加载提示'), findsNothing);
    expect(tester.takeException(), isNull);
    diagnostics.close();
  });
}
