import 'package:flutter/material.dart';

import '../domain/reading_text_rules.dart';

String _readingNumber(int number) {
  if (number < 1) return number.toString();
  if (number <= 20) {
    return String.fromCharCode(0x2460 + number - 1);
  }
  if (number <= 35) return String.fromCharCode(0x3251 + number - 21);
  if (number <= 50) return String.fromCharCode(0x32b1 + number - 36);
  return '($number)';
}

class ReadingMarker {
  const ReadingMarker(this.endOffset, this.number, {this.anchorId = ''});
  final String anchorId;
  final int endOffset;
  final int number;
}

class ReadingTextScope extends InheritedWidget {
  const ReadingTextScope(
      {required this.markerKeys,
      required this.indentParagraphs,
      required this.boundMarkers,
      this.paragraphNumber,
      required super.child,
      super.key});
  final List<ReadingMarker> boundMarkers;
  final bool indentParagraphs;
  final int? paragraphNumber;
  final Map<String, GlobalKey> markerKeys;
  static List<ReadingMarker> markersFor(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ReadingTextScope>()
          ?.boundMarkers ??
      const [];

  @override
  bool updateShouldNotify(ReadingTextScope oldWidget) =>
      paragraphNumber != oldWidget.paragraphNumber ||
      indentParagraphs != oldWidget.indentParagraphs ||
      !identical(boundMarkers, oldWidget.boundMarkers);
}

List<InlineSpan> _annotatedReadingSpans(
    BuildContext context, String text, List<ReadingMarker> markers,
    {bool indent = true}) {
  // Add indentation only to display spans, preserving source offsets and pinyin.
  final number = context
      .dependOnInheritedWidgetOfExactType<ReadingTextScope>()
      ?.paragraphNumber;
  final spans = <InlineSpan>[
    if (indent) const TextSpan(text: '\u3000\u3000'),
    if (number != null) _readingParagraphLabel(context, '$number '),
  ];
  String indented(String value) => protectLineInitialPunctuation(value)
      .replaceAll('\n', indent ? '\n\u3000\u3000' : '\n');
  var offset = 0;
  for (final marker in markers) {
    spans.add(
        TextSpan(text: indented(text.substring(offset, marker.endOffset))));
    spans.add(const TextSpan(text: '\u2060'));
    spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: Transform.translate(
            offset: Offset(0, -MediaQuery.textScalerOf(context).scale(18) * .4),
            child: _ReadingInlineMarker(
                number: marker.number, anchorId: marker.anchorId))));
    spans.add(const TextSpan(text: '\u2060'));
    offset = marker.endOffset;
  }
  spans.add(TextSpan(text: indented(text.substring(offset))));
  return spans;
}

class _ReadingInlineMarker extends StatelessWidget {
  const _ReadingInlineMarker({required this.number, required this.anchorId});
  final String anchorId;
  final int number;
  @override
  Widget build(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<ReadingTextScope>();
    return Text(_readingNumber(number),
        key: scope?.markerKeys.putIfAbsent(anchorId, GlobalKey.new),
        style: TextStyle(
            fontSize: 11,
            height: 1.1,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.primary));
  }
}

class ReadingText extends StatelessWidget {
  const ReadingText(
      {required this.text,
      required this.showPinyin,
      this.readings,
      this.onRetryReadings,
      this.style = const TextStyle(fontSize: 18, height: 2),
      super.key});
  final String text;
  final bool showPinyin;
  final Future<List<String>>? readings;
  final VoidCallback? onRetryReadings;
  final TextStyle style;
  @override
  Widget build(BuildContext context) {
    final indent = context
            .dependOnInheritedWidgetOfExactType<ReadingTextScope>()
            ?.indentParagraphs ??
        true;
    final content = indent
        ? text.replaceAll(RegExp(r'^[ \t\u3000]+', multiLine: true), '')
        : text;
    final markers = ReadingTextScope.markersFor(context)
        .map((marker) => ReadingMarker(
            indent
                ? text
                    .substring(0, marker.endOffset)
                    .replaceAll(RegExp(r'^[ \t\u3000]+', multiLine: true), '')
                    .length
                : marker.endOffset,
            marker.number,
            anchorId: marker.anchorId))
        .toList();
    if (showPinyin) {
      return _PinyinText(
          text: content,
          readings: readings,
          markers: markers,
          indent: indent,
          onRetry: onRetryReadings);
    }
    return Text.rich(
        TextSpan(
            children: _annotatedReadingSpans(context, content, markers,
                indent: indent)),
        style: style);
  }
}

TextSpan _readingParagraphLabel(BuildContext context, String label) => TextSpan(
    text: label,
    style: TextStyle(
        fontWeight: FontWeight.w600,
        color: Theme.of(context).colorScheme.primary));

Widget readingReferenceParagraph(BuildContext context, String text,
        {required bool indent, int? number, bool paragraph = false}) =>
    Text.rich(
        TextSpan(children: [
          if (indent) const TextSpan(text: '\u3000\u3000'),
          if (number != null)
            _readingParagraphLabel(
                context, paragraph ? '$number ' : '${_readingNumber(number)} '),
          TextSpan(
              text: protectLineInitialPunctuation(text.trimLeft())
                  .replaceAll('\n', indent ? '\n\u3000\u3000' : '\n')),
        ]),
        style: TextStyle(
            fontSize: 18,
            height: 1.85,
            color: Theme.of(context).colorScheme.onSurface));

