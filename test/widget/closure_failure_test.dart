import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/app/rhyme_book_providers.dart';
import 'package:wuwei_dictionary/app/storage_providers.dart';
import 'package:wuwei_dictionary/features/culture/rhyme_books.dart';
import 'package:wuwei_dictionary/features/data/han_script_converter.dart';
import 'package:wuwei_dictionary/features/data/preferences_store.dart';
import 'package:wuwei_dictionary/features/domain/rhyme_book.dart';
import 'package:wuwei_dictionary/features/profile/search_history_page.dart';

class _RhymeBooks implements RhymeBookRepository {
  bool failSection = false;
  int loads = 0;
  Completer<List<RhymeBlock>>? pending;
  @override
  Future<List<RhymeBook>> books() async => [
        RhymeBook(
            id: 'test',
            title: '测试韵书',
            summary: '',
            source: '',
            version: '',
            license: '',
            sections: [const RhymeSection('第一节', 'test-section', '', '')])
      ];
  @override
  Future<List<RhymeBlock>> section(String asset) async {
    loads++;
    if (failSection && loads == 1) throw const FormatException('bad section');
    if (pending != null) return pending!.future;
    return [RhymeBlock(kind: RhymeBlockKind.body, text: '甲乙原文')];
  }
}

class _History extends PreferencesStore {
  int calls = 0;
  @override
  Future<List<String>> loadSearchHistory() async {
    if (++calls == 1) throw StateError('read failed');
    return ['', '学'];
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final resource in ['section', 'converter']) {
    testWidgets(
        'rhyme $resource failure retries without disguising it as empty results',
        (tester) async {
      final repository = _RhymeBooks()..failSection = resource == 'section';
      var conversions = 0;
      await tester.pumpWidget(ProviderScope(
          overrides: [
            rhymeBookRepositoryProvider.overrideWithValue(repository),
            hanScriptConverterProvider.overrideWith((ref) async {
              if (++conversions == 1 && resource == 'converter') {
                throw StateError('converter failed');
              }
              return const HanScriptConverter.empty();
            }),
          ],
          child:
              const MaterialApp(home: RhymeBookPage(id: 'test', section: 0))));
      await tester.pumpAndSettle();
      expect(find.text('韵书加载失败'), findsOneWidget);
      expect(find.text('没有匹配文字'), findsNothing);
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('甲乙原文'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
      'typing during a section load keeps input and only publishes the newest query',
      (tester) async {
    final repository = _RhymeBooks()..pending = Completer<List<RhymeBlock>>();
    await tester.pumpWidget(ProviderScope(overrides: [
      rhymeBookRepositoryProvider.overrideWithValue(repository),
      hanScriptConverterProvider
          .overrideWith((ref) async => const HanScriptConverter.empty()),
    ], child: const MaterialApp(home: RhymeBookPage(id: 'test', section: 0))));
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.byType(TextField), '甲');
    await tester.pump();
    await tester.enterText(find.byType(TextField), '乙');
    await tester.pump();
    repository.pending!.complete([
      RhymeBlock(kind: RhymeBlockKind.body, text: '甲的正文'),
      RhymeBlock(kind: RhymeBlockKind.body, text: '乙的正文'),
    ]);
    await tester.pumpAndSettle();
    expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text, '乙');
    expect(find.text('乙的正文'), findsOneWidget);
    expect(find.text('甲的正文'), findsNothing);
    expect(repository.loads, 1);
    expect(tester.takeException(), isNull);
  });
  testWidgets('history first-read error can be retried from the page',
      (tester) async {
    final store = _History();
    await tester.pumpWidget(ProviderScope(overrides: [
      preferencesStoreProvider.overrideWithValue(store),
    ], child: const MaterialApp(home: SearchHistoryPage())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查询历史读取失败，点击重试'));
    await tester.pumpAndSettle();
    expect(store.calls, 2);
    expect(
        find.byWidgetPredicate((widget) =>
            widget is ListTile &&
            widget.title is Text &&
            (widget.title as Text).data == '学'),
        findsOneWidget);
    expect(find.widgetWithText(ListTile, '空白历史记录'), findsOneWidget);
    expect(
        tester.widget<ListTile>(find.widgetWithText(ListTile, '空白历史记录')).onTap,
        isNull);
    expect(tester.takeException(), isNull);
  });
}
