import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/app/culture_providers.dart';
import 'package:wuwei_dictionary/app/poetry_vocabulary_providers.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/features/culture/poetry_detail_page.dart';
import 'package:wuwei_dictionary/features/data/han_script_converter.dart';
import 'package:wuwei_dictionary/features/domain/culture_content.dart';
import 'package:wuwei_dictionary/features/domain/poetry_item.dart';
import 'package:wuwei_dictionary/features/domain/poetry_vocabulary.dart';

const _poem = PoetryItem(
    id: 'test',
    title: '标题',
    content: '甲乙。',
    author: '',
    dynasty: '',
    form: '',
    style: '',
    theme: '',
    emotion: '',
    shuffleKey: 0,
    sequence: 0,
    searchText: '',
    sourceId: 'test');

void main() {
  for (final failedSource in ['selections', 'vocabulary']) {
    testWidgets(
        '$failedSource failure preserves the poem and retries annotation loading',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var attempts = 0;
      var vocabularyLoads = 0;
      await tester.pumpWidget(ProviderScope(overrides: [
        poetryDetailProvider((id: 'test', fullLibrary: false))
            .overrideWith((ref) async => _poem),
        hanScriptConverterProvider
            .overrideWith((ref) async => const HanScriptConverter.empty()),
        cultureDisplayModeProvider
            .overrideWith((ref) => {CultureDisplayMode.translation}),
        poetryVocabularySelectionsProvider.overrideWith((ref) async {
          if (failedSource == 'selections' && ++attempts == 1) {
            throw StateError('selection failed');
          }
          return PoetryVocabularySelections({});
        }),
        poetryVocabularyProvider.overrideWith((ref) async {
          vocabularyLoads++;
          if (failedSource == 'vocabulary' && ++attempts == 1) {
            throw StateError('lexicon failed');
          }
          return PoetryVocabulary([
            (term: '甲乙', definitions: ['正文释义'])
          ]);
        }),
      ], child: const MaterialApp(home: PoetryDetailPage(id: 'test'))));
      await tester.pumpAndSettle();
      expect(find.text('词汇注释加载失败，点击重试'), findsOneWidget);
      expect(
          find.byWidgetPredicate((widget) =>
              widget is Text &&
              (widget.data ?? widget.textSpan?.toPlainText() ?? '')
                  .replaceAll('\u2060', '')
                  .contains('甲乙。')),
          findsWidgets);
      if (failedSource == 'selections') expect(vocabularyLoads, 0);
      await tester.tap(find.text('词汇注释加载失败，点击重试'));
      await tester.pumpAndSettle();
      expect(find.text('词汇注释加载失败，点击重试'), findsNothing);
      expect(find.textContaining('正文释义', findRichText: true), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}
