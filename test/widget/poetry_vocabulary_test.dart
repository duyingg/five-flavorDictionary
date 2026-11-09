import 'package:wuwei_dictionary/features/domain/poetry_item.dart';
import 'package:wuwei_dictionary/features/domain/culture_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/app/app_routes.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/app/culture_providers.dart';
import 'package:wuwei_dictionary/app/router.dart';
import 'package:wuwei_dictionary/features/culture/poetry_browser.dart';
import 'package:wuwei_dictionary/features/culture/poetry_detail_page.dart';
import 'package:wuwei_dictionary/features/domain/poetry_query.dart';
import 'package:wuwei_dictionary/features/data/poetry_repository.dart';
import 'package:wuwei_dictionary/features/data/han_script_converter.dart';
import 'package:wuwei_dictionary/features/domain/poetry_vocabulary.dart';
import 'package:wuwei_dictionary/app/poetry_vocabulary_providers.dart';
import 'package:wuwei_dictionary/features/learning/poetry_vocabulary_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('literal matching resolves containment, crossing, and repeated hits',
      () {
    final vocabulary = PoetryVocabulary([
      (term: '甲乙丙', definitions: ['父项']),
      (term: '甲乙', definitions: ['子项']),
      (term: '乙丙', definitions: ['另一个子项']),
      (term: '丁戊', definitions: ['第一义', '第二义']),
      (term: '戊己', definitions: ['交叉项']),
      (term: '𠮷', definitions: ['单字']),
      (term: '《𠮷》', definitions: ['有书名号的单字']),
      (term: '山山', definitions: ['叠词']),
    ]);
    final hits = vocabulary.match(['甲乙丙，丁戊己。', '𠮷丁戊丁戊'], title: '丁戊');
    expect(hits.map((hit) => hit.entry.term), ['甲乙丙', '丁戊']);
    expect(hits.last.start, 2);
    expect(hits.last.entry.definitions, ['第一义', '第二义']);
    expect(vocabulary.match(['丁戊己']), isEmpty);
    expect(vocabulary.match(['甲乙丙'], title: '甲乙丙'), hasLength(1));
    expect(vocabulary.match([], title: '丁戊').single.line, -1);
    expect(vocabulary.match(['山山山']).single.start, 0);
    expect(vocabulary.match(['𠮷'], title: '《𠮷》'), isEmpty);
    expect(vocabulary.entries.any((entry) => entry.term == '𠮷'), isTrue);
  });

  testWidgets('the initial poetry list includes works without a translation',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(overrides: [
      hanScriptConverterProvider
          .overrideWith((_) async => const HanScriptConverter.empty()),
    ]);
    addTearDown(container.dispose);
    final catalog = (await tester
        .runAsync(() => container.read(poetryRepositoryProvider).catalog()))!;
    final selection = catalog.select(const PoetryQuery());
    final poem = List.generate(4, selection.itemAt)
        .firstWhere((item) => item.translation.isEmpty);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: PoetryBrowser())),
    ));
    await _waitFor(tester, find.text(poem.title));
    expect(tester.takeException(), isNull);
  });

  test('packaged selections bind only the requested poem and edition',
      () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final selections =
        await container.read(poetryVocabularySelectionsProvider.future);
    final repository = container.read(poetryRepositoryProvider);
    final poem = (await repository.getById('poetry-24ac1958-0'))!;
    final selected = selections.forPoem(poem)!;
    expect(selected.map((entry) => entry.term),
        ['西陸', '南冠', '玄鬢', '白頭吟', '露重、風多', '高潔', '予']);
    final changed = PoetryItem(
        id: poem.id,
        title: poem.title,
        author: poem.author,
        dynasty: poem.dynasty,
        form: poem.form,
        style: poem.style,
        theme: poem.theme,
        emotion: poem.emotion,
        shuffleKey: poem.shuffleKey,
        sequence: poem.sequence,
        searchText: poem.searchText,
        sourceId: poem.sourceId,
        content: '${poem.content}。');
    expect(selections.forPoem(changed), isEmpty);
    final fallingPlum =
        (await repository.getById('poetry-2c35c503-1609', fullLibrary: true))!;
    final fluteTune =
        (await repository.getById('poetry-7b83f49d-2948', fullLibrary: true))!;
    expect(
        selections
            .forPoem(fallingPlum)!
            .singleWhere((entry) => entry.term == '落梅')
            .definitions,
        ['梅花飘落']);
    expect(
        selections
            .forPoem(fluteTune)!
            .singleWhere((entry) => entry.term == '落梅')
            .definitions,
        ['笛曲《梅花落》的简称']);
    final other =
        (await repository.getById('poetry-5f926a8e-10000', fullLibrary: true))!;
    expect(selections.forPoem(other), isNull);
    final vocabulary = await container.read(poetryVocabularyProvider.future);
    expect(vocabulary.entries.length, greaterThan(41000));
    expect(vocabulary.entries.any((entry) => entry.definitions.length > 1),
        isTrue);
    for (final query in ['南', 'nán guān', 'nan2guan1', 'nan guan', 'nanguan']) {
      expect(vocabulary.search({query}).map((entry) => entry.term),
          contains('南冠'));
    }
    expect(vocabulary.search({'jun4tu4'}).map((entry) => entry.term),
        contains('㕙兔'));
    expect(
        vocabulary.search({'𧹁'}).map((entry) => entry.term), contains('屈𧹁猛'));
  });

  testWidgets('learning module searches and displays all senses',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    appRouter.go(AppRoutes.learning);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        hanScriptConverterProvider
            .overrideWith((_) async => const HanScriptConverter.empty()),
        poetryVocabularyProvider.overrideWith((_) async => PoetryVocabulary([
              (term: '南冠', definitions: ['第一义', '第二义']),
              (term: '冠冕', definitions: ['其他词目']),
              for (var i = 0; i < 30; i++)
                (term: '示例$i', definitions: ['用于验证滚动']),
            ], pinyin: const {
              '南冠': ['nán guān']
            })),
      ],
      child: MaterialApp.router(routerConfig: appRouter),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('古诗文词汇'));
    await tester.pumpAndSettle();
    expect(find.byType(PoetryVocabularyPage), findsOneWidget);
    final field = find.byType(TextField);
    final list = find.byType(CustomScrollView);
    await tester.drag(list, const Offset(0, -480));
    await tester.pumpAndSettle();
    expect(field.hitTestable(), findsNothing);
    await tester.drag(list, const Offset(0, 170));
    await tester.pumpAndSettle();
    expect(field.hitTestable(), findsOneWidget);
    await tester.enterText(find.byType(TextField), '南冠');
    await tester.pumpAndSettle();
    expect(find.text('第一义'), findsOneWidget);
    expect(find.text('第二义'), findsOneWidget);
    expect(find.text('冠冕'), findsNothing);
    await tester.enterText(field, 'nan2 guan1');
    await tester.pumpAndSettle();
    expect(find.text('南冠'), findsOneWidget);
    expect(find.text('第二义'), findsOneWidget);
  });

  testWidgets('the poetry reader shows selected terms from the shipped asset',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(overrides: [
      hanScriptConverterProvider
          .overrideWith((_) async => const HanScriptConverter.empty()),
      cultureDisplayModeProvider
          .overrideWith((_) => {CultureDisplayMode.translation}),
    ]);
    addTearDown(container.dispose);
    await tester.runAsync(() async {
      await container.read(poetryVocabularySelectionsProvider.future);
      await container
          .read(poetryRepositoryProvider)
          .getById('poetry-24ac1958-0');
    });
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: PoetryDetailPage(id: 'poetry-24ac1958-0')),
    ));
    await _waitFor(tester, _note('西陸'));
    expect(_note('寫作背景'), findsNothing);
  });

  testWidgets('an uncurated poem shows one entry with every surviving sense',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(overrides: [
      poetryRepositoryProvider.overrideWithValue(_ExamplePoetryRepository()),
      hanScriptConverterProvider
          .overrideWith((_) async => const HanScriptConverter.empty()),
      cultureDisplayModeProvider
          .overrideWith((_) => {CultureDisplayMode.translation}),
      poetryVocabularyProvider.overrideWith((_) async => PoetryVocabulary([
            (term: '甲乙丙', definitions: ['长词']),
            (term: '甲乙', definitions: ['短词']),
            (term: '丁戊', definitions: ['交叉一']),
            (term: '戊己', definitions: ['交叉二']),
            (term: '庚辛', definitions: ['义项一', '义项二']),
            (term: '壬', definitions: ['不应显示的单字注']),
          ])),
    ]);
    addTearDown(container.dispose);
    await tester.runAsync(
        () => container.read(poetryVocabularySelectionsProvider.future));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: PoetryDetailPage(id: 'example')),
    ));
    await _waitFor(tester, find.textContaining('义项二'));
    expect(_note('庚辛'), findsOneWidget);
    expect(find.textContaining('义项一'), findsOneWidget);
    expect(find.textContaining('长词'), findsOneWidget);
    expect(find.textContaining('短词'), findsNothing);
    expect(find.textContaining('交叉'), findsNothing);
    expect(find.textContaining('不应显示的单字注'), findsNothing);
  });
}

Finder _note(String term) => find.byWidgetPredicate((widget) {
      if (widget is! Text) return false;
      final text = widget.textSpan?.toPlainText().replaceAll('\u2060', '');
      return text?.contains('$term：') ?? false;
    });

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pump(const Duration(milliseconds: 30));
  }
  expect(finder, findsWidgets);
}

class _ExamplePoetryRepository extends AssetPoetryRepository {
  @override
  Future<PoetryItem?> getById(String id, {bool fullLibrary = false}) async =>
      const PoetryItem(
        id: 'example',
        title: '示例',
        author: '',
        dynasty: '',
        form: '',
        style: '',
        theme: '',
        emotion: '',
        shuffleKey: 0,
        sequence: 0,
        searchText: '',
        sourceId: '',
        content: '甲乙丙，丁戊己。\n庚辛庚辛壬。',
      );
}
