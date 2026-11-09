import 'package:wuwei_dictionary/features/domain/culture_content.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/features/culture/reading/reading_document_compiler.dart';
import 'package:wuwei_dictionary/features/reading/domain/reading_document.dart';
import 'package:wuwei_dictionary/features/reading/domain/reading_navigation.dart';

void main() {
  test('rejects invalid source identity and UTF-16 split anchors', () {
    expect(
        () => ReadingDocument(id: 'book', blocks: const [
              ReadingBlock(id: 'a', text: '甲'),
              ReadingBlock(id: 'a', text: '乙'),
            ]),
        throwsFormatException);
    for (final anchor in [
      const ReadingAnchor('missing', 0, 1),
      const ReadingAnchor('a', 1, 2),
      const ReadingAnchor('a', 3, 2)
    ]) {
      expect(
          () => ReadingDocument(id: 'book', blocks: const [
                ReadingBlock(id: 'a', text: '𠮷乙'),
              ], notes: [
                ReadingReference(id: 'note', text: '释义', anchors: [anchor])
              ]),
          throwsFormatException);
    }
  });

  test('document snapshots cannot be changed by the caller', () {
    final blocks = [const ReadingBlock(id: 'a', text: '甲')];
    final anchors = [const ReadingAnchor('a', 0, 1)];
    final reference =
        ReadingReference(id: 't', text: 'translation', anchors: anchors);
    final document =
        ReadingDocument(id: 'book', blocks: blocks, translations: [reference]);
    blocks.clear();
    anchors.clear();
    expect(document.blocks, hasLength(1));
    expect(reference.anchors, hasLength(1));
    expect(() => document.blocks.clear(), throwsUnsupportedError);
  });

  test(
      'multiple sources share one translation without merging their identities',
      () {
    final document = ReadingDocument(id: 'book', blocks: const [
      ReadingBlock(id: 'a', text: '甲乙'),
      ReadingBlock(id: 'b', text: '丙丁戊己'),
    ], translations: [
      ReadingReference(id: 't', text: '共同译文', anchors: const [
        ReadingAnchor('a', 0, 2),
        ReadingAnchor('b', 0, 4),
      ])
    ]);
    final navigation = ReadingNavigation(document);
    final translated = navigation.referenceFor(
        const ReadingLocation('b', .5), document.translations)!;
    expect(translated.id, 't');
    expect(translated.fraction, closeTo(4 / 6, .00001));
    final source = navigation.sourceFor(translated, document.translations)!;
    expect(source.id, 'b');
    expect(source.fraction, closeTo(.5, .00001));
  });

  test('one source can map to several translations using explicit ranges', () {
    final document = ReadingDocument(id: 'book', blocks: const [
      ReadingBlock(id: 'a', text: '甲乙丙丁'),
    ], translations: [
      ReadingReference(
          id: 't1', text: '前半', anchors: const [ReadingAnchor('a', 0, 2)]),
      ReadingReference(
          id: 't2', text: '后半', anchors: const [ReadingAnchor('a', 2, 4)]),
    ]);
    final navigation = ReadingNavigation(document);
    final position = navigation.referenceFor(
        const ReadingLocation('a', .75), document.translations)!;
    expect(position.id, 't2');
    expect(position.fraction, .5);
    final source = navigation.sourceFor(position, document.translations)!;
    expect(source.fraction, .75);
  });

  test('unbound commentary does not invent a scroll relationship', () {
    final document = ReadingDocument(id: 'book', blocks: const [
      ReadingBlock(id: 'a', text: '正文')
    ], translations: [
      ReadingReference(
          id: 't', text: '全书讨论', origin: ReadingBindingOrigin.unbound)
    ]);
    final navigation = ReadingNavigation(document);
    expect(
        navigation.referenceFor(
            const ReadingLocation('a', .5), document.translations),
        isNull);
    expect(
        navigation.sourceFor(
            const ReadingLocation('t', .5), document.translations),
        isNull);
  });

  test('legacy grouped translation compiles to two source anchors', () {
    final document = ReadingDocumentCompiler.passages(
        id: 'classic-qianziwen',
        display: (s) => s,
        trailingGroupTranslations: true,
        passages: const [
          CulturePassage(original: '闰余成岁。', translation: ''),
          CulturePassage(original: '云腾致雨。', translation: '合并译文'),
        ]);
    expect(document.blocks, hasLength(2));
    expect(document.translations, hasLength(1));
    expect(document.translations.single.anchors.map((a) => a.blockId),
        document.blocks.map((b) => b.id));
  });

  test('a partially annotated edition retains verified bindings', () {
    final document = ReadingDocumentCompiler.passages(
        id: 'book',
        display: (s) => s,
        notes: '子：错误的全书猜测',
        passages: const [
          CulturePassage(original: '子曰。', translation: '甲', annotations: [
            CultureAnnotation(text: '子：本段尊称', term: '子', start: 0, end: 1),
          ]),
          CulturePassage(original: '子贡。', translation: '乙'),
        ]);
    expect(document.notes.single.text, '子：本段尊称');
    expect(document.notes.single.anchors.single.blockId, 'book/passage/0');
  });
}
