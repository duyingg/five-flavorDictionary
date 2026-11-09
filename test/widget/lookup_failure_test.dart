import 'package:wuwei_dictionary/features/domain/word_entry.dart';
import 'package:wuwei_dictionary/features/domain/dictionary_entry.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/app/storage_providers.dart';
import 'package:wuwei_dictionary/features/data/preferences_store.dart';
import 'package:wuwei_dictionary/features/data/legacy_preferences.dart';
import 'package:wuwei_dictionary/features/domain/dictionary_repository.dart';
import 'package:wuwei_dictionary/features/domain/word_repository.dart';
import 'package:wuwei_dictionary/features/dictionary/dictionary_pages.dart';
import 'package:wuwei_dictionary/features/dictionary/word_detail_page.dart';
import 'package:wuwei_dictionary/features/index_search/index_search_page.dart';
import 'package:wuwei_dictionary/features/floating_search/floating_detail_page.dart';

ChineseEntry entry(String character) => ChineseEntry(
    character: character,
    pinyin: const ['zi'],
    radical: '一',
    strokeCount: 1,
    structure: '独体',
    unicode: character.runes.first.toRadixString(16),
    senses: [ChineseSense(definition: '$character 的释义', examples: const [])],
    sourceId: 'test');

class _Dictionary implements DictionaryRepository {
  _Dictionary(this.find);
  final Future<ChineseEntry?> Function(String) find;
  @override
  Future<ChineseEntry?> findExactCharacter(String character) => find(character);
  @override
  Future<List<ChineseEntry>> all() async => [];
  @override
  Future<Map<String, String>> primaryPinyinFor(
          Iterable<String> characters) async =>
      {};
}

class _Words implements WordRepository {
  @override
  Future<WordEntry?> findExact(String word) async =>
      throw StateError('word read failed');
}

class _EmptyWords implements WordRepository {
  int attempts = 0;
  @override
  Future<WordEntry?> findExact(String word) async {
    if (++attempts == 1) throw StateError('word read failed');
    return null;
  }
}

class _IndexDictionary extends _Dictionary {
  _IndexDictionary() : super((value) async => entry(value));
  int attempts = 0;
  @override
  Future<List<ChineseEntry>> all() async {
    if (++attempts == 1) throw StateError('index unavailable');
    return [entry('甲')];
  }
}

