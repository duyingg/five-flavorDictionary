import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/features/reading/domain/reading_document.dart';
import 'package:wuwei_dictionary/features/reading/presentation/reading_document_view.dart';
import 'package:wuwei_dictionary/features/reading/presentation/reading_pane.dart';
import 'package:wuwei_dictionary/features/reading/presentation/reading_text.dart';

ReadingDocument book(int count) => ReadingDocument(
      id: 'book',
      blocks: [
        for (var i = 0; i < count; i++)
          ReadingBlock(id: 'source/$i', text: '第 $i 段正文。'),
      ],
      translations: [
        for (var i = 0; i < count; i++)
          ReadingReference(id: 'translation/$i', text: '第 $i 段译文。', anchors: [
            ReadingAnchor('source/$i', 0, '第 $i 段正文。'.length),
          ]),
      ],
    );

Widget reader(ReadingDocument document,
        {bool pinyin = false, double scale = 1, bool open = true}) =>
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: Scaffold(
          body: ReadingDocumentView(
            document: document,
            header: const Text('书名'),
            sourceBuilder: (context, index) => ReadingText(
              text: document.blocks[index].text,
              showPinyin: pinyin,
              readings: pinyin
                  ? Future.value(List.filled(
                      document.blocks[index].text.characters.length, 'zi'))
                  : null,
            ),
            open: open,
            onClose: () {},
            revision: Object.hash(pinyin, scale),
          ),
        ),
      ),
    );

void main() {
  testWidgets('standalone reader seeks a thousand-block book lazily',
      (tester) async {
    final document = book(1000);
    await tester.pumpWidget(reader(document));
    await tester.pumpAndSettle();
    final source =
        tester.state<ReadingPaneState>(find.byType(ReadingPane).first);
    source.showPosition(const ReadingViewportPosition(601, 0));
    await tester.pumpAndSettle();
    expect(source.position.index, 601);
    expect(find.textContaining('第 600 段正文'), findsOneWidget);
    expect(find.textContaining('第 600 段译文'), findsOneWidget);
    expect(find.byType(ReadingText).evaluate().length, lessThan(40));
    expect(tester.takeException(), isNull);
  });

  testWidgets('reordering and shrinking preserve the visible block identity',
      (tester) async {
    final original = book(100);
    await tester.pumpWidget(reader(original, open: false));
    await tester.pumpAndSettle();
    final source =
        tester.state<ReadingPaneState>(find.byType(ReadingPane).first);
    source.showPosition(const ReadingViewportPosition(81, 0));
    await tester.pumpAndSettle();
    expect(source.position.index, 81);
    final reordered = ReadingDocument(id: 'book', blocks: [
      original.blocks[0],
      original.blocks[80],
      original.blocks[90],
    ]);
    await tester.pumpWidget(reader(reordered, open: false));
    await tester.pumpAndSettle();
    expect(source.position.index, 2);
    expect(find.textContaining('第 80 段正文'), findsOneWidget);
    await tester.pumpWidget(
        reader(ReadingDocument(id: 'book', blocks: const []), open: false));
    await tester.pumpAndSettle();
    expect(source.position.index, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one note can mark two sources with or without pinyin',
      (tester) async {
    final document = ReadingDocument(id: 'book', blocks: const [
      ReadingBlock(id: 'a', text: '天地玄黄。'),
      ReadingBlock(id: 'b', text: '宇宙洪荒。'),
    ], notes: [
      ReadingReference(id: 'note', text: '同一条注释', anchors: const [
        ReadingAnchor('a', 0, 2),
        ReadingAnchor('b', 0, 2),
      ]),
    ]);
    await tester.pumpWidget(reader(document));
    await tester.pumpAndSettle();
    expect(find.text('①'), findsNWidgets(2));
    await tester.pumpWidget(reader(document, pinyin: true));
    await tester.pumpAndSettle();
    expect(find.text('①'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('pinyin and font changes retain a distant source position',
      (tester) async {
    final document = book(100);
    await tester.pumpWidget(reader(document, open: false));
    await tester.pumpAndSettle();
    final source =
        tester.state<ReadingPaneState>(find.byType(ReadingPane).first);
    source.showPosition(const ReadingViewportPosition(61, 0));
    await tester.pumpAndSettle();
    await tester
        .pumpWidget(reader(document, pinyin: true, scale: 1.5, open: false));
    await tester.pumpAndSettle();
    expect(source.position.index, 61);
    expect(tester.takeException(), isNull);
  });
}
