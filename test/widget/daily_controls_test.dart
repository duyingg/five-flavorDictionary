import 'package:wuwei_dictionary/features/domain/daily_word_repository.dart';
import 'package:wuwei_dictionary/features/domain/daily_content_repository.dart';
import 'package:wuwei_dictionary/features/domain/daily_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/features/data/word_repository.dart';
import 'package:wuwei_dictionary/features/data/han_script_converter.dart';
import 'package:wuwei_dictionary/features/data/preferences_store.dart';
import 'package:wuwei_dictionary/features/data/legacy_preferences.dart';
import 'package:wuwei_dictionary/features/home/home_page.dart';
import 'package:wuwei_dictionary/features/profile/profile_pages.dart';

class _DailyRepository implements DailyContentRepository {
  @override
  Future<List<DailyContent>> getByType(DailyContentType type) async => [
        DailyContent(
          id: type.name,
          type: type,
          title: type == DailyContentType.verse ? '今日诗句' : '今日词语',
          summary: '今日内容',
          sourceId: 'test',
        ),
      ];
}

class _DailyWords implements DailyWordRepository {
  _DailyWords(this.catalog);
  final DailyWordCatalog catalog;
  @override
  Future<DailyWordCatalog> dailyCatalog() async => catalog;
}

void main() {
  late _DailyWords words;
  setUpAll(() async {
    words = _DailyWords(await AssetWordRepository().dailyCatalog());
  });
  const transactions =
      MethodChannel('com.duyingg.fiveflavordictionary/preference_transactions');
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(transactions, (_) async => null));
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(transactions, null));
  testWidgets('首页可直接切换每日内容类型并保存偏好', (tester) async {
    SharedPreferences.setMockInitialValues({
      PreferencesKeys.bundledSkinsSeeded: true,
      PreferencesKeys.keepHistory: false,
      PreferencesKeys.dailyType: DailyContentType.word.name,
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dailyWordRepositoryProvider.overrideWithValue(words),
          hanScriptConverterProvider
              .overrideWith((ref) async => const HanScriptConverter.empty()),
          dailyContentRepositoryProvider.overrideWithValue(_DailyRepository()),
        ],
        child: const MaterialApp(home: Scaffold(body: HomePage())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('每日词语'), findsOneWidget);

    await tester.tap(find.text('每日词语'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('每日诗句').last);
    await tester.pumpAndSettle();

    expect(find.text('每日诗句'), findsOneWidget);
    expect(
      (await PreferencesStore().loadSettings()).dailyContentType.name,
      DailyContentType.verse.name,
    );
  });

  testWidgets('查询历史顶部按钮确认后清空全部记录', (tester) async {
    SharedPreferences.setMockInitialValues({
      PreferencesKeys.bundledSkinsSeeded: true,
      PreferencesKeys.searchHistory: ['天地', '玄黄'],
    });
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SearchHistoryPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('天地'), findsOneWidget);
    expect(find.text('刚刚查询过'), findsOneWidget);
    expect(find.textContaining('最近优先'), findsNothing);

    await tester.tap(find.text('清空'));
    await tester.pumpAndSettle();
    expect(find.text('清空全部查询历史？'), findsOneWidget);
    await tester.tap(find.text('清空').last);
    await tester.pumpAndSettle();

    expect(find.text('暂无查询历史'), findsOneWidget);
    expect(
      await PreferencesStore().loadSearchHistory(),
      isEmpty,
    );
  });
}
