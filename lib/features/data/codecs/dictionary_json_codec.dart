import '../../domain/dictionary_entry.dart';
import '../../domain/script.dart';

abstract final class DictionaryJsonCodec {
  static ChineseSense sense(Map<String, dynamic> json) => ChineseSense(
        definition: json['definition'] as String,
        examples: List<String>.from(json['examples'] as List? ?? const []),
        pinyin: json['pinyin'] as String? ?? '',
        partOfSpeech: json['partOfSpeech'] as String? ?? '',
      );

  static ChineseEntry entry(Map<String, dynamic> json) => ChineseEntry(
        character: json['character'] as String,
        pinyin: List<String>.from(json['pinyin'] as List),
        radical: json['radical'] as String,
        strokeCount: json['strokeCount'] as int,
        structure: json['structure'] as String,
        unicode: json['unicode'] as String,
        traditional: json['traditional'] as String?,
        variants: List<String>.from(json['variants'] as List? ?? const []),
        senses: (json['senses'] as List)
            .map((e) => DictionaryJsonCodec.sense(e as Map<String, dynamic>))
            .toList(),
        rhyme: json['rhyme'] as String? ?? '',
        difficult: json['difficult'] as bool? ?? false,
        sourceId: json['sourceId'] as String,
        decomposition: json['decomposition'] as String?,
        strokeOrderAsset: json['strokeOrderAsset'] as String?,
        script: CharacterScript.values.byName(
          json['script'] as String? ?? 'common',
        ),
        simplifiedForms:
            List<String>.from(json['simplifiedForms'] as List? ?? const []),
        traditionalForms:
            List<String>.from(json['traditionalForms'] as List? ?? const []),
        characterLevel: json['characterLevel'] as int? ?? 3,
        wubi: json['wubi'] as String? ?? '',
      );
}
