import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/culture/application/passage_reading_session.dart';
import '../features/culture/reading/reading_document_compiler.dart';
import '../features/domain/culture_content.dart';
import '../features/domain/script.dart';
import '../features/reading/domain/reading_document.dart';
import 'repository_providers.dart';
import 'user_state_providers.dart';

// Compilation depends on the edition and converter, not viewport state, font
// size or open note panels. Disposing the reader releases the compiled edition.
final passageDocumentProvider = Provider.autoDispose
    .family<AsyncValue<ReadingDocument>, CultureItem>((ref, item) {
  final script = ref.watch(settingsControllerProvider.select((settings) =>
      settings.valueOrNull?.scriptDisplay ?? ScriptDisplay.simplified));
  return ref.watch(hanScriptConverterProvider).whenData((converter) =>
      ReadingDocumentCompiler.passages(
          id: item.id,
          passages: item.passages,
          display: (text) => converter.convert(text, script),
          trailingGroupTranslations: const {
            'classic-qianziwen',
            'classic-sanzijing'
          }.contains(item.id),
          notes: item.notes,
          appreciation: item.appreciation));
});

final passageReadingsProvider = Provider.autoDispose
    .family<PassageReadingSession, CultureItem>((ref, item) {
  final repository = ref.watch(contextualPinyinRepositoryProvider);
  final dictionary = ref.watch(dictionaryRepositoryProvider);
  final session = PassageReadingSession(
      item.passages.map((passage) => passage.original),
      (text) => repository.resolve(text, dictionary));
  ref.onDispose(session.dispose);
  return session;
});
