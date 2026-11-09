import 'package:wuwei_dictionary/features/domain/daily_content.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/core/async/async_resource.dart';
import 'package:wuwei_dictionary/features/data/daily_content_repository.dart';
import 'package:wuwei_dictionary/features/data/culture_repository.dart';
import 'package:wuwei_dictionary/features/data/poetry_repository.dart';
import 'package:wuwei_dictionary/features/data/word_repository.dart';
import 'package:wuwei_dictionary/features/data/classical_lookup_repository.dart';

class _FlakyBundle extends CachingAssetBundle {
  _FlakyBundle(this.failedAsset, {this.text = const {}});
  final String failedAsset;
  final Map<String, String> text;
  final loads = <String, int>{};

  @override
  Future<ByteData> load(String key) async {
    loads[key] = (loads[key] ?? 0) + 1;
    if (key == failedAsset && loads[key] == 1) {
      throw StateError('temporary asset read failure');
    }
    if (text[key] case final value?) {
      return ByteData.sublistView(Uint8List.fromList(utf8.encode(value)));
    }
    return rootBundle.load(key);
  }
}

class _ClassicalBundle extends CachingAssetBundle {
  int reads = 0;
  @override
  Future<ByteData> load(String key) async {
    if (key.endsWith('.json.gz')) {
      reads++;
      return ByteData.sublistView(
          Uint8List.fromList(gzip.encode(utf8.encode(jsonEncode([
        for (var book = 0; book < 32; book++)
          for (var row = 0; row < 4; row++)
            ['book-$book', '典籍', '$row', '無為而治', '顺应自然'],
      ])))));
    }
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(
        key.endsWith('TSCharacters.txt') ? '無\t无\n為\t为' : '无\t無\n为\t為')));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'classical lookup normalizes text, limits each book and reuses its index',
      () async {
    final bundle = _ClassicalBundle();
    final repository = AssetClassicalLookupRepository(bundle: bundle);
    final simplified = await repository.search(' 无为 ');
    final traditional = await repository.search('無為');
    expect(simplified.bookCount, 32);
    expect(simplified.matches, hasLength(90));
    expect(simplified.matches.where((row) => row.bookId == 'book-0'),
        hasLength(3));
    expect(traditional.matches.map((row) => row.original),
        simplified.matches.map((row) => row.original));
    expect((await repository.search('')).matches, isEmpty);
    expect(bundle.reads, 1);
  });

  test('shipped classical index can be queried after the page/repository split',
      () async {
    final result = await AssetClassicalLookupRepository().search('无为');
    expect(result.bookCount, greaterThan(0));
    expect(result.matches, isNotEmpty);
    expect(result.matches.every((row) => row.bookId.isNotEmpty), isTrue);
  });

  test('concurrent readers share one load; failure permits a new attempt',
      () async {
    final resource = AsyncResource<int>();
    final pending = Completer<int>();
    var loads = 0;
    Future<int> load() {
      loads++;
      return pending.future;
    }

    final first = resource.load(load);
    final second = resource.load(load);
    expect(identical(first, second), isTrue);
    final failures = Future.wait([
      expectLater(first, throwsStateError),
      expectLater(second, throwsStateError),
    ]);
    pending.completeError(StateError('failed'));
    await failures;
    expect(loads, 1);
    expect(await resource.load(() async => 42), 42);
    expect(await resource.load(() => throw StateError('must stay cached')), 42);
  });

  test('synchronous loader failure also permits retry', () async {
    final resource = AsyncResource<int>();
    await expectLater(
        resource.load(() => throw StateError('failed')), throwsStateError);
    expect(await resource.load(() async => 7), 7);
  });

  test('daily content retries beyond the asset bundle string cache', () async {
    const path = 'assets/data/daily_content.json';
    final bundle = _FlakyBundle(path, text: {path: '[]'});
    final repository = AssetDailyContentRepository(bundle: bundle);
    await expectLater(
        repository.getByType(DailyContentType.verse), throwsStateError);
    expect(await repository.getByType(DailyContentType.verse), isEmpty);
    await repository.getByType(DailyContentType.word);
    expect(bundle.loads[path], 2);
  });

  test('a failed word index retries without reloading the word catalog',
      () async {
    const index = 'assets/data/word_pinyin_index.wpi';
    final bundle = _FlakyBundle(index);
    final repository = AssetWordRepository(bundle: bundle);
    await expectLater(
        repository.searchPinyin(['yin', 'hang']), throwsStateError);
    expect(
        (await repository.searchPinyin(['yin', 'hang'], limit: 100))
            .map((e) => e.word),
        contains('银行'));
    expect(bundle.loads[index], 2);
    expect(bundle.loads['assets/data/word_entries.wvd'], 1);
  });

  test('culture bindings are keyed by work ID as well as passage asset',
      () async {
    const index = 'assets/data/culture_items_v2.json';
    const passages = 'shared-passages.json';
    final bundle = _FlakyBundle('never', text: {
      index: jsonEncode([
        for (final id in ['a', 'b'])
          {
            'id': id,
            'category': 'classics',
            'title': id,
            'sourceId': 'test',
            'subtitle': '',
            'summary': '',
            'content': '',
            'passagesAsset': passages
          },
      ]),
      passages: '[{"original":"天地","translation":""}]',
      'assets/data/culture_annotations/a.json':
          '[{"original":"天地","annotations":[]}]',
      'assets/data/culture_annotations/b.json':
          '[{"original":"陈旧正文","annotations":[]}]',
    });
    final repository = AssetCultureRepository(bundle: bundle);
    expect((await repository.getById('a'))?.passages, hasLength(1));
    await expectLater(repository.getById('b'), throwsFormatException);
  });

  test('poetry retries a failed subset without reloading the full catalog',
      () async {
    const index = 'assets/data/poetry_standard_index.wvi';
    final bundle = _FlakyBundle(index);
    final repository = AssetPoetryRepository(bundle: bundle);
    await expectLater(repository.catalog(), throwsStateError);
    expect((await repository.catalog()).length, greaterThan(0));
    expect(bundle.loads[index], 2);
    expect(bundle.loads['assets/data/poetry_items_full.wvp'], 1);
  });
}
