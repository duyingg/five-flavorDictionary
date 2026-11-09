import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/culture/application/compile_poetry_reading.dart';
import '../features/domain/app_settings.dart';
import '../features/domain/poetry_item.dart';
import '../features/reading/domain/reading_document.dart';
import 'poetry_vocabulary_providers.dart';
import 'repository_providers.dart';
import 'user_state_providers.dart';

class PoetryReading {
  const PoetryReading(this.document, {required this.annotationsFailed});
  final ReadingDocument document;
  final bool annotationsFailed;
}

final poetryReadingProvider = Provider.autoDispose
    .family<AsyncValue<PoetryReading>, PoetryItem>((ref, item) {
  final script = ref.watch(settingsControllerProvider.select((settings) =>
      settings.valueOrNull?.scriptDisplay ??
      const AppSettings().scriptDisplay));
  final selections = ref.watch(poetryVocabularySelectionsProvider);
  final selected = selections.valueOrNull?.forPoem(item);
  // Wait for the selection policy before loading/matching the fallback lexicon.
  // A changed curated edition returns [], deliberately excluding fallback.
  final vocabulary = selections.hasValue && selected == null
      ? ref.watch(poetryVocabularyProvider)
      : null;
  final failed = selections.hasError || vocabulary?.hasError == true;
  final status = failed
      ? '词汇注释加载失败'
      : selections.isLoading || vocabulary?.isLoading == true
          ? '正在加载词汇注释'
          : '';
  return ref.watch(hanScriptConverterProvider).whenData((converter) =>
      PoetryReading(
          compilePoetryReading(
              item: item,
              converter: converter,
              script: script,
              selected: selected,
              vocabulary: vocabulary?.valueOrNull,
              noteStatus: status),
          annotationsFailed: failed));
});
