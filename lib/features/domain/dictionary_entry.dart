import 'script.dart';

class ChineseSense {
  const ChineseSense({
    required this.definition,
    required this.examples,
    this.pinyin = '',
    this.partOfSpeech = '',
  });
  final String definition;
  final List<String> examples;
  final String pinyin;
  final String partOfSpeech;
}

class ChineseEntry {
  const ChineseEntry({
    required this.character,
    required this.pinyin,
    required this.radical,
    required this.strokeCount,
    required this.structure,
    required this.unicode,
    required this.senses,
    required this.sourceId,
    this.rhyme = '',
    this.difficult = false,
    this.traditional,
    this.variants = const [],
    this.decomposition,
    this.strokeOrderAsset,
    this.script = CharacterScript.common,
    this.simplifiedForms = const [],
    this.traditionalForms = const [],
    this.characterLevel = 3,
    this.wubi = '',
  });
  final String character;
  final List<String> pinyin;
  final String radical;
  final int strokeCount;
  final String structure;
  final String unicode;
  final String? traditional;
  final List<String> variants;
  final List<ChineseSense> senses;
  final String rhyme;
  final bool difficult;
  final String sourceId;
  final String? decomposition;
  final String? strokeOrderAsset;
  final CharacterScript script;
  final List<String> simplifiedForms;
  final List<String> traditionalForms;
  final int characterLevel;
  final String wubi;
}
