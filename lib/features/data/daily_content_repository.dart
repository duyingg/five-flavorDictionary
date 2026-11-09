import '../domain/daily_content_repository.dart';
import 'codecs/daily_content_codec.dart';
import '../domain/daily_content.dart';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/async/async_resource.dart';

class AssetDailyContentRepository implements DailyContentRepository {
  AssetDailyContentRepository({AssetBundle? bundle})
      : _bundle = bundle ?? rootBundle;
  final AssetBundle _bundle;

  final _resource = AsyncResource<Map<DailyContentType, List<DailyContent>>>();

  Future<Map<DailyContentType, List<DailyContent>>> _load() =>
      _resource.load(_read);

  Future<Map<DailyContentType, List<DailyContent>>> _read() async {
    final raw = await _bundle.loadString('assets/data/daily_content.json',
        cache: false);
    return compute(_decodeDailyContents, raw);
  }

  @override
  Future<List<DailyContent>> getByType(DailyContentType type) async =>
      (await _load())[type]!;
}

Map<DailyContentType, List<DailyContent>> _decodeDailyContents(String raw) {
  final byType = {
    for (final type in DailyContentType.values) type: <DailyContent>[],
  };
  for (final record in jsonDecode(raw) as List) {
    final item = DailyContentCodec.decode(record as Map<String, dynamic>);
    if (item.id.isNotEmpty && item.sourceId.isNotEmpty) {
      byType[item.type]!.add(item);
    }
  }
  return {
    for (final entry in byType.entries)
      entry.key: List<DailyContent>.unmodifiable(entry.value),
  };
}
