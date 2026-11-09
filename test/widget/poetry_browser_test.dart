import 'package:wuwei_dictionary/features/domain/poetry_repository.dart';
import 'package:wuwei_dictionary/features/data/codecs/poetry_vocabulary_codec.dart';
import 'package:wuwei_dictionary/features/domain/poetry_item.dart';
import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/app/app_routes.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/features/culture/poetry_browser.dart';
import 'package:wuwei_dictionary/features/culture/poetry_detail_page.dart';
import 'package:wuwei_dictionary/features/data/poetry_binary_codec.dart';
import 'package:wuwei_dictionary/features/data/han_script_converter.dart';
import 'package:wuwei_dictionary/features/data/legacy_preferences.dart';
import 'package:wuwei_dictionary/features/domain/poetry_vocabulary.dart';
import 'package:wuwei_dictionary/app/poetry_vocabulary_providers.dart';

class _SinglePoetryRepository implements PoetryRepository {
  const _SinglePoetryRepository(this.item);

  final PoetryItem item;

  @override
  Future<PoetryCatalog> catalog({bool fullLibrary = false}) async =>
      _emptyPoetryCatalog();

  @override
  Future<PoetryItem?> getById(String id, {bool fullLibrary = false}) async =>
      id == item.id ? item : null;
}

