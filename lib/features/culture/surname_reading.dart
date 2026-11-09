import 'package:flutter/material.dart';

class SurnameReading extends StatelessWidget {
  const SurnameReading(
      {required this.content, required this.showPinyin, super.key});
  final String content;
  final bool showPinyin;
  @override
  Widget build(BuildContext context) {
    final sentences = _parseSurnameSentences(content);
    return Column(children: [
      for (var start = 0; start < sentences.length; start += 2)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            Expanded(
                child: _SurnameHalf(
                    entries: sentences[start], showPinyin: showPinyin)),
            Container(
                width: 1,
                height: showPinyin ? 46 : 30,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                color: Theme.of(context).dividerColor),
            Expanded(
                child: _SurnameHalf(
                    entries: start + 1 < sentences.length
                        ? sentences[start + 1]
                        : const [],
                    showPinyin: showPinyin)),
          ]),
        ),
    ]);
  }
}

List<List<(String, String)>> _parseSurnameSentences(String content) {
  const terminalText = '百家姓终';
  const terminal = [
    ('百', 'bǎi'),
    ('家', 'jiā'),
    ('姓', 'xìng'),
    ('终', 'zhōng'),
  ];
  final entries = <(String, String)>[];
  final pattern = RegExp(r'([^\s()]+)\(([^)]+)\)');
  for (final line in content.split('\n')) {
    final lineEntries = pattern
        .allMatches(line)
        .map((match) => (match.group(1)!, match.group(2)!))
        .toList();
    if (lineEntries.map((entry) => entry.$1).join() == terminalText) {
      continue;
    }
    entries.addAll(lineEntries);
  }

  final sentences = <List<(String, String)>>[];
  var sentence = <(String, String)>[];
  var characterCount = 0;
  for (final entry in entries) {
    final entryLength = entry.$1.runes.length;
    if (characterCount + entryLength > 4) {
      throw const FormatException('百家姓分句超过四字');
    }
    sentence.add(entry);
    characterCount += entryLength;
    if (characterCount == 4) {
      sentences.add(sentence);
      sentence = <(String, String)>[];
      characterCount = 0;
    }
  }
  if (sentence.isNotEmpty) {
    throw const FormatException('百家姓分句不足四字');
  }
  sentences.add(terminal);
  if (sentences.length.isOdd) {
    throw const FormatException('百家姓必须每行两句、共八字');
  }
  return sentences;
}

class _SurnameHalf extends StatelessWidget {
  const _SurnameHalf({required this.entries, required this.showPinyin});
  final List<(String, String)> entries;
  final bool showPinyin;
  @override
  Widget build(BuildContext context) => Row(children: [
        for (var index = 0; index < entries.length; index++)
          Expanded(
            flex: entries[index].$1.runes.length,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (showPinyin)
                SizedBox(
                  height: 15,
                  child: FittedBox(
                    child: Text(entries[index].$2,
                        style: TextStyle(
                            fontSize: 10,
                            color: Theme.of(context).colorScheme.primary)),
                  ),
                ),
              FittedBox(
                child: Text(entries[index].$1,
                    style: const TextStyle(fontSize: 21, letterSpacing: 0)),
              ),
            ]),
          ),
      ]);
}
