import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/culture_providers.dart';
import '../../app/user_state_providers.dart';
import '../../app/repository_providers.dart';
import '../../app/app_routes.dart';
import '../../core/widgets/common_widgets.dart';
import '../domain/app_settings.dart';
import '../domain/poetry_item.dart';
import '../domain/culture_content.dart';
import '../learning/favorite_item.dart';
import '../learning/favorite_feedback.dart';
import '../../app/poetry_vocabulary_providers.dart';
import '../../app/poetry_reading_provider.dart';
import '../reading/presentation/reading_document_view.dart';
import 'reading/culture_original_text.dart';
import 'culture_reading_controls.dart';

class PoetryDetailPage extends ConsumerWidget {
  const PoetryDetailPage({required this.id, super.key});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identity = (
      id: id,
      fullLibrary: ref
              .watch(settingsControllerProvider)
              .valueOrNull
              ?.fullPoetryLibrary ??
          false
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('诗词'),
        actions: const [
          Padding(
              padding: EdgeInsetsDirectional.only(end: 12),
              child: CultureModeSelector())
        ],
      ),
      body: ref.watch(poetryDetailProvider(identity)).when(
            skipLoadingOnRefresh: false,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => Center(
                child: TextButton(
                    onPressed: () =>
                        ref.invalidate(poetryDetailProvider(identity)),
                    child: const Text('诗词加载失败，点击重试'))),
            data: (item) {
              if (item == null) {
                return const EmptyState(title: '作品不存在', message: '请返回诗词列表重新选择');
              }
              return _PoetryDetailBody(item: item);
            },
          ),
    );
  }
}

class _PoetryDetailBody extends ConsumerWidget {
  const _PoetryDetailBody({required this.item});
  final PoetryItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider).valueOrNull ??
        const AppSettings();
    final showFavorites = settings.showFavorites;
    final favoriteKey = FavoriteItem(FavoriteKind.poetry, item.id).storageKey;
    final isFavorite = ref
            .watch(favoritesControllerProvider)
            .valueOrNull
            ?.contains(favoriteKey) ??
        false;
    final converter = ref.watch(hanScriptConverterProvider).valueOrNull;
    if (converter == null) return cultureScriptConversionStatus(ref);
    String display(String text) =>
        converter.convert(text, settings.scriptDisplay);
    final modes = ref.watch(cultureDisplayModeProvider);
    final compiled = ref.watch(poetryReadingProvider(item));
    final reading = compiled.valueOrNull;
    if (reading == null) {
      return compiled.hasError
          ? Center(
              child: TextButton(
                  onPressed: () => ref.invalidate(poetryReadingProvider(item)),
                  child: const Text('诗词文档加载失败，点击重试')))
          : const Center(child: CircularProgressIndicator());
    }
    return ResponsiveContent(
        maxWidth: 800,
        child: ReadingDocumentView(
          key: ValueKey(item.id),
          revision: Object.hash(settings.scriptDisplay, settings.fontScale,
              modes.contains(CultureDisplayMode.reading)),
          open: modes.contains(CultureDisplayMode.translation),
          onClose: () => closeCultureTranslation(ref),
          showParagraphNumbers: settings.showParagraphNumbers,
          showAnnotationMarkers: settings.showAnnotationMarkers,
          document: reading.document,
          sourceBuilder: (context, index) => CultureOriginalText(
              text: reading.document.blocks[index].text,
              showPinyin: modes.contains(CultureDisplayMode.reading)),
          header: Column(children: [
            if (reading.annotationsFailed)
              TextButton(
                  onPressed: () {
                    ref.invalidate(poetryVocabularySelectionsProvider);
                    ref.invalidate(poetryVocabularyProvider);
                  },
                  child: const Text('词汇注释加载失败，点击重试')),
            Row(
              children: [
                if (showFavorites) const SizedBox(width: 48),
                Expanded(
                  child: Text(
                    display(item.title),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ),
                if (showFavorites)
                  IconButton(
                    tooltip: isFavorite ? '取消收藏诗词' : '收藏诗词',
                    onPressed: () =>
                        toggleFavoriteWithFeedback(context, ref, favoriteKey),
                    icon: Icon(isFavorite ? Icons.star : Icons.star_border),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Center(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.center,
                spacing: 8,
                children: [
                  Text(display(item.dynasty)),
                  if (item.author.trim().isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () => context.push(
                          AppRoutes.poetryAuthor(item.dynasty, item.author)),
                      icon: const Icon(Icons.person_outline, size: 18),
                      label: Text(display(item.author)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Center(
                child: Wrap(spacing: 6, children: [
              _TinyTag(display(item.form)),
              _TinyTag(display(item.style)),
              _TinyTag(display(item.theme)),
              _TinyTag(display(item.emotion))
            ])),
            const Divider(height: 38),
          ]),
        ));
  }
}

class _TinyTag extends StatelessWidget {
  const _TinyTag(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: .07),
            borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: const TextStyle(fontSize: 10)),
      );
}
