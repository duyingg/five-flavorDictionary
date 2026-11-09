import '../reading/domain/reading_text_rules.dart' show lineInitialPunctuation;

String readablePoetrySource(String content) {
  final lines = content.replaceAll(RegExp('□+'), '〔原文缺字〕').split('\n');
  final result = <String>[];
  for (final line in lines) {
    var leading = 0;
    while (leading < line.length &&
        lineInitialPunctuation.contains(line[leading])) {
      leading++;
    }
    if (leading == 0) {
      result.add(line);
      continue;
    }
    final punctuation = line.substring(0, leading);
    final remaining = line.substring(leading);
    var previous = result.length - 1;
    while (previous >= 0 && result[previous].isEmpty) {
      previous--;
    }
    if (previous >= 0) {
      result[previous] += punctuation;
      if (remaining.isNotEmpty) result.add(remaining);
    } else {
      result.add('〔原文残缺〕$punctuation$remaining');
    }
  }
  return result.join('\n');
}
