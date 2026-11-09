import '../domain/culture_repository.dart';
import 'codecs/culture_json_codec.dart';
import '../domain/culture_content.dart';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/async/async_resource.dart';

class AssetCultureRepository implements CultureRepository {
  AssetCultureRepository({AssetBundle? bundle})
      : _bundle = bundle ?? rootBundle;
  final AssetBundle _bundle;

  final _resource = AsyncResource<_CultureIndex>();
  final _passageLoads =
      <(String, String), AsyncResource<List<CulturePassage>>>{};

  Future<_CultureIndex> _load() => _resource.load(_read);

  Future<_CultureIndex> _read() async {
    final raw = await _bundle.loadString('assets/data/culture_items_v2.json',
        cache: false);
    final items = (jsonDecode(raw) as List)
        .map((item) => CultureJsonCodec.item(item as Map<String, dynamic>))
        .where((item) => item.id.isNotEmpty && item.sourceId.isNotEmpty)
        .toList(growable: false);
    return _CultureIndex(
      byCategory: {
        for (final category in CultureCategory.values)
          category: [
            for (final item in items)
              if (item.category == category) item,
          ],
      },
      byId: {for (final item in items) item.id: item},
    );
  }

  @override
  Future<List<CultureItem>> getByCategory(CultureCategory category) async =>
      (await _load()).byCategory[category]!;

  @override
  Future<CultureItem?> getById(String id) async {
    final item = (await _load()).byId[id];
    final asset = item?.passagesAsset;
    if (item == null || asset == null || asset.isEmpty) return item;
    final passages = await (_passageLoads[(asset, id)] ??=
            AsyncResource<List<CulturePassage>>())
        .load(() => _readPassages(asset, id));
    return item.withPassages(passages);
  }

  Future<List<CulturePassage>> _readPassages(String asset, String id) async {
    final raw = await _bundle.loadString(asset, cache: false);
    final passages = await compute(_decodeCulturePassages, raw);
    // All current external classic passage assets have explicit annotations.
    // Missing or stale bindings must surface as an error, not global matching.
    final bindings = jsonDecode(await _bundle.loadString(
        'assets/data/culture_annotations/$id.json',
        cache: false)) as List;
    if (bindings.length != passages.length) {
      throw FormatException('Annotation passage count mismatch: $id');
    }
    return List.generate(passages.length, (index) {
      final passage = passages[index];
      final binding = bindings[index] as Map<String, dynamic>;
      if (binding['original'] != passage.original) {
        throw FormatException('Stale annotation binding: $id/$index');
      }
      final notes = (binding['annotations'] as List)
          .map((value) =>
              CultureJsonCodec.annotation(value as Map<String, dynamic>))
          .toList();
      for (final note in notes) {
        if (note.start < 0 ||
            note.end < note.start ||
            note.end > passage.original.length ||
            (note.term.isNotEmpty &&
                passage.original.substring(note.start, note.end) !=
                    note.term)) {
          throw FormatException('Invalid annotation span: $id/$index');
        }
      }
      return CulturePassage(
          original: passage.original,
          translation: passage.translation,
          heading: passage.heading,
          annotations: notes);
    }, growable: false);
  }
}

List<CulturePassage> _decodeCulturePassages(String raw) => (jsonDecode(raw)
        as List)
    .whereType<Map>()
    .map((item) => CultureJsonCodec.passage(Map<String, dynamic>.from(item)))
    .toList(growable: false);

class _CultureIndex {
  const _CultureIndex({required this.byCategory, required this.byId});

  final Map<CultureCategory, List<CultureItem>> byCategory;
  final Map<String, CultureItem> byId;
}
