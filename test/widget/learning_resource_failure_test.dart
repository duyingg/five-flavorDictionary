import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/app/daily_content_providers.dart';
import 'package:wuwei_dictionary/app/primary_school_providers.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/app/storage_providers.dart';
import 'package:wuwei_dictionary/features/data/codecs/primary_school_catalog_codec.dart';
import 'package:wuwei_dictionary/features/data/poetry_repository.dart';
import 'package:wuwei_dictionary/features/data/preferences_store.dart';
import 'package:wuwei_dictionary/features/domain/dictionary_entry.dart';
import 'package:wuwei_dictionary/features/domain/dictionary_repository.dart';
import 'package:wuwei_dictionary/features/domain/poetry_item.dart';
import 'package:wuwei_dictionary/features/domain/primary_school_catalog.dart';
import 'package:wuwei_dictionary/features/domain/sentence_note.dart';
import 'package:wuwei_dictionary/features/learning/favorites_page.dart';
import 'package:wuwei_dictionary/features/learning/primary_school_characters_page.dart';
import 'package:wuwei_dictionary/features/learning/sentence_page.dart';

const _entry = ChineseEntry(
    character: '学',
    pinyin: ['xué'],
    radical: '',
    strokeCount: 8,
    structure: '',
    unicode: '',
    senses: [],
    sourceId: 'test',
    characterLevel: 1);

class _Dictionary implements DictionaryRepository {
  @override
  Future<List<ChineseEntry>> all() async => [_entry];
  @override
  Future<ChineseEntry?> findExactCharacter(String value) async => null;
  @override
  Future<Map<String, String>> primaryPinyinFor(Iterable<String> values) async =>
      {};
}

class _Catalog implements PrimarySchoolCatalogRepository {
  int loads = 0;
  @override
  Future<PrimarySchoolCatalog> load() async {
    if (++loads == 1) throw StateError('catalog unavailable');
    return PrimarySchoolCatalog([
      PrimarySchoolBook(grade: 1, semester: '上', characters: ['学'])
    ]);
  }
}

class _Poetry extends AssetPoetryRepository {
  final calls = <bool>[];
  @override
  Future<PoetryItem?> getById(String id, {bool fullLibrary = false}) async {
    calls.add(fullLibrary);
    if (calls.length == 1) throw StateError('index unavailable');
    if (!fullLibrary) return null;
    return PoetryItem(
        id: id,
        title: '测试诗题',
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
        sourceId: 'test');
  }
}

class _Store extends PreferencesStore {
  bool failRead = false;
  bool failWrite = true;
  int writes = 0;
  Completer<void>? pending;
  List<SentenceNote> notes = [];
  @override
  Future<Set<String>> loadFavorites() async {
    if (failRead) {
      failRead = false;
      throw StateError('read failed');
    }
    return {'poetry:test'};
  }

  @override
  Future<void> saveFavorites(Set<String> values) async =>
      throw StateError('write failed');
  @override
  Future<List<SentenceNote>> loadSentenceNotes() async {
    if (failRead) {
      failRead = false;
      throw StateError('read failed');
    }
    return notes;
  }

  @override
  Future<void> saveSentenceNotes(List<SentenceNote> values) async {
    writes++;
    await pending?.future;
    if (failWrite) throw StateError('write failed');
    notes = List.of(values);
  }
}

Future<void> _showNotes(WidgetTester tester, _Store store) async {
  await tester.pumpWidget(ProviderScope(overrides: [
    preferencesStoreProvider.overrideWithValue(store),
    todayCharactersProvider.overrideWith((ref) async => [_entry]),
  ], child: const MaterialApp(home: SentencePage())));
  await tester.pumpAndSettle();
}

