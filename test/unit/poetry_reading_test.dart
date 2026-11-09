import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wuwei_dictionary/app/poetry_reading_provider.dart';
import 'package:wuwei_dictionary/app/poetry_vocabulary_providers.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/app/user_state_providers.dart';
import 'package:wuwei_dictionary/features/domain/app_settings.dart';
import 'package:wuwei_dictionary/features/domain/appearance.dart';
import 'package:wuwei_dictionary/features/culture/application/compile_poetry_reading.dart';
import 'package:wuwei_dictionary/features/data/codecs/poetry_vocabulary_codec.dart';
import 'package:wuwei_dictionary/features/data/han_script_converter.dart';
import 'package:wuwei_dictionary/features/domain/poetry_item.dart';
import 'package:wuwei_dictionary/features/domain/poetry_vocabulary.dart';
import 'package:wuwei_dictionary/features/domain/script.dart';
import 'package:wuwei_dictionary/features/reading/domain/reading_document.dart';

PoetryItem poem({String title = '送南冠', String content = '甲乙。'}) => PoetryItem(
    id: 'test',
    title: title,
    content: content,
    author: '',
    dynasty: '',
    form: '',
    style: '',
    theme: '',
    emotion: '',
    shuffleKey: 0,
    sequence: 0,
    searchText: '',
    sourceId: 'test');
Uint8List packed(Object value) =>
    Uint8List.fromList(gzip.encode(utf8.encode(jsonEncode(value))));

class _Settings extends SettingsController {
  @override
  Future<AppSettings> build() async => const AppSettings();
  void replace(AppSettings value) => state = AsyncData(value);
}

void main() {
  test(
      'poetry compilation ignores presentation changes and never loads fallback for curated editions',
      () async {
    var fallbackLoads = 0;
    final settings = _Settings();
    final item = poem();
    final container = ProviderContainer(overrides: [
      settingsControllerProvider.overrideWith(() => settings),
      hanScriptConverterProvider
          .overrideWith((ref) async => const HanScriptConverter.empty()),
      poetryVocabularySelectionsProvider
          .overrideWith((ref) async => PoetryVocabularySelections({
                item.id: PoetryVocabularySelection(
                    title: item.title, content: item.content, entries: []),
              })),
      poetryVocabularyProvider.overrideWith((ref) async {
        fallbackLoads++;
        return PoetryVocabulary([]);
      }),
    ]);
    addTearDown(container.dispose);
    final provider = poetryReadingProvider(item);
    final subscription = container.listen(provider, (_, __) {});
    addTearDown(subscription.close);
    await container.read(settingsControllerProvider.future);
    await container.read(hanScriptConverterProvider.future);
    await container.read(poetryVocabularySelectionsProvider.future);
    await container.pump();
    final document = container.read(provider).requireValue.document;
    settings.replace(
        const AppSettings(fontScale: AppFontScale.large, showFavorites: false));
    await container.pump();
    expect(container.read(provider).requireValue.document, same(document));
    settings
        .replace(const AppSettings(scriptDisplay: ScriptDisplay.traditional));
    await container.pump();
    expect(
        container.read(provider).requireValue.document, isNot(same(document)));
    expect(fallbackLoads, 0);
  });
  test(
      'title-only vocabulary stays unbound without converting offsets against an empty body',
      () {
    final document = compilePoetryReading(
        item: poem(),
        converter: const HanScriptConverter.empty(),
        script: ScriptDisplay.simplified,
        vocabulary: PoetryVocabulary([
          (term: '南冠', definitions: ['囚徒']),
        ]));
    expect(document.notes.single.text, '南冠：囚徒');
    expect(document.notes.single.origin, ReadingBindingOrigin.unbound);
    expect(document.notes.single.anchors, isEmpty);
    expect(document.blocks.single.text, '甲乙。');
  });

  test(
      'explicit empty curated selection and changed editions forbid automatic fallback',
      () {
    final original = poem();
    final selections = PoetryVocabularySelections({
      'test': PoetryVocabularySelection(
          title: original.title, content: original.content, entries: [])
    });
    for (final item in [original, poem(content: '甲乙丙。'), poem(title: '新版')]) {
      expect(selections.forPoem(item), isEmpty);
      final document = compilePoetryReading(
          item: item,
          converter: const HanScriptConverter.empty(),
          script: ScriptDisplay.simplified,
          selected: selections.forPoem(item),
          vocabulary: PoetryVocabulary([
            (term: '甲乙', definitions: ['不得自动加入'])
          ]));
      expect(document.notes, isEmpty);
    }
    expect(PoetryVocabularySelections({}).forPoem(original), isNull);
  });

  test('editorial placeholders cannot become lexical annotations', () {
    final document = compilePoetryReading(
        item: poem(content: '□□甲乙。'),
        converter: const HanScriptConverter.empty(),
        script: ScriptDisplay.simplified,
        vocabulary: PoetryVocabulary([
          (term: '原文缺字', definitions: ['不可注释编辑标签']),
          (term: '甲乙', definitions: ['正文']),
        ]));
    expect(document.notes.single.term, '甲乙');
    final anchor = document.notes.single.anchors.single;
    expect(
        document.blocks.single.text.substring(anchor.start, anchor.end), '甲乙');
  });

  test('vocabulary and selections freeze mutable caller data', () {
    final meanings = ['原义'];
    final entries = [(term: '甲乙', definitions: meanings)];
    final vocabulary = PoetryVocabulary(entries);
    final selection = PoetryVocabularySelection(
        title: poem().title, content: poem().content, entries: entries);
    final rows = {'test': selection};
    final selections = PoetryVocabularySelections(rows);
    meanings[0] = '被外部篡改';
    entries.clear();
    rows.clear();
    expect(vocabulary.entries.single.definitions, ['原义']);
    expect(vocabulary.match(['甲乙']).single.entry.definitions, ['原义']);
    expect(selections.forPoem(poem())!.single.definitions, ['原义']);
    expect(() => vocabulary.entries.single.definitions.add('新'),
        throwsUnsupportedError);
  });

  test(
      'codecs validate the complete serialized shape before publishing selections',
      () {
    expect(
        () => PoetryVocabularyCodec.vocabulary(
            packed({'version': 99, 'entries': []})),
        throwsFormatException);
    expect(
        () => PoetryVocabularyCodec.vocabulary(packed({
              'version': 2,
              'entries': [
                {'term': 3}
              ]
            })),
        throwsFormatException);
    expect(
        () => PoetryVocabularyCodec.selections(packed({
              'test': [
                'title',
                'body',
                [
                  ['甲', 5]
                ]
              ]
            })),
        throwsFormatException);
    final selections = PoetryVocabularyCodec.selections(packed({
      'test': [
        poem().title,
        poem().content,
        [
          [
            '甲乙',
            ['解释']
          ]
        ]
      ]
    }));
    expect(selections.forPoem(poem())!.single.definitions, ['解释']);
  });
}
