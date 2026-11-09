import '../domain/daily_word_repository.dart';
import '../domain/word_entry.dart';
import '../domain/daily_content.dart';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../../core/async/async_resource.dart';
import '../domain/word_repository.dart';
import 'word_binary_codec.dart';

class DailyWordCatalog implements DailyWordSelection {
  const DailyWordCatalog(this._words, this._idiomPositions);

  final WordCatalog _words;
  final Uint32List _idiomPositions;

  @override
  int count(DailyContentType type) => switch (type) {
        DailyContentType.word => _words.length,
        DailyContentType.idiom => _idiomPositions.length,
        _ => 0,
      };

  @override
  WordEntry entryAt(DailyContentType type, int position) => switch (type) {
        DailyContentType.word => _words.entryAt(position),
        DailyContentType.idiom => _words.entryAt(_idiomPositions[position]),
        _ => throw ArgumentError.value(type, 'type', '不是词语或成语'),
      };
}

class AssetWordRepository implements WordSearchRepository, DailyWordRepository {
  AssetWordRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;
  final AssetBundle _bundle;
  final _resource = AsyncResource<WordCatalog>();
  final _dailyResource = AsyncResource<DailyWordCatalog>();
  final _pinyinResource = AsyncResource<WordCatalog>();

  Future<WordCatalog> _load() => _resource.load(_read);

  Future<WordCatalog> _read() async {
    final data = await _bundle.load('assets/data/word_entries.wvd');
    return WordBinaryCodec.open(data);
  }

  @override
  Future<DailyWordCatalog> dailyCatalog() =>
      _dailyResource.load(_readDailyCatalog);

  Future<DailyWordCatalog> _readDailyCatalog() async {
    final words = await _load();
    final index = await _bundle.load('assets/data/idiom_positions.wvi');
    return DailyWordCatalog(words, words.idiomPositions(index));
  }

  Future<WordCatalog> _loadPinyinCatalog() =>
      _pinyinResource.load(_readPinyinCatalog);

  Future<WordCatalog> _readPinyinCatalog() async {
    final words = await _load();
    final index = await _bundle.load('assets/data/word_pinyin_index.wpi');
    words.installFirstReadingIndex(index);
    return words;
  }

  @override
  Future<WordEntry?> findExact(String word) async =>
      (await _load()).findExact(word);

  @override
  Future<List<WordEntry>> searchText(String query, {int limit = 50}) async =>
      (await _load()).searchText(query, limit: limit);

  @override
  Future<List<WordEntry>> searchPinyin(List<String> readings,
          {int limit = 50}) async =>
      (await _loadPinyinCatalog()).searchPinyin(readings, limit: limit);
}
