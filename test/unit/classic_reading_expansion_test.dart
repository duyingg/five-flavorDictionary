import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/features/data/contextual_pinyin_repository.dart';
import 'package:wuwei_dictionary/features/data/dictionary_repository.dart';

class _PreviousPinyinBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => rootBundle.load(key);

  @override
  Future<String> loadString(String key, {bool cache = true}) {
    if (key == 'assets/data/tongjia_context_pinyin.tsv') {
      return File('output/culture_pinyin_expanded_20261026/before_context.tsv')
          .readAsString();
    }
    return rootBundle.loadString(key, cache: cache);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('扩展注音补充逐字生效，未补充位置保留现用读音', () async {
    const root = 'docs/注音扩展检索_2026-10-26';
    final additions = jsonDecode(File('$root/新增读音及证据.json').readAsStringSync())
        as List<dynamic>;
    final continuation = File(
      'docs/读音续补与译文资源_2026-10-26/新增读音及证据.json',
    );
    if (continuation.existsSync()) {
      additions
          .addAll(jsonDecode(continuation.readAsStringSync()) as List<dynamic>);
    }
    final round3 = File('docs/再次检索补全_2026-10-26/新增读音及证据.json');
    if (round3.existsSync()) {
      additions.addAll(jsonDecode(round3.readAsStringSync()) as List<dynamic>);
    }
    final round4 = File('docs/扩充检索第四轮_2026-10-26/新增读音及证据.json');
    if (round4.existsSync()) {
      additions.addAll(jsonDecode(round4.readAsStringSync()) as List<dynamic>);
    }
    final expected = <String, String>{};
    final disputes = jsonDecode(File('$root/新增争议项.json').readAsStringSync())
        as List<dynamic>;
    final disputeKeys = {
      for (final row in disputes)
        '${row['id']}/${row['passage']}/${row['characterOffset']}',
    };
    final disputeReadings = <String, String>{};
    for (final row in additions) {
      expected['${row['id']}/${row['passage']}/${row['characterOffset']}'] =
          row['reading'] as String;
    }
    final previous =
        ContextualPinyinRepository(bundle: _PreviousPinyinBundle());
    final current = ContextualPinyinRepository();
    final dictionary = AssetDictionaryRepository();
    final items =
        jsonDecode(File('assets/data/culture_items_v2.json').readAsStringSync())
            as List<dynamic>;
    var confirmed = 0;
    final confirmedKeys = <String>{};
    var changed = 0;
    final failures = <String>[];
    for (final item in items) {
      if (item['passagesAsset'] == null) continue;
      final passages =
          jsonDecode(File(item['passagesAsset'] as String).readAsStringSync())
              as List<dynamic>;
      for (var i = 0; i < passages.length; i++) {
        final text = String.fromCharCodes((passages[i]['original'] as String)
            .runes
            .where((r) =>
                (r >= 0x3400 && r <= 0x9fff) ||
                (r >= 0x20000 && r <= 0x323af)));
        final before = await previous.resolve(text, dictionary);
        final after = await current.resolve(text, dictionary);
        for (var j = 0; j < after.length; j++) {
          final key = '${item['id']}/${i + 1}/${j + 1}';
          if (disputeKeys.contains(key)) disputeReadings[key] = after[j];
          final target = expected[key];
          if (target != null) {
            confirmed++;
            confirmedKeys.add(key);
            if (after[j] != target) {
              failures.add('$key: ${after[j]} != $target');
            }
          } else if (before[j] != after[j]) {
            failures.add('$key: unexpected ${before[j]} -> ${after[j]}');
          }
          if (before[j] != after[j]) changed++;
        }
      }
    }
    final output = round4.existsSync()
        ? 'output/culture_pinyin_round4_20261026/runtime_verification.json'
        : round3.existsSync()
            ? 'output/culture_pinyin_round3_20261026/runtime_verification.json'
            : continuation.existsSync()
                ? 'output/culture_pinyin_continuation_20261026/runtime_verification.json'
                : 'output/culture_pinyin_expanded_20261026/runtime_verification.json';
    File(output).writeAsStringSync(jsonEncode({
      'confirmedPositions': confirmed,
      'changedReadings': changed,
      'failures': failures,
      'disputeCurrentReadings': disputeReadings,
    }));
    expect(failures, isEmpty, reason: failures.take(30).join('\n'));
    final missingByWork = <String, int>{};
    for (final key
        in expected.keys.where((key) => !confirmedKeys.contains(key))) {
      final work = key.split('/').first;
      missingByWork[work] = (missingByWork[work] ?? 0) + 1;
    }
    final knownGaps = jsonDecode(
            File('test/fixtures/known_content_gaps.json').readAsStringSync())
        as Map;
    expect(missingByWork, knownGaps['missingReadingWorks'],
        reason: '历史证据与现行目录的差异必须与明确登记的数据欠账一致');
    expect(confirmed + missingByWork.values.fold<int>(0, (a, b) => a + b),
        expected.length);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
