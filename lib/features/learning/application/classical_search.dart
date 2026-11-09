import '../../domain/word_entry.dart';
import '../../domain/dictionary_entry.dart';
import 'dart:async';
import '../../../core/async/query_cancellation.dart';
import '../../domain/classical_lookup.dart';
import '../../domain/dictionary_repository.dart';
import '../../domain/word_repository.dart';

class ClassicalLookup {
  const ClassicalLookup(this.examples, this.character, this.word);
  final ClassicalSearchResult examples;
  final ChineseEntry? character;
  final WordEntry? word;
}

class ClassicalSearch {
  const ClassicalSearch(this.classical, this.dictionary, this.words);
  final ClassicalLookupRepository classical;
  final DictionaryRepository dictionary;
  final WordRepository words;

  Future<ClassicalLookup> call(
      String query, QueryCancellation cancellation) async {
    cancellation.throwIfCancelled();
    // Typed records wait for all failures as well as successes. No unobserved
    // dictionary Future is left behind if another concurrent resource fails.
    final (examples, character, word) = await (
      classical.search(query),
      query.runes.length == 1
          ? dictionary.findExactCharacter(query)
          : Future<ChineseEntry?>.value(),
      query.runes.length > 1
          ? words.findExact(query)
          : Future<WordEntry?>.value(),
    ).wait;
    cancellation.throwIfCancelled();
    return ClassicalLookup(examples, character, word);
  }
}