class _HistoryFailure extends PreferencesStore {
  @override
  Future<List<String>> addSearchHistory(String value,
          {bool respectGlobalPreference = true}) async =>
      throw StateError('history write failed');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(
      {PreferencesKeys.bundledSkinsSeeded: true}));

  testWidgets('floating route replacement ignores old lookup and old history',
      (tester) async {
    final old = Completer<ChineseEntry?>();
    final repository = _Dictionary(
        (value) => value == '甲' ? old.future : Future.value(entry(value)));
    Widget screen(String value) => ProviderScope(overrides: [
          dictionaryRepositoryProvider.overrideWithValue(repository),
        ], child: MaterialApp(home: FloatingDetailPage(value: value)));
    await tester.pumpWidget(screen('甲'));
    await tester.pumpWidget(screen('乙'));
    await tester.pumpAndSettle();
    old.complete(entry('甲'));
    await tester.pumpAndSettle();
    expect(find.textContaining('乙 的释义'), findsWidgets);
    expect(find.textContaining('甲 的释义'), findsNothing);
    expect(await PreferencesStore().loadSearchHistory(), ['乙']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('floating phrase retry preserves distinct-character result order',
      (tester) async {
    final words = _EmptyWords();
    final characters = <String>[];
    await tester.pumpWidget(ProviderScope(overrides: [
      wordRepositoryProvider.overrideWithValue(words),
      dictionaryRepositoryProvider.overrideWithValue(_Dictionary((value) async {
        characters.add(value);
        return value == '甲' ? entry(value) : null;
      })),
    ], child: const MaterialApp(home: FloatingDetailPage(value: '甲乙甲'))));
    await tester.pumpAndSettle();
    expect(find.text('读取失败，点击重试'), findsOneWidget);
    await tester.tap(find.text('读取失败，点击重试'));
    await tester.pumpAndSettle();
    expect(characters, ['甲', '乙', '甲', '乙']);
    expect(find.textContaining('甲 的释义'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('乙：暂未收录'), 200);
    expect(find.text('乙：暂未收录'), findsOneWidget);
    expect(await PreferencesStore().loadSearchHistory(), ['甲乙甲']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('floating history errors are visible without hiding definitions',
      (tester) async {
    await tester.pumpWidget(ProviderScope(overrides: [
      dictionaryRepositoryProvider
          .overrideWithValue(_Dictionary((value) async => entry(value))),
      preferencesStoreProvider.overrideWithValue(_HistoryFailure()),
    ], child: const MaterialApp(home: FloatingDetailPage(value: '甲'))));
    await tester.pumpAndSettle();
    expect(find.textContaining('甲 的释义'), findsWidgets);
    expect(find.text('历史记录保存失败，点击重试'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('index initialization can retry without reopening the screen',
      (tester) async {
    final repository = _IndexDictionary();
    await tester.pumpWidget(ProviderScope(
        overrides: [
          dictionaryRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(
            home: IndexSearchPage(type: IndexSearchType.pinyin))));
    await tester.pumpAndSettle();
    expect(find.text('索引加载失败'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(repository.attempts, 2);
    expect(find.text('索引加载失败'), findsNothing);
    await tester.tap(find.widgetWithText(ActionChip, 'zi'));
    await tester.pumpAndSettle();
    expect(find.text('甲'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'character read failure is distinct from absence and retry recovers',
      (tester) async {
    var attempts = 0;
    await tester.pumpWidget(ProviderScope(overrides: [
      dictionaryRepositoryProvider.overrideWithValue(_Dictionary((value) async {
        if (++attempts == 1) throw StateError('read failed');
        return entry(value);
      })),
    ], child: const MaterialApp(home: CharacterDetailPage(value: '甲'))));
    await tester.pumpAndSettle();
    expect(find.text('汉字加载失败，点击重试'), findsOneWidget);
    expect(find.text('未找到该字'), findsNothing);
    expect(await PreferencesStore().loadSearchHistory(), isEmpty);
    await tester.tap(find.text('汉字加载失败，点击重试'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('甲 的释义'), 200);
    expect(find.textContaining('甲 的释义'), findsWidgets);
    expect(await PreferencesStore().loadSearchHistory(), ['甲']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('history storage failure leaves a successful lookup usable',
      (tester) async {
    await tester.pumpWidget(ProviderScope(overrides: [
      dictionaryRepositoryProvider
          .overrideWithValue(_Dictionary((value) async => entry(value))),
      preferencesStoreProvider.overrideWithValue(_HistoryFailure()),
    ], child: const MaterialApp(home: CharacterDetailPage(value: '甲'))));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('甲 的释义'), 200);
    expect(find.textContaining('甲 的释义'), findsWidgets);
    expect(find.text('历史记录保存失败，点击重试'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('all concurrent word/character failures are observed',
      (tester) async {
    await tester.pumpWidget(ProviderScope(overrides: [
      dictionaryRepositoryProvider.overrideWithValue(
          _Dictionary((_) async => throw StateError('character read failed'))),
      wordRepositoryProvider.overrideWithValue(_Words()),
    ], child: const MaterialApp(home: WordDetailPage(value: '天地'))));
    await tester.pumpAndSettle();
    expect(find.text('词语加载失败，点击重试'), findsOneWidget);
    expect(find.text('无法查询'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'changing route input cancels publication from the previous lookup',
      (tester) async {
    final first = Completer<ChineseEntry?>();
    final repository = _Dictionary(
        (value) => value == '甲' ? first.future : Future.value(entry(value)));
    Widget screen(String value) => ProviderScope(overrides: [
          dictionaryRepositoryProvider.overrideWithValue(repository),
        ], child: MaterialApp(home: CharacterDetailPage(value: value)));
    await tester.pumpWidget(screen('甲'));
    await tester.pumpWidget(screen('乙'));
    await tester.pumpAndSettle();
    first.complete(entry('甲'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('乙 的释义'), 200);
    expect(find.textContaining('乙 的释义'), findsWidgets);
    expect(find.textContaining('甲 的释义'), findsNothing);
    expect(await PreferencesStore().loadSearchHistory(), ['乙']);
    expect(tester.takeException(), isNull);
  });
}
