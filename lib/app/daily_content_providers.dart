import '../features/domain/poetry_item.dart';
import '../features/domain/dictionary_entry.dart';
import '../features/domain/daily_content.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/domain/daily_content_service.dart';
import '../features/domain/poetry_query.dart';
import '../features/domain/character_visibility.dart';
import 'repository_providers.dart';
import 'user_state_providers.dart';

// Only daily selection changes reset the rotation, not unrelated display edits.
final dailyRerollProvider = StateProvider<int>((ref) {
  ref.watch(settingsControllerProvider.select((settings) => (
        settings.valueOrNull?.dailyContentType,
        settings.valueOrNull?.scriptDisplay,
      )));
  return 0;
});

final dailyContentServiceProvider =
    Provider((ref) => const DailyContentService());
final currentDayProvider = Provider<DateTime>((ref) {
  final now = DateTime.now();
  final day = DateTime(now.year, now.month, now.day);
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  final timer = Timer(tomorrow.difference(now), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return day;
});

final todayCharactersProvider = FutureProvider<List<ChineseEntry>>((ref) async {
  final day = ref.watch(currentDayProvider);
  final settings = await ref.watch(settingsControllerProvider.future);
  final entries = await ref.read(dictionaryRepositoryProvider).all();
  return ref.read(dailyContentServiceProvider).selectCharacters(
        entries
            .where((entry) => entry.isVisibleFor(
                  display: settings.scriptDisplay,
                  maxLevel: 3,
                ))
            .toList(growable: false),
        day,
      );
});

final dailyContentProvider = FutureProvider<DailyContent?>((ref) async {
  final day = ref.watch(currentDayProvider);
  final settings = await ref.watch(settingsControllerProvider.future);
  final reroll = ref.watch(dailyRerollProvider);
  if (settings.dailyContentType == DailyContentType.character) {
    final characters = await ref.watch(todayCharactersProvider.future);
    if (characters.isEmpty) return null;
    final entry = characters[reroll % characters.length];
    return DailyContent(
      id: 'daily-character-${entry.character}',
      type: DailyContentType.character,
      title: entry.character,
      summary: entry.senses.isEmpty
          ? '${entry.strokeCount} 画 · ${entry.radical}部'
          : entry.senses.first.definition,
      pronunciation: entry.pinyin.join(' · '),
      sourceId: entry.sourceId,
    );
  }
  if (settings.dailyContentType == DailyContentType.word ||
      settings.dailyContentType == DailyContentType.idiom) {
    final type = settings.dailyContentType;
    final catalog = await ref.read(dailyWordRepositoryProvider).dailyCatalog();
    final count = catalog.count(type);
    if (count == 0) return null;
    final position = ref
        .read(dailyContentServiceProvider)
        .selectIndex(count, day, type, reroll);
    final entry = catalog.entryAt(type, position);
    return DailyContent(
      id: '${type.name}:${entry.word}',
      type: type,
      title: entry.word,
      summary: entry.definition,
      pronunciation: entry.pinyin,
      sourceId: 'chinese-dictionary',
    );
  }
  final items = await ref
      .read(dailyContentRepositoryProvider)
      .getByType(settings.dailyContentType);
  if (items.isEmpty) return null;
  final position = ref.read(dailyContentServiceProvider).selectIndex(
        items.length,
        day,
        settings.dailyContentType,
        reroll,
      );
  return items[position];
});

final dailyPoetryTargetProvider =
    FutureProvider.autoDispose.family<PoetryItem?, DailyContent>(
  (ref, item) async {
    if (item.type != DailyContentType.verse) return null;
    final catalog = await ref.read(poetryRepositoryProvider).catalog();
    // Generated daily cards retain the exact catalog ID. Legacy curated cards
    // still use the text/author lookup below.
    if (item.id.startsWith('poetry-')) {
      return catalog.findById(item.id);
    }
    final converter = await ref.read(hanScriptConverterProvider.future);
    final firstClause = item.title.split(RegExp(r'[，。！？；,.!?;]')).first;
    final query = converter
        .toSimplified(firstClause)
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '');
    final selection = await catalog.selectAsync(
      PoetryQuery(
        text: query,
        order: PoetryOrder.ascending,
      ),
    );
    if (selection == null || selection.length == 0) return null;
    PoetryItem? authorMatch;
    for (var index = 0; index < selection.length; index++) {
      final candidate = selection.itemAt(index);
      final sameAuthor = converter.toSimplified(candidate.author) ==
          converter.toSimplified(item.author ?? '');
      if (sameAuthor) authorMatch ??= candidate;
      if (sameAuthor &&
          converter.toSimplified(candidate.title) ==
              converter.toSimplified(item.sourceTitle ?? '')) {
        return candidate;
      }
    }
    return authorMatch ?? selection.itemAt(0);
  },
);
