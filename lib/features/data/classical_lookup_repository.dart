import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/async/async_resource.dart';
import '../domain/classical_lookup.dart';
import 'han_script_converter.dart';

class AssetClassicalLookupRepository implements ClassicalLookupRepository {
  AssetClassicalLookupRepository({AssetBundle? bundle})
      : _bundle = bundle ?? rootBundle;
  final AssetBundle _bundle;
  final _resource = AsyncResource<_ClassicalIndex>();

  Future<_ClassicalIndex> _load() async {
    final data =
        await _bundle.load('assets/data/classical_lookup_index.json.gz');
    final converter = await HanScriptConverter.load(bundle: _bundle);
    return compute(_decode, (
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      converter
    ));
  }

  @override
  Future<ClassicalSearchResult> search(String query) async {
    final index = await _resource.load(_load);
    final normalized = index.converter.toSimplified(query.trim());
    final matches = <ClassicalExample>[];
    final perBook = <String, int>{};
    if (normalized.isNotEmpty) {
      for (final row in index.rows) {
        if (!row.$2.contains(normalized)) continue;
        final count = perBook[row.$1.bookId] ?? 0;
        if (count >= 3) continue;
        perBook[row.$1.bookId] = count + 1;
        matches.add(row.$1);
        if (matches.length == 90) break;
      }
    }
    return ClassicalSearchResult(bookCount: index.bookCount, matches: matches);
  }
}

class _ClassicalIndex {
  _ClassicalIndex(this.rows, this.converter)
      : bookCount = rows.map((row) => row.$1.bookId).toSet().length;
  final List<(ClassicalExample, String)> rows;
  final HanScriptConverter converter;
  final int bookCount;
}

_ClassicalIndex _decode((Uint8List, HanScriptConverter) input) {
  final decoded = jsonDecode(utf8.decode(gzip.decode(input.$1))) as List;
  return _ClassicalIndex([
    for (final value in decoded)
      if (value is List && value.length == 5 && value.every((v) => v is String))
        (
          ClassicalExample(
              bookId: value[0] as String,
              title: value[1] as String,
              heading: value[2] as String,
              original: value[3] as String,
              translation: value[4] as String),
          input.$2.toSimplified(value[3] as String)
        )
      else
        throw const FormatException('Invalid classical lookup index row'),
  ], input.$2);
}
