import '../../domain/word_entry.dart';
import '../../domain/dictionary_entry.dart';
import 'dart:async';
import 'package:characters/characters.dart';

import '../../../core/async/query_cancellation.dart';
import '../../domain/dictionary_repository.dart';
import '../../domain/word_repository.dart';
import '../single_han_validator.dart';
import '../han_query.dart';

class DictionaryLookup {
  const DictionaryLookup(this.dictionary, this.words);
  final DictionaryRepository dictionary;
  final WordRepository words;

  Future<ChineseEntry?> character(
      String input, QueryCancellation cancellation) async {
    final valid = const SingleHanValidator().validate(input);
    if (valid is! ValidHan) return null;
    cancellation.throwIfCancelled();
    final entry = await dictionary.findExactCharacter(valid.value);
    cancellation.throwIfCancelled();
    return entry;
  }

  Future<WordLookup?> word(String input, QueryCancellation cancellation) async {
    final value = input.trim();
    final characters = value.characters.toList(growable: false);
    if (characters.length < 2 ||
        characters.any((character) =>
            const SingleHanValidator().validate(character) is! ValidHan)) {
      return null;
    }
    return _lookup(value, characters, cancellation, includeWord: true);
  }

  /// The compact floating reader shows each distinct character once while
  /// preserving the full query for the phrase entry and history.
  Future<WordLookup?> text(String input, QueryCancellation cancellation) async {
    final query = HanQuery.parse(input);
    if (query == null) return null;
    return _lookup(
        query.value, query.value.characters.toSet().toList(), cancellation,
        includeWord: !query.isCharacter);
  }

  Future<WordLookup> _lookup(
      String value, List<String> characters, QueryCancellation cancellation,
      {required bool includeWord}) async {
    cancellation.throwIfCancelled();
    final (word, entries) = await (
      includeWord ? words.findExact(value) : Future<WordEntry?>.value(null),
      Future.wait(characters.map(dictionary.findExactCharacter)),
    ).wait;
    cancellation.throwIfCancelled();
    return WordLookup(
        value: value, characters: characters, word: word, entries: entries);
  }
}

class WordLookup {
  WordLookup(
      {required this.value,
      required Iterable<String> characters,
      required this.word,
      required Iterable<ChineseEntry?> entries})
      : characters = List.unmodifiable(characters),
        entries = List.unmodifiable(entries);
  final String value;
  final List<String> characters;
  final WordEntry? word;
  final List<ChineseEntry?> entries;

  List<String> get readings {
    final readings = word?.pinyin
        .split(RegExp(r'\s+'))
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    if (readings != null && readings.length == characters.length) {
      return readings;
    }
    return [
      for (final entry in entries)
        if (entry == null || entry.pinyin.isEmpty)
          '—'
        else
          entry.pinyin.take(word == null ? 2 : 1).join(' / '),
    ];
  }
}
