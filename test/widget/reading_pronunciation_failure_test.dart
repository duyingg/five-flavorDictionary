import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/app/culture_reading_providers.dart';
import 'package:wuwei_dictionary/app/learning_providers.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/features/culture/application/passage_reading_session.dart';
import 'package:wuwei_dictionary/features/culture/culture_passage_reader.dart';
import 'package:wuwei_dictionary/features/culture/reading/culture_original_text.dart';
import 'package:wuwei_dictionary/features/data/han_script_converter.dart';
import 'package:wuwei_dictionary/features/domain/culture_content.dart';

void main() {
  testWidgets(
      'passage reader retries its failed session and releases it on exit',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    const item = CultureItem(
        id: 'retry',
        category: CultureCategory.classics,
        title: '测试典籍',
        subtitle: '',
        summary: '',
        content: '',
        sourceId: 'test',
        passages: [CulturePassage(original: '甲', translation: '')]);
    var attempts = 0;
    final session = PassageReadingSession(['甲'], (text) async {
      if (++attempts == 1) throw StateError('temporary failure');
      return ['jiǎ'];
    });
    await tester.pumpWidget(ProviderScope(
        overrides: [
          hanScriptConverterProvider
              .overrideWith((ref) async => const HanScriptConverter.empty()),
          passageReadingsProvider(item).overrideWith((ref) {
            ref.onDispose(session.dispose);
            return session;
          }),
        ],
        child: const MaterialApp(
            home: Scaffold(
                body: CulturePassageReader(
                    item: item, showPinyin: true, showTranslation: false)))));
    await tester.pumpAndSettle();
    expect(find.text('读音加载失败，点击重试'), findsOneWidget);
    expect(find.textContaining('甲', findRichText: true), findsOneWidget);
    await tester.tap(find.text('读音加载失败，点击重试'));
    await tester.pumpAndSettle();
    expect(find.text('jiǎ'), findsOneWidget);
    expect(attempts, 2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(() => session.reading(0), throwsStateError);
  });

  testWidgets(
      'invalid passage bindings display a retry state without crashing the page',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    const item = CultureItem(
        id: 'invalid',
        category: CultureCategory.classics,
        title: '测试典籍',
        subtitle: '',
        summary: '',
        content: '',
        sourceId: 'test',
        passages: [
          CulturePassage(original: '甲', translation: '', annotations: [
            CultureAnnotation(text: '越界', start: 0, end: 5),
          ])
        ]);
    await tester.pumpWidget(ProviderScope(
        overrides: [
          hanScriptConverterProvider
              .overrideWith((ref) async => const HanScriptConverter.empty()),
        ],
        child: const MaterialApp(
            home: Scaffold(
                body: CulturePassageReader(
                    item: item, showPinyin: false, showTranslation: false)))));
    await tester.pumpAndSettle();
    expect(find.text('阅读文档加载失败，点击重试'), findsOneWidget);
    await tester.tap(find.text('阅读文档加载失败，点击重试'));
    await tester.pumpAndSettle();
    expect(find.text('阅读文档加载失败，点击重试'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'pronunciation failure preserves the original and retries explicitly',
      (tester) async {
    var attempts = 0;
    await tester.pumpWidget(ProviderScope(
        overrides: [
          contextualPinyinProvider('甲').overrideWith((ref) async {
            if (++attempts == 1) throw StateError('resource unavailable');
            return ['jiǎ'];
          }),
        ],
        child: const MaterialApp(
            home: Scaffold(
                body: CultureOriginalText(text: '甲', showPinyin: true)))));
    await tester.pumpAndSettle();
    expect(find.textContaining('甲', findRichText: true), findsOneWidget);
    expect(find.text('读音加载失败，点击重试'), findsOneWidget);
    expect(attempts, 1);
    await tester.tap(find.text('读音加载失败，点击重试'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('jiǎ'), findsOneWidget);
    expect(find.text('甲'), findsOneWidget);
    expect(find.text('读音加载失败，点击重试'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
