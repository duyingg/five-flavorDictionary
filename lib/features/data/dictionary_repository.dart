import 'codecs/dictionary_json_codec.dart';
import '../domain/dictionary_entry.dart';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/async/async_resource.dart';
import '../domain/dictionary_repository.dart';

class AssetDictionaryRepository implements DictionaryRepository {
  AssetDictionaryRepository({AssetBundle? bundle})
      : _bundle = bundle ?? rootBundle;
  final AssetBundle _bundle;
  final _resource = AsyncResource<List<ChineseEntry>>();
  Map<String, ChineseEntry>? _byCharacter;

  Future<List<ChineseEntry>> _load() => _resource.load(_read);

  Future<List<ChineseEntry>> _read() async {
    final raw = await _bundle.loadString('assets/data/chinese_entries_v3.json',
        cache: false);
    final entries = await compute(_decodeDictionaryEntries, raw);
    assert(
      entries.map((entry) => entry.character).toSet().length == entries.length,
      '字头不可重复',
    );
    _byCharacter = {for (final entry in entries) entry.character: entry};
    return entries;
  }

  @override
  Future<List<ChineseEntry>> all() => _load();

  @override
  Future<ChineseEntry?> findExactCharacter(String character) async {
    await _load();
    return _byCharacter![character];
  }

  @override
  Future<Map<String, String>> primaryPinyinFor(
    Iterable<String> characters,
  ) async {
    await _load();
    return {
      for (final character in characters)
        if (_byCharacter![character] case final entry?)
          character: entry.pinyin.firstOrNull ?? '',
    };
  }
}

List<ChineseEntry> _decodeDictionaryEntries(String raw) {
  final rows = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
  final levels = {
    for (final row in rows)
      row['character'] as String: row['characterLevel'] as int? ?? 3,
  };
  for (final row in rows) {
    if (row['script'] != 'traditional') continue;
    final simplified =
        (row['simplifiedForms'] as List? ?? const []).whereType<String>();
    final relatedLevels =
        simplified.map((form) => levels[form]).whereType<int>().toList();
    if (relatedLevels.isNotEmpty) {
      row['characterLevel'] = relatedLevels
          .reduce((current, next) => current < next ? current : next);
    }
  }
  return rows
      .map(DictionaryJsonCodec.entry)
      .where((entry) =>
          entry.character.isNotEmpty &&
          entry.sourceId.isNotEmpty &&
          entry.strokeCount > 0)
      .toList(growable: false);
}
