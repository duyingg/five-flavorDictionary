import 'package:wuwei_dictionary/features/domain/word_entry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/features/domain/word_repository.dart';
import 'package:wuwei_dictionary/features/domain/classical_lookup.dart';
import 'package:wuwei_dictionary/features/learning/classical_dictionary_page.dart';

class _Words implements WordRepository {
  @override
  Future<WordEntry?> findExact(String word) async => word == '无为'
      ? const WordEntry(word: '无为', pinyin: 'wú wéi', definition: '顺应事物的自然变化。')
      : null;
}

class _Classics implements ClassicalLookupRepository {
  @override
  Future<ClassicalSearchResult> search(String query) async =>
      ClassicalSearchResult(
        bookCount: 2,
        matches: [
          const ClassicalExample(
              bookId: 'laozi',
              title: '老子',
              heading: '',
              original: '为无为，事无事。',
              translation: '顺应自然。')
        ],
      );
}

void main() {
  testWidgets('文言文字典查询离线释义与典籍原文', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(ProviderScope(
      overrides: [
        wordRepositoryProvider.overrideWithValue(_Words()),
        classicalLookupRepositoryProvider.overrideWithValue(_Classics())
      ],
      child: const MaterialApp(home: ClassicalDictionaryPage()),
    ));

    await tester.tap(find.widgetWithText(ActionChip, '无为'));
    for (var i = 0; i < 60 && find.text('顺应事物的自然变化。').evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('顺应事物的自然变化。'), findsOneWidget);
    expect(find.text('典籍用例'), findsOneWidget);
    expect(find.byType(Card), findsWidgets);
    expect(find.text('本机文献中未找到相同字词。'), findsNothing);
    expect(find.textContaining('从 2 部本机文献'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '無為');
    await tester.tap(find.widgetWithText(FilledButton, '查询'));
    await tester.pump();
    for (var i = 0; i < 60 && find.byType(Card).evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(Card), findsWidgets);
    expect(find.text('本机文献中未找到相同字词。'), findsNothing);
  });
}
