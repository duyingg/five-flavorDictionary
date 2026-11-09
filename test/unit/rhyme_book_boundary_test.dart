import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/core/async/query_cancellation.dart';
import 'package:wuwei_dictionary/features/culture/application/search_rhyme_book.dart';
import 'package:wuwei_dictionary/features/data/codecs/rhyme_book_codec.dart';
import 'package:wuwei_dictionary/features/domain/rhyme_book.dart';

void main() {
  test('all declared rhyme sections decode into typed immutable blocks', () {
    final books = RhymeBookCodec.books(
        File('assets/data/rhyme_books/catalog.json').readAsStringSync());
    var sections = 0;
    for (final book in books) {
      for (final section in book.sections) {
        final blocks =
            RhymeBookCodec.section(File(section.asset).readAsStringSync());
        expect(blocks, isNotEmpty, reason: section.asset);
        expect(() => blocks.clear(), throwsUnsupportedError);
        sections++;
      }
    }
    expect(sections, 1163);
  });

  test(
      'storage entries merge once without crossing a heading and invalid kinds fail',
      () {
    final blocks = RhymeBookCodec.section('''{"blocks":[
      {"type":"entries","items":[{"term":"東","note":"原注"}]},
      {"type":"entries","items":[{"term":"同","note":""}]},
      {"type":"heading","text":"下一韵"},
      {"type":"entries","items":[{"term":"江","note":""}]}]}''');
    expect(blocks, hasLength(3));
    expect(blocks.first.entries.map((e) => e.term), ['東', '同']);
    expect(() => blocks.first.entries.clear(), throwsUnsupportedError);
    expect(
        () => RhymeBookCodec.section(
            '{"blocks":[{"type":"unknown","text":"内容"}]}'),
        throwsFormatException);
  });

  test(
      'search normalizes copies and keeps one heading before each matching group',
      () async {
    final source = [
      RhymeBlock(kind: RhymeBlockKind.heading, text: '第一部'),
      RhymeBlock(
          kind: RhymeBlockKind.entries,
          entries: [const RhymeEntry('東', '原注'), const RhymeEntry('江', '')]),
      RhymeBlock(kind: RhymeBlockKind.gloss, term: '東', text: '正文'),
      RhymeBlock(kind: RhymeBlockKind.heading, text: '无匹配部'),
      RhymeBlock(kind: RhymeBlockKind.body, text: '其他'),
    ];
    final matches = await SearchRhymeBook((s) => s.replaceAll('東', '东'))
        .section(source, '东', QueryCancellation());
    expect(matches.map((b) => b.kind),
        [RhymeBlockKind.heading, RhymeBlockKind.entries, RhymeBlockKind.gloss]);
    expect(matches[1].entries.single.term, '東');
    expect(matches[2].term, '東');
    expect(source[1].entries, hasLength(2));
  });

  for (final largeEntries in [true, false]) {
    test(
        'long ${largeEntries ? 'entry block' : 'section'} yields and cancels obsolete work',
        () async {
      var normalizations = 0;
      final search = SearchRhymeBook((value) {
        normalizations++;
        return value;
      });
      final token = QueryCancellation();
      final source = largeEntries
          ? [
              RhymeBlock(
                  kind: RhymeBlockKind.entries,
                  entries:
                      List.generate(10000, (_) => const RhymeEntry('東', '')))
            ]
          : List.generate(
              10000, (_) => RhymeBlock(kind: RhymeBlockKind.body, text: '東'));
      final pending = search.section(source, '东', token);
      final assertion = expectLater(pending, throwsA(isA<QueryCancelled>()));
      token.cancel();
      await assertion;
      expect(normalizations, lessThan(300));
    });
  }

  test('contents search retains original section indexes', () async {
    final book = RhymeBook(
        id: 'test',
        title: '',
        summary: '',
        source: '',
        version: '',
        license: '',
        sections: [
          const RhymeSection('一東', 'one', '東同', '平声'),
          const RhymeSection('二冬', 'two', '冬', '平声')
        ]);
    final indices = await SearchRhymeBook((s) => s.replaceAll('東', '东'))
        .contents(book, '东', QueryCancellation());
    expect(indices, [0]);
    expect(book.sections[indices.single].asset, 'one');
  });
}