void main() {
  test(
      'primary school codec validates unique books and published twelve-volume catalog',
      () {
    final catalog = PrimarySchoolCatalogCodec.decode(
        File('assets/data/primary_school_characters.json').readAsStringSync());
    expect(catalog.books, hasLength(12));
    expect(catalog.book(1, '上')!.characters, hasLength(100));
    expect(() => catalog.books.clear(), throwsUnsupportedError);
    expect(() => PrimarySchoolCatalogCodec.decode('''{"books":[
      {"grade":1,"semester":"上","characters":"学"},
      {"grade":1,"semester":"上","characters":"习"}]}'''), throwsFormatException);
  });

  testWidgets(
      'primary school retries resources and a missing volume does not throw in build',
      (tester) async {
    final catalog = _Catalog();
    await tester.pumpWidget(ProviderScope(overrides: [
      primarySchoolCatalogRepositoryProvider.overrideWithValue(catalog),
      dictionaryRepositoryProvider.overrideWithValue(_Dictionary()),
    ], child: const MaterialApp(home: PrimarySchoolCharactersPage())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('字表加载失败，点击重试'));
    await tester.pumpAndSettle();
    expect(find.text('1 年级上册 · 1 字'), findsOneWidget);
    await tester.tap(find.text('下册'));
    await tester.pumpAndSettle();
    expect(find.text('当前册暂无字表'), findsOneWidget);
    await tester.tap(find.text('上册'));
    await tester.pumpAndSettle();
    expect(catalog.loads, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'favorites retry reads and poem titles, cache rebuilds, and report clear failures',
      (tester) async {
    final store = _Store()..failRead = true;
    final poetry = _Poetry();
    await tester.pumpWidget(ProviderScope(overrides: [
      preferencesStoreProvider.overrideWithValue(store),
      poetryRepositoryProvider.overrideWithValue(poetry),
    ], child: const MaterialApp(home: FavoritesPage())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('收藏读取失败，点击重试'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('诗题读取失败，点击重试'));
    await tester.pumpAndSettle();
    expect(find.text('测试诗题'), findsOneWidget);
    expect(poetry.calls, [false, false, true]);
    await tester.tap(find.widgetWithText(ChoiceChip, '古诗'));
    await tester.pumpAndSettle();
    expect(poetry.calls, hasLength(3));
    await tester.tap(find.byTooltip('清空收藏'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('清空'));
    await tester.pumpAndSettle();
    expect(find.text('清空失败，请重试'), findsOneWidget);
    expect(find.text('测试诗题'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'sentence read and save failures can retry without losing the draft',
      (tester) async {
    final store = _Store()..failRead = true;
    await _showNotes(tester, store);
    await tester.tap(find.text('造句加载失败，点击重试'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('sentence-editor')), '学习使人进步。');
    await tester.tap(find.text('保存造句'));
    await tester.pumpAndSettle();
    expect(find.text('造句保存失败，内容已保留，请重试'), findsOneWidget);
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('sentence-editor')))
            .controller!
            .text,
        '学习使人进步。');
    store.failWrite = false;
    await tester.tap(find.text('保存造句'));
    await tester.pumpAndSettle();
    expect(store.notes.single.content, '学习使人进步。');
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('sentence-editor')))
            .controller!
            .text,
        isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'pending sentence save prevents duplicate submit and preserves a newer draft',
      (tester) async {
    final store = _Store()
      ..failWrite = false
      ..pending = Completer<void>();
    await _showNotes(tester, store);
    await tester.enterText(find.byKey(const Key('sentence-editor')), '第一句。');
    final save = tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, '保存造句'))
        .onPressed!;
    save();
    save();
    await tester.pump();
    expect(store.writes, 1);
    await tester.enterText(find.byKey(const Key('sentence-editor')), '第二句。');
    store.pending!.complete();
    await tester.pumpAndSettle();
    expect(store.notes.single.content, '第一句。');
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('sentence-editor')))
            .controller!
            .text,
        '第二句。');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'failed sentence removal preserves records and selection for retry',
      (tester) async {
    final store = _Store()
      ..notes = [
        SentenceNote(
            id: '1',
            character: '学',
            content: '保留的句子。',
            createdAt: DateTime(2026))
      ];
    await _showNotes(tester, store);
    await tester.tap(find.byTooltip('批量管理'));
    await tester.pump();
    await tester.tap(find.byTooltip('全选'));
    await tester.pump();
    await tester.tap(find.byTooltip('删除所选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('删除失败，原记录已保留，请重试'), findsOneWidget);
    expect(find.text('已选择 1 项'), findsOneWidget);
    expect(store.notes, hasLength(1));
    store.failWrite = false;
    await tester.tap(find.byTooltip('删除所选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(store.notes, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
