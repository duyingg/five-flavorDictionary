import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/culture_reading_providers.dart';
import '../../app/user_state_providers.dart';
import '../../app/repository_providers.dart';
import '../domain/app_settings.dart';
import '../domain/culture_content.dart';
import '../reading/presentation/reading_document_view.dart';
import 'reading/culture_original_text.dart';
import 'culture_reading_controls.dart';

class CulturePassageReader extends ConsumerStatefulWidget {
  const CulturePassageReader({
    super.key,
    required this.item,
    required this.showPinyin,
    required this.showTranslation,
  });

  final CultureItem item;
  final bool showPinyin;
  final bool showTranslation;

  @override
  ConsumerState<CulturePassageReader> createState() =>
      _CulturePassageReaderState();
}

class _CulturePassageReaderState extends ConsumerState<CulturePassageReader> {
  @override
  Widget build(BuildContext context) {
    final readings = widget.showPinyin
        ? ref.watch(passageReadingsProvider(widget.item))
        : null;
    final settings = ref.watch(settingsControllerProvider).valueOrNull ??
        const AppSettings();
    final converter = ref.watch(hanScriptConverterProvider).valueOrNull;
    if (converter == null) {
      return cultureScriptConversionStatus(ref);
    }
    String display(String text) =>
        converter.convert(text, settings.scriptDisplay);
    final compiled = ref.watch(passageDocumentProvider(widget.item));
    final document = compiled.valueOrNull;
    if (document == null) {
      return compiled.hasError
          ? Center(
              child: TextButton(
                  onPressed: () =>
                      ref.invalidate(passageDocumentProvider(widget.item)),
                  child: const Text('阅读文档加载失败，点击重试')))
          : const Center(child: CircularProgressIndicator());
    }
    return ReadingDocumentView(
        key: ValueKey(widget.item.id),
        document: document,
        indentParagraphs: widget.item.category != CultureCategory.other,
        revision: Object.hash(widget.item, settings.scriptDisplay,
            settings.fontScale, widget.showPinyin),
        open: widget.showTranslation,
        onClose: () => closeCultureTranslation(ref),
        showParagraphNumbers: settings.showParagraphNumbers,
        showAnnotationMarkers: settings.showAnnotationMarkers,
        header: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(display(widget.item.title),
              style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          Text(display(widget.item.subtitle),
              style: TextStyle(color: Theme.of(context).colorScheme.primary)),
          const Divider(height: 24),
        ]),
        sourceBuilder: (context, index) {
          readings?.prepareAt(index);
          final passage = document.blocks[index];
          final original = passage.text;
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (passage.heading.isNotEmpty)
                  Text(passage.heading,
                      style: Theme.of(context).textTheme.titleMedium),
                CultureOriginalText(
                    text: original,
                    showPinyin: widget.showPinyin,
                    readings: readings?.reading(index),
                    onRetryReadings: readings == null
                        ? null
                        : () => setState(() {
                              readings.retry(index);
                            }),
                    style: const TextStyle(height: 1.9, fontSize: 17)),
              ]);
        });
  }
}
