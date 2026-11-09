import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../domain/poetry_vocabulary.dart';

abstract final class PoetryVocabularyCodec {
  static PoetryVocabulary vocabulary(Uint8List bytes) {
    try {
      final data = jsonDecode(utf8.decode(gzip.decode(bytes))) as Map;
      if (data['version'] != 2) throw const FormatException('词汇库版本不受支持');
      final rows = (data['entries'] as List).cast<Map>();
      return PoetryVocabulary([
        for (final row in rows)
          (
            term: row['term'] as String,
            definitions: [
              for (final sense in row['senses'] as List)
                (sense as List)[1] as String
            ]
          ),
      ], pinyin: {
        for (final row in rows)
          row['term'] as String: (row['pinyin'] as List).cast<String>(),
      });
    } on FormatException {
      rethrow;
    } on Object {
      throw const FormatException('词汇库格式损坏');
    }
  }

  static PoetryVocabularySelections selections(Uint8List bytes) {
    try {
      final data = jsonDecode(utf8.decode(gzip.decode(bytes))) as Map;
      return PoetryVocabularySelections({
        for (final row in data.entries)
          row.key as String: _selection(row.value as List),
      });
    } on FormatException {
      rethrow;
    } on Object {
      throw const FormatException('精选注释格式损坏');
    }
  }

  static PoetryVocabularySelection _selection(List row) =>
      PoetryVocabularySelection(
          title: row[0] as String,
          content: row[1] as String,
          entries: [
            for (final entry in row[2] as List)
              (
                term: (entry as List)[0] as String,
                definitions: (entry[1] as List).cast<String>()
              )
          ]);
}
