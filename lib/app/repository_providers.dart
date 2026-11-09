import '../features/domain/daily_word_repository.dart';
import '../features/domain/daily_content_repository.dart';
import '../features/domain/culture_repository.dart';
import '../features/domain/poetry_repository.dart';
import '../features/domain/polyphonic_lesson_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/data/polyphonic_learning_repository.dart';
import '../features/data/daily_content_repository.dart';
import '../features/data/culture_repository.dart';
import '../features/data/poetry_repository.dart';
import '../features/data/contextual_pinyin_repository.dart';
import '../features/data/han_script_converter.dart';
import '../features/data/dictionary_repository.dart';
import '../features/domain/dictionary_repository.dart';
import '../features/data/word_repository.dart';
import '../features/domain/word_repository.dart';
import '../features/data/classical_lookup_repository.dart';
import '../features/domain/classical_lookup.dart';

// Composition root: each container owns its repository instances.
final dictionaryRepositoryProvider =
    Provider<DictionaryRepository>((ref) => AssetDictionaryRepository());
final contextualPinyinRepositoryProvider =
    Provider((ref) => ContextualPinyinRepository());
final assetWordRepositoryProvider = Provider((ref) => AssetWordRepository());
final wordRepositoryProvider =
    Provider<WordRepository>((ref) => ref.read(assetWordRepositoryProvider));
final dailyWordRepositoryProvider = Provider<DailyWordRepository>(
    (ref) => ref.read(assetWordRepositoryProvider));
final dailyContentRepositoryProvider =
    Provider<DailyContentRepository>((ref) => AssetDailyContentRepository());
final cultureRepositoryProvider =
    Provider<CultureRepository>((ref) => AssetCultureRepository());
final poetryRepositoryProvider =
    Provider<PoetryRepository>((ref) => AssetPoetryRepository());
final hanScriptConverterProvider =
    FutureProvider<HanScriptConverter>((ref) => HanScriptConverter.load());
final polyphonicLearningRepositoryProvider =
    Provider<PolyphonicLessonRepository>(
        (ref) => PolyphonicLearningRepository());

final classicalLookupRepositoryProvider = Provider<ClassicalLookupRepository>(
  (ref) => AssetClassicalLookupRepository(),
);
