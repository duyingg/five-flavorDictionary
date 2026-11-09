import 'package:wuwei_dictionary/features/domain/culture_content.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/features/culture/reading_note_layout.dart';
import 'package:wuwei_dictionary/features/data/culture_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('legacy notes follow source order rather than input order', () {
    final result = layoutLegacyReadingNotes([
      '甲乙。',
      '丙丁。'
    ], [
      (text: '丁：four', term: '丁'),
      (text: '乙：two', term: '乙'),
      (text: '甲：one', term: '甲'),
    ]);
    expect(result.map((p) => p.annotation.term), ['甲', '乙', '丁']);
    expect(result.map((p) => p.source), [0, 0, 1]);
  });

  test('single character cannot steal an occurrence inside a compound', () {
    final result = layoutLegacyReadingNotes([
      '子贡问。',
      '子曰。子贡退。'
    ], [
      (text: '子：teacher', term: '子'),
      (text: '子贡：person', term: '子贡'),
    ]);
    expect(result.map((p) => p.annotation.term), ['子贡', '子']);
    expect(result.map((p) => p.source), [0, 1]);
    expect(result.last.annotation.start, 0);
  });

  test('merged passages retain individual note positions including newlines',
      () {
    final merged = mergePassageAnnotations([
      const CulturePassage(original: '𠮷子', translation: '', annotations: [
        CultureAnnotation(text: 'first', start: 2, end: 3, term: '子'),
      ]),
      const CulturePassage(original: '子贡', translation: '', annotations: [
        CultureAnnotation(text: 'second', start: 0, end: 2, term: '子贡'),
      ]),
    ])!;
    expect(merged.map((a) => a.start), [2, 4]);
    expect(merged.map((a) => a.end), [3, 6]);
    expect('𠮷子\n子贡'.substring(merged.last.start, merged.last.end), '子贡');
  });

  test('script conversion maps offsets even when UTF16 length changes', () {
    const note = CultureAnnotation(text: '字义', term: '子', start: 2, end: 3);
    final converted = note.converted('𠮷子', (s) => s.replaceAll('𠮷', '吉'));
    expect(converted.start, 1);
    expect(converted.end, 2);
    expect(readingOffsetWithoutIndent(' 甲\n　乙', 5), 3);
  });

  test('all installed classics load exact passage-local annotation spans',
      () async {
    final repository = AssetCultureRepository();
    final books = <CultureItem>[];
    for (final category in CultureCategory.values) {
      books.addAll((await repository.getByCategory(category))
          .where((book) => book.passagesAsset != null));
    }
    var passages = 0;
    for (final book in books) {
      final loaded = (await repository.getById(book.id))!;
      for (final passage in loaded.passages) {
        passages++;
        expect(passage.annotations, isNotNull, reason: book.id);
        var previous = -1;
        for (final note in passage.annotations!) {
          expect(note.start, greaterThanOrEqualTo(previous));
          previous = note.start;
          if (note.term.isNotEmpty) {
            expect(passage.original.substring(note.start, note.end), note.term);
          }
        }
      }
    }
    expect(passages, 3658);
  });

  test('same character in different positions keeps explicitly selected senses',
      () async {
    final book = (await AssetCultureRepository().getById('classic-laozi'))!;
    final notes = book.passages.first.annotations!
        .where((note) => note.term == '道')
        .toList();
    expect(notes.map((note) => note.start), [0, 2]);
    expect(notes.map((note) => note.senseId).toSet().length, 2);
    expect(
        book.passages[1].annotations!.every((note) =>
            note.term.isEmpty ||
            book.passages[1].original.substring(note.start, note.end) ==
                note.term),
        isTrue);
  });
}
