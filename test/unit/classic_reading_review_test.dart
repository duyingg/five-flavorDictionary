import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/features/data/contextual_pinyin_repository.dart';
import 'package:wuwei_dictionary/features/data/dictionary_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('用户校对及保留读音在现有注音解析器中生效', () async {
    final review = jsonDecode(File(
      'docs/注音人工校对_2026-10-26/用户校对落实记录.json',
    ).readAsStringSync()) as Map<String, dynamic>;
    final repository = ContextualPinyinRepository();
    final dictionary = AssetDictionaryRepository();
    for (final row in review['decisions'] as List<dynamic>) {
      final passages = jsonDecode(File(
        'assets/data/culture_passages/${row['id']}.json',
      ).readAsStringSync()) as List<dynamic>;
      final original =
          passages[(row['passage'] as int) - 1]['original'] as String;
      final text = String.fromCharCodes(original.runes.where((r) =>
          (r >= 0x3400 && r <= 0x9fff) || (r >= 0x20000 && r <= 0x323af)));
      final readings = await repository.resolve(text, dictionary);
      expect(
          readings[(row['characterOffset'] as int) - 1], row['reviewedReading'],
          reason: '校对表第${row['number']}项：$text');
    }
  });
}
