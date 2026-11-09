import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/app/storage_providers.dart';
import 'package:wuwei_dictionary/core/widgets/committed_slider.dart';
import 'package:wuwei_dictionary/features/data/preferences_store.dart';
import 'package:wuwei_dictionary/features/domain/app_settings.dart';
import 'package:wuwei_dictionary/features/profile/settings_page.dart';

class _Store extends PreferencesStore {
  AppSettings saved = const AppSettings(maxCharacterLevel: 2);
  bool fail = true;
  Completer<void>? pending;
  @override
  Future<void> initializeSettings() async {}
  @override
  Future<AppSettings> loadSettings() async => saved;
  @override
  Future<void> saveSettings(AppSettings value) async {
    if (pending != null) await pending!.future;
    if (fail) throw StateError('disk unavailable');
    saved = value;
  }

  @override
  Future<List<String>> loadSearchHistory() async => ['甲'];
  @override
  Future<void> saveSearchHistory(List<String> value) async {
    throw StateError('disk unavailable');
  }
}

Future<void> _showSettings(
    WidgetTester tester, _Store store, String kind) async {
  await tester.pumpWidget(ProviderScope(overrides: [
    preferencesStoreProvider.overrideWithValue(store),
  ], child: MaterialApp(home: SettingsPage(kind: kind))));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'a rejected settings selection stays committed and can be retried',
      (tester) async {
    final store = _Store();
    await _showSettings(tester, store, 'data');
    await tester.tap(find.widgetWithText(RadioListTile<bool>, '全部唐诗宋词'));
    await tester.pumpAndSettle();
    expect(find.text('设置保存失败，请重试'), findsOneWidget);
    expect(store.saved.fullPoetryLibrary, isFalse);
    expect(
        tester
            .widget<RadioGroup<bool>>(find.byType(RadioGroup<bool>))
            .groupValue,
        isFalse);
    expect(tester.takeException(), isNull);
    store.fail = false;
    await tester.tap(find.widgetWithText(RadioListTile<bool>, '全部唐诗宋词'));
    await tester.pumpAndSettle();
    expect(store.saved.fullPoetryLibrary, isTrue);
    expect(
        tester
            .widget<RadioGroup<bool>>(find.byType(RadioGroup<bool>))
            .groupValue,
        isTrue);
  });

  testWidgets('failed slider persistence restores its thumb to the saved value',
      (tester) async {
    final store = _Store();
    await _showSettings(tester, store, 'general');
    final slider = tester.widget<Slider>(find.byType(Slider).first);
    expect(slider.value, 2);
    slider.onChangeStart!(2);
    slider.onChanged!(3);
    slider.onChangeEnd!(3);
    await tester.pumpAndSettle();
    expect(store.saved.maxCharacterLevel, 2);
    expect(tester.widget<Slider>(find.byType(Slider).first).value, 2);
    expect(find.text('设置保存失败，请重试'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('clearing history reports a failure without claiming success',
      (tester) async {
    final store = _Store();
    await _showSettings(tester, store, 'general');
    await tester.scrollUntilVisible(find.text('清除查询历史'), 400,
        scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(find.text('清除查询历史'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('清除查询历史'));
    await tester.pumpAndSettle();
    expect(find.text('清除查询历史失败，请重试'), findsOneWidget);
    expect(find.text('查询历史已清空'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'leaving settings during a failed save produces no detached-page feedback',
      (tester) async {
    final store = _Store()..pending = Completer<void>();
    await _showSettings(tester, store, 'data');
    await tester.tap(find.widgetWithText(RadioListTile<bool>, '全部唐诗宋词'));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: Text('已退出')));
    store.pending!.complete();
    await tester.pumpAndSettle();
    expect(find.text('设置保存失败，请重试'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an older slider commit cannot rewind a newer gesture',
      (tester) async {
    final requests = <Completer<void>>[];
    var saved = 1.0;
    late StateSetter rebuild;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(
      builder: (context, setState) {
        rebuild = setState;
        return CommittedSlider(
            value: saved,
            min: 0,
            max: 3,
            divisions: 3,
            labelBuilder: (value) => '$value',
            onCommitted: (value) {
              final request = Completer<void>();
              requests.add(request);
              return request.future;
            });
      },
    ))));
    Slider slider() => tester.widget<Slider>(find.byType(Slider));
    slider().onChangeStart!(1);
    slider().onChanged!(2);
    slider().onChangeEnd!(2);
    await tester.pump();
    slider().onChangeStart!(2);
    slider().onChanged!(3);
    requests.first.complete();
    await tester.pump();
    expect(slider().value, 3);
    slider().onChangeEnd!(3);
    rebuild(() => saved = 3);
    await tester.pump();
    requests.last.complete();
    await tester.pumpAndSettle();
    expect(slider().value, 3);
    expect(tester.takeException(), isNull);
  });
}
