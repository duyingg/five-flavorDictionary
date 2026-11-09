import 'package:wuwei_dictionary/app/rhyme_book_providers.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/app/app_routes.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/features/culture/rhyme_books.dart';
import 'package:wuwei_dictionary/features/data/han_script_converter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('six local books cover the complete declared sections', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final books = await container.read(rhymeBooksProvider.future);
    expect(books.map((b) => b.sections.length), [106, 19, 24, 106, 889, 19]);
    expect(books.first.sections.where((s) => s.title.contains('三講')),
        hasLength(1));
    for (final book in books) {
      for (final section in [book.sections.first, book.sections.last]) {
        final json = jsonDecode(await rootBundle.loadString(section.asset));
        expect(json['image'], isNull);
        expect(json['blocks'], isNotEmpty);
      }
    }
  });

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(finder, findsWidgets);
  }

  testWidgets(
      'catalog opens a book, looks up a simplified character and reads it',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final converter = await tester.runAsync(HanScriptConverter.load);
    final router = GoRouter(initialLocation: AppRoutes.rhymeBooks, routes: [
      GoRoute(
          path: AppRoutes.rhymeBooks,
          builder: (_, __) => const RhymeBooksPage()),
      GoRoute(
          path: AppRoutes.rhymeBookPattern,
          builder: (_, state) =>
              RhymeBookPage(id: state.pathParameters['book']!)),
      GoRoute(
          path: AppRoutes.rhymeSectionPattern,
          builder: (_, state) => RhymeBookPage(
              key: ValueKey(state.uri.path),
              id: state.pathParameters['book']!,
              section: int.parse(state.pathParameters['section']!))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(overrides: [
      hanScriptConverterProvider.overrideWith((ref) async => converter!),
    ], child: MaterialApp.router(routerConfig: router)));
    await waitFor(tester, find.text('平水韵'));
    await tester.tap(find.text('平水韵'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '东');
    await tester.pump();
    final entry = find.widgetWithText(ListTile, '一东');
    await waitFor(tester, entry);
    await tester.tap(entry);
    await tester.pump(const Duration(milliseconds: 400));
    await waitFor(tester, find.byType(SelectableText));
    await tester.pumpAndSettle();
    expect(tester.widget<RhymeBookPage>(find.byType(RhymeBookPage)).section, 0);
    await tester.enterText(find.byType(TextField), '不存在的文字');
    await waitFor(tester, find.text('没有匹配文字'));
    expect(find.text('没有匹配文字'), findsOneWidget);
    await tester.tap(find.text('下一节'));
    await tester.pump(const Duration(milliseconds: 400));
    await waitFor(tester, find.byType(SelectableText));
    await tester.pumpAndSettle();
    expect(tester.widget<RhymeBookPage>(find.byType(RhymeBookPage)).section, 1);
    expect(find.text('没有匹配文字'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('invalid section has a readable error', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(
      home: RhymeBookPage(id: 'pingshui', section: -1),
    )));
    await waitFor(tester, find.text('未找到该书或章节'));
    expect(tester.takeException(), isNull);
  });
}
