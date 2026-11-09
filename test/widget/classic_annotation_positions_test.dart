import 'package:wuwei_dictionary/features/domain/culture_repository.dart';
import 'package:wuwei_dictionary/features/domain/culture_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/app/culture_providers.dart';
import 'package:wuwei_dictionary/features/culture/culture_detail_page.dart';
import 'package:wuwei_dictionary/features/data/han_script_converter.dart';

class _Repository implements CultureRepository {
  static const book = CultureItem(
      id: 'test',
      category: CultureCategory.classics,
      title: '定位回归',
      subtitle: '',
      summary: '',
      content: '',
      sourceId: 'test',
      // Deliberately unrelated order and meanings in the legacy book summary.
      notes: '(1) 子：错误的全书首次匹配\n(2) 子贡：旧汇总',
      passages: [
        CulturePassage(original: '子贡问。', translation: '甲', annotations: [
          CultureAnnotation(text: '子贡：第一段人名', term: '子贡', start: 0, end: 2),
        ]),
        CulturePassage(original: '　子曰。', translation: '乙', annotations: [
          CultureAnnotation(text: '子：第二段尊称', term: '子', start: 1, end: 2),
          CultureAnnotation(text: '曰：第二段说', term: '曰', start: 2, end: 3),
        ]),
      ]);
  @override
  Future<CultureItem?> getById(String id) async => book;
  @override
  Future<List<CultureItem>> getByCategory(CultureCategory category) async =>
      [book];
}

void main() {
  testWidgets(
      'reader uses passage bindings, orders markers and keeps compound intact',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides: [
      cultureRepositoryProvider.overrideWithValue(_Repository()),
      hanScriptConverterProvider
          .overrideWith((ref) async => const HanScriptConverter.empty()),
      cultureDisplayModeProvider
          .overrideWith((ref) => {CultureDisplayMode.translation}),
    ], child: const MaterialApp(home: CultureDetailPage(id: 'test'))));
    await tester.pumpAndSettle();
    expect(find.textContaining('错误的全书首次匹配'), findsNothing);
    final paragraphs = tester
        .widgetList<Text>(find.byType(Text))
        .where((text) => text.textSpan != null)
        .map((text) => text.textSpan!.toPlainText())
        .toList();
    final original = paragraphs.firstWhere((text) =>
        text.contains('子贡') && text.contains('问') && !text.contains('：'));
    expect(original, contains('子贡\u2060\ufffc')); // marker after whole compound
    final next = paragraphs.firstWhere((text) =>
        text.contains('子') && text.contains('曰') && !text.contains('：'));
    expect(next, contains('子\u2060\ufffc\u2060曰\u2060\ufffc'));
    final notes = paragraphs
        .where((text) => text.contains('：'))
        .map((text) => text.replaceAll('\u2060', ''))
        .toList();
    expect(notes.length, 3);
    expect(notes[0], contains('① 子贡：第一段人名'));
    expect(notes[1], contains('② 子：第二段尊称'));
    expect(notes[2], contains('③ 曰：第二段说'));
    expect(tester.takeException(), isNull);
  });
}