PoetryCatalog _emptyPoetryCatalog() {
  final bytes = Uint8List(24);
  bytes.setRange(
      0, PoetryBinaryCodec.signature.length, PoetryBinaryCodec.signature);
  // item count, shared-string count, sole record offset and index count are 0.
  return PoetryBinaryCodec.open(ByteData.sublistView(bytes));
}

Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int attempts = 40,
}) async {
  for (var attempt = 0;
      attempt < attempts && finder.evaluate().isEmpty;
      attempt++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
  expect(finder, findsWidgets);
}

void main() {
  const transactions =
      MethodChannel('com.duyingg.fiveflavordictionary/preference_transactions');
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(transactions, (_) async => null));
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(transactions, null));
  setUp(() => SharedPreferences.setMockInitialValues({
        PreferencesKeys.bundledSkinsSeeded: true,
      }));

  testWidgets('标准诗词库搜索无结果时末尾功能条目完整显示并跳转', (tester) async {
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => const Scaffold(body: PoetryBrowser()),
      ),
      GoRoute(
        path: AppRoutes.settingsData,
        builder: (_, __) => Scaffold(
          appBar: AppBar(title: const Text('更改诗词库')),
          body: const Text('可切换诗词库'),
        ),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        poetryVocabularySelectionsProvider.overrideWith((_) async =>
            PoetryVocabularyCodec.selections(
                Uint8List.fromList(gzip.encode(utf8.encode('{}'))))),
        poetryVocabularyProvider.overrideWith((_) async => PoetryVocabulary([
              (term: '雎鸠', definitions: ['一种水鸟。']),
              (term: '第一句', definitions: ['第一注。']),
              (term: '第二句', definitions: ['第二注。']),
            ])),
        poetryRepositoryProvider.overrideWithValue(
          const _SinglePoetryRepository(
            PoetryItem(
              id: '',
              title: '',
              author: '',
              dynasty: '',
              form: '',
              style: '',
              theme: '',
              emotion: '',
              content: '',
              shuffleKey: 0,
              sequence: 0,
              searchText: '',
              sourceId: 'test',
            ),
          ),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 2)),
    );
    await tester.pump();

    await pumpUntilFound(tester, find.byType(TextField));

    await tester.enterText(find.byType(TextField), '绝不存在的诗词检索条件');
    await pumpUntilFound(tester, find.text('没有找到目标诗?'));

    final title = tester.widget<Text>(find.text('没有找到目标诗?'));
    final content = tester.widget<Text>(find.text('试试导入全部诗词库'));
    expect(title.maxLines, isNull);
    expect(title.overflow, isNull);
    expect(content.maxLines, isNull);
    expect(content.overflow, isNull);

    await tester.tap(find.text('没有找到目标诗?'));
    await tester.pumpAndSettle();
    expect(find.text('更改诗词库'), findsOneWidget);
    expect(find.text('可切换诗词库'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('诗词原文始终显示且注释翻译可以同时开启', (tester) async {
    const item = PoetryItem(
      id: 'poetry-test-1',
      title: '关雎',
      author: '佚名',
      dynasty: '先秦',
      form: '诗',
      style: '其他',
      theme: '爱情闺怨',
      emotion: '其他',
      content: '关关雎鸠，在河之洲。\n窈窕淑女，君子好逑。',
      notes: '雎鸠：一种水鸟。',
      translation: '雎鸠关关和鸣，相伴在河中小洲。',
      appreciation: '',
      shuffleKey: 1,
      sequence: 1,
      searchText: '关雎佚名关关雎鸠',
      sourceId: 'test',
    );
    const converter = HanScriptConverter.empty();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          poetryVocabularySelectionsProvider.overrideWith((_) async =>
              PoetryVocabularyCodec.selections(
                  Uint8List.fromList(gzip.encode(utf8.encode('{}'))))),
          poetryVocabularyProvider.overrideWith((_) async => PoetryVocabulary([
                (term: '雎鸠', definitions: ['一种水鸟。']),
                (term: '第一句', definitions: ['第一注。']),
                (term: '第二句', definitions: ['第二注。']),
              ])),
          poetryRepositoryProvider.overrideWithValue(
            const _SinglePoetryRepository(item),
          ),
          hanScriptConverterProvider.overrideWith(
            (ref) => Future.value(converter),
          ),
        ],
        child: MaterialApp(home: PoetryDetailPage(id: item.id)),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 2)),
    );
    await tester.pump();
    await pumpUntilFound(tester, find.textContaining('关关雎鸠'));

    final favorite = find.byTooltip('收藏诗词');
    expect(favorite, findsOneWidget);
    expect(
      find.descendant(of: find.byType(AppBar), matching: favorite),
      findsNothing,
    );
    final titlePosition = tester.getTopLeft(find.text('关雎'));
    final favoritePosition = tester.getTopLeft(favorite);
    expect(favoritePosition.dx, greaterThan(titlePosition.dx));
    expect((favoritePosition.dy - titlePosition.dy).abs(), lessThan(45));
    await tester.tap(favorite);
    await tester.pump();
    expect(find.text('收藏成功'), findsOneWidget);
    expect(find.byTooltip('取消收藏诗词'), findsOneWidget);

    await tester.tap(find.text('翻译'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('注释'));
    await tester.pumpAndSettle();

    expect(find.textContaining('关关雎鸠'), findsWidgets);
    expect(find.text('注释'), findsWidgets);
    expect(find.text('翻译'), findsWidgets);
    expect(
      find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.textContaining('雎鸠'),
      ),
      findsWidgets,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('诗词分屏分别显示对应注释与逐行译文', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const item = PoetryItem(
      id: 'poetry-parallel',
      title: '测试诗',
      author: '作者',
      dynasty: '唐',
      form: '诗',
      style: '',
      theme: '',
      emotion: '',
      content: '第一句。\n第二句。',
      notes: '第一注。\n第二注。',
      translation: '第一译。\n第二译。',
      shuffleKey: 1,
      sequence: 1,
      searchText: '',
      sourceId: 'test',
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        poetryVocabularySelectionsProvider.overrideWith((_) async =>
            PoetryVocabularyCodec.selections(
                Uint8List.fromList(gzip.encode(utf8.encode('{}'))))),
        poetryVocabularyProvider.overrideWith((_) async => PoetryVocabulary([
              (term: '雎鸠', definitions: ['一种水鸟。']),
              (term: '第一句', definitions: ['第一注。']),
              (term: '第二句', definitions: ['第二注。']),
            ])),
        poetryRepositoryProvider
            .overrideWithValue(const _SinglePoetryRepository(item)),
        hanScriptConverterProvider.overrideWith(
          (ref) => Future.value(const HanScriptConverter.empty()),
        ),
      ],
      child: const MaterialApp(home: PoetryDetailPage(id: 'poetry-parallel')),
    ));
    await pumpUntilFound(tester, find.textContaining('第一句'));
    await tester.tap(find.text('翻译'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('注释'));
    await tester.pumpAndSettle();
    expect(find.textContaining('第一注'), findsOneWidget);
    expect(find.textContaining('第二注'), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, '译文'));
    await tester.pumpAndSettle();
    expect(find.textContaining('第一译'), findsOneWidget);
    expect(find.textContaining('第二译'), findsOneWidget);
    expect(find.textContaining('第一句'), findsWidgets);
    expect(tester.getTopLeft(find.textContaining('第一译')).dy,
        lessThan(tester.getTopLeft(find.textContaining('第二译')).dy));
  });
}