// Keep marker offsets inside punctuation-joined runs, rather than moving a
// marker after the punctuation when reading mode is enabled.
Iterable<(_PinyinRun, List<ReadingMarker>)> _markedPinyinRuns(
    String text, List<String> readings, List<ReadingMarker> markers) sync* {
  var offset = 0;
  var markerIndex = 0;
  for (final run in _pinyinRuns(text, readings)) {
    final start = offset;
    offset += run.isLineBreak ? 1 : run.text.length;
    final attached = <ReadingMarker>[];
    while (markerIndex < markers.length &&
        markers[markerIndex].endOffset <= offset) {
      final marker = markers[markerIndex++];
      attached.add(ReadingMarker(marker.endOffset - start, marker.number,
          anchorId: marker.anchorId));
    }
    yield (run, attached);
  }
}

Iterable<(String, List<ReadingMarker>)> _markedPinyinCharacters(
    String text, List<ReadingMarker> markers) sync* {
  var offset = 0;
  var markerIndex = 0;
  for (final character in text.characters) {
    offset += character.length;
    final numbers = <ReadingMarker>[];
    while (markerIndex < markers.length &&
        markers[markerIndex].endOffset <= offset) {
      numbers.add(markers[markerIndex++]);
    }
    yield (character, numbers);
  }
}

class _PinyinText extends StatelessWidget {
  const _PinyinText(
      {required this.text,
      this.readings,
      this.onRetry,
      this.markers = const [],
      this.indent = true});
  final List<ReadingMarker> markers;
  final bool indent;
  final String text;
  final Future<List<String>>? readings;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final future = readings;
    if (future != null) {
      return FutureBuilder<List<String>>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(TextSpan(
                      children: _annotatedReadingSpans(context, text, markers,
                          indent: indent))),
                  if (onRetry != null)
                    TextButton(
                        onPressed: onRetry, child: const Text('读音加载失败，点击重试'))
                  else
                    const Text('读音加载失败'),
                ]);
          }
          if (!snapshot.hasData) return _buildReadingPlaceholder(context);
          return _buildReadingText(context, snapshot.data!);
        },
      );
    }
    return _buildReadingText(context, const []);
  }

  Widget _buildReadingPlaceholder(BuildContext context) {
    final placeholder = [
      for (final character in text.characters)
        if (isReadingCharacter(character)) 'zhōng' else '',
    ];
    return _buildReadingText(context, placeholder, pending: true);
  }

  Widget _buildReadingText(BuildContext context, List<String> pinyin,
      {bool pending = false}) {
    final cellWidth = MediaQuery.textScalerOf(context).scale(18) * 1.1;
    final paragraphNumber = context
        .dependOnInheritedWidgetOfExactType<ReadingTextScope>()
        ?.paragraphNumber;
    return Wrap(
      spacing: 0,
      runSpacing: 7,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        if (indent) SizedBox(width: cellWidth * 2),
        if (paragraphNumber != null)
          Text('$paragraphNumber ',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.primary)),
        for (final (run, attached) in _markedPinyinRuns(text, pinyin, markers))
          if (run.isLineBreak) ...[
            const SizedBox(width: double.infinity, height: 4),
            if (indent) SizedBox(width: cellWidth * 2),
          ] else
            Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                      height: 15,
                      width: cellWidth,
                      child: ExcludeSemantics(
                          excluding: pending,
                          child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(run.pinyin,
                                  style: TextStyle(
                                      fontSize: 9,
                                      color: pending
                                          ? Colors.transparent
                                          : Theme.of(context)
                                              .colorScheme
                                              .primary))))),
                  Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        for (final (character, numbers)
                            in _markedPinyinCharacters(run.text, attached)) ...[
                          SizedBox(
                              width: cellWidth,
                              child: Text(character,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 18))),
                          for (final number in numbers)
                            Transform.translate(
                                offset: Offset(
                                    0,
                                    -MediaQuery.textScalerOf(context)
                                            .scale(18) *
                                        .4),
                                child: _ReadingInlineMarker(
                                    number: number.number,
                                    anchorId: number.anchorId)),
                        ],
                      ]),
                ]),
      ],
    );
  }
}

List<_PinyinRun> _pinyinRuns(String text, List<String> readings) {
  final characters = text.characters.toList(growable: false);
  final runs = <_PinyinRun>[];
  var pending = '';
  for (var index = 0; index < characters.length; index++) {
    final character = characters[index];
    if (character == '\n') {
      if (pending.isNotEmpty) {
        runs.add(_PinyinRun(text: pending));
        pending = '';
      }
      runs.add(const _PinyinRun.lineBreak());
      continue;
    }
    if (lineInitialPunctuation.contains(character)) {
      if (runs.isNotEmpty && !runs.last.isLineBreak) {
        final previous = runs.removeLast();
        runs.add(previous.copyWith(text: previous.text + character));
      } else {
        pending += character;
      }
      continue;
    }
    runs.add(
      _PinyinRun(
        text: pending + character,
        pinyin: index < readings.length ? readings[index] : '',
      ),
    );
    pending = '';
  }
  if (pending.isNotEmpty) runs.add(_PinyinRun(text: pending));
  return runs;
}

class _PinyinRun {
  const _PinyinRun({required this.text, this.pinyin = ''})
      : isLineBreak = false;
  const _PinyinRun.lineBreak()
      : text = '',
        pinyin = '',
        isLineBreak = true;

  final String text;
  final String pinyin;
  final bool isLineBreak;

  _PinyinRun copyWith({String? text}) =>
      _PinyinRun(text: text ?? this.text, pinyin: pinyin);
}
