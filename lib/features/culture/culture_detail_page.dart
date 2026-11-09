import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/culture_providers.dart';
import '../../app/user_state_providers.dart';
import '../../app/repository_providers.dart';
import '../../core/widgets/common_widgets.dart';
import '../domain/app_settings.dart';
import '../domain/culture_content.dart';
import '../reading/presentation/reading_document_view.dart';
import 'reading/culture_original_text.dart';
import 'reading/reading_document_compiler.dart';
import 'culture_reading_controls.dart';
import 'culture_passage_reader.dart';
import 'festival_section.dart';
import 'solar_terms.dart';
import 'surname_reading.dart';
import 'ancient_titles_section.dart';
import 'school_books_section.dart';

class CultureDetailPage extends ConsumerWidget {
  const CultureDetailPage({required this.id, super.key});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(
          title: const Text('文化详情'),
          actions: const [
            Padding(
                padding: EdgeInsetsDirectional.only(end: 12),
                child: CultureModeSelector())
          ],
        ),
        body: ref.watch(cultureDetailProvider(id)).when(
              skipLoadingOnRefresh: false,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) => Center(
                  child: TextButton(
                      onPressed: () =>
                          ref.invalidate(cultureDetailProvider(id)),
                      child: const Text('文化内容加载失败，点击重试'))),
              data: (item) {
                if (item == null) {
                  return const EmptyState(
                      title: '内容不存在', message: '请返回文化页重新选择');
                }
                return _CultureDetailBody(item: item);
              },
            ),
      );
}

class _CultureDetailBody extends ConsumerWidget {
  const _CultureDetailBody({required this.item});
  final CultureItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modes = ref.watch(cultureDisplayModeProvider);
    final settings = ref.watch(settingsControllerProvider).valueOrNull ??
        const AppSettings();
    if (item.passages.isNotEmpty) {
      return ResponsiveContent(
          maxWidth: 800,
          child: CulturePassageReader(
              item: item,
              showPinyin: modes.contains(CultureDisplayMode.reading),
              showTranslation: modes.contains(CultureDisplayMode.translation)));
    }
    final converter = ref.watch(hanScriptConverterProvider).valueOrNull;
    if (converter == null) {
      return cultureScriptConversionStatus(ref);
    }
    String display(String text) =>
        converter.convert(text, settings.scriptDisplay);
    final special = {
      'other-surnames',
      'other-festival',
      'other-solar',
      'other-title'
    }.contains(item.id);
    final paragraphs = special
        ? [item.content]
        : item.content
            .split(RegExp(r'\n\s*\n'))
            .where((p) => p.trim().isNotEmpty)
            .toList();
    return ResponsiveContent(
        maxWidth: 800,
        child: ReadingDocumentView(
          key: ValueKey(item.id),
          indentParagraphs: item.category != CultureCategory.other,
          document: ReadingDocumentCompiler.article(
              id: item.id,
              sources:
                  paragraphs.isEmpty ? [''] : paragraphs.map(display).toList(),
              notes: display(item.notes),
              translation: display(item.translation),
              appreciation: display(item.appreciation)),
          revision: Object.hash(settings.scriptDisplay, settings.fontScale,
              modes.contains(CultureDisplayMode.reading)),
          open: modes.contains(CultureDisplayMode.translation),
          onClose: () => closeCultureTranslation(ref),
          showParagraphNumbers: settings.showParagraphNumbers,
          showAnnotationMarkers: settings.showAnnotationMarkers,
          header:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(display(item.title),
                style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text(display(item.subtitle),
                style: TextStyle(color: Theme.of(context).colorScheme.primary)),
            const Divider(height: 24),
          ]),
          sourceBuilder: (context, index) =>
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (item.content.trim().isEmpty)
              const SizedBox(
                  height: 180,
                  child: EmptyState(title: '暂未实装', message: '内容入口已预留，后续补充原文'))
            else if (item.id == 'other-surnames' && item.readingContent != null)
              SurnameReading(
                  content: item.readingContent!,
                  showPinyin: modes.contains(CultureDisplayMode.reading))
            else if (item.id == 'other-festival')
              FestivalSection(content: item.content)
            else if (item.id == 'other-solar')
              SolarTermsSection(content: item.content)
            else if (item.id == 'other-title')
              const AncientTitlesSection()
            else
              CultureOriginalText(
                  text: display(paragraphs[index]),
                  showPinyin: modes.contains(CultureDisplayMode.reading),
                  style: const TextStyle(height: 1.9, fontSize: 17)),
            if (item.id.startsWith('school-') &&
                index == math.max(0, paragraphs.length - 1))
              SchoolBooksSection(schoolId: item.id),
          ]),
        ));
  }
}
