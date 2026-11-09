import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/poetry_vocabulary.dart';
import '../domain/poetry_vocabulary_repository.dart';
import 'codecs/poetry_vocabulary_codec.dart';

class AssetPoetryVocabularyRepository implements PoetryVocabularyRepository {
  AssetPoetryVocabularyRepository({AssetBundle? bundle})
      : _bundle = bundle ?? rootBundle;
  final AssetBundle _bundle;
  static const _directory = 'assets/data/poetry_vocabulary';

  @override
  Future<PoetryVocabulary> loadVocabulary() async {
    final asset = await _bundle.load('$_directory/lexicon.json.gz');
    return compute(
        PoetryVocabularyCodec.vocabulary, Uint8List.sublistView(asset));
  }

  @override
  Future<PoetryVocabularySelections> loadSelections() async {
    final asset = await _bundle.load('$_directory/selections.json.gz');
    return compute(
        PoetryVocabularyCodec.selections, Uint8List.sublistView(asset));
  }
}
