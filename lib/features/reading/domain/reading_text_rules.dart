import 'package:characters/characters.dart';

class ParsedReadingNote {
  const ParsedReadingNote(this.text, this.term);
  final String text;
  final String term;
}

List<ParsedReadingNote> parseReadingNotes(String text) {
  final prefix =
      RegExp(r'^\s*(?:[①-⑳⑴-⒇㉑-㉟㊱-㊿]|[（(]?\d+[)）.．、]|[一二三四五六七八九十百]+[、.．])\s*');
  final result = <ParsedReadingNote>[];
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final numbered = prefix.hasMatch(line);
    final note = parseReadingNote(line.replaceFirst(prefix, ''));
    if (result.isNotEmpty && !numbered && note.term.isEmpty) {
      final previous = result.removeLast();
      result.add(
          ParsedReadingNote('${previous.text}\n${note.text}', previous.term));
    } else {
      result.add(note);
    }
  }
  return result;
}

ParsedReadingNote parseReadingNote(String text) {
  final colon = text.indexOf(RegExp('[：:]'));
  if (colon <= 0 || colon > 32) return ParsedReadingNote(text, '');
  var term = text.substring(0, colon).trim();
  term = term.replaceAll(RegExp(r'[（(][^）)]*[）)]'), '').trim();
  final quoted = RegExp(r'^[“「『]([^”」』]+)[”」』](?:句|二句|两句)?$').firstMatch(term);
  if (quoted != null) term = quoted.group(1)!;
  if (term.isEmpty ||
      term.characters.length > 12 ||
      term.characters.any((character) => !isReadingCharacter(character))) {
    term = '';
  }
  return ParsedReadingNote(text, term);
}

bool isReadingCharacter(String character) {
  if (character.runes.length != 1) return false;
  final rune = character.runes.single;
  return (rune >= 0x3400 && rune <= 0x9fff) ||
      (rune >= 0x20000 && rune <= 0x323af);
}

const lineInitialPunctuation = '，。！？；：、,.!?;:)]}）］｝】〕〉》」』”’…—';

String protectLineInitialPunctuation(String text) {
  final output = StringBuffer();
  for (final character in text.characters) {
    if (lineInitialPunctuation.contains(character) && output.isNotEmpty) {
      output.write('\u2060');
    }
    output.write(character);
  }
  return output.toString();
}

String cleanReadingAppreciation(String text) {
  const headings = {'创作背景', '写作背景', '赏析', '作品赏析', '鉴赏', '评析', '解析', '赏读'};
  final lines = <String>[];
  String? previous;
  for (final raw in text.split(RegExp(r'\r?\n'))) {
    final normalized = raw.trim().replaceFirst(RegExp(r'[：:]$'), '');
    if (normalized.isNotEmpty) {
      if (normalized == previous && headings.contains(normalized)) continue;
      previous = normalized;
    }
    lines.add(raw);
  }
  return lines.join('\n');
}
