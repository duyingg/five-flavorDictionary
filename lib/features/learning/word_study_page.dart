import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_routes.dart';
import '../../app/user_state_providers.dart';
import '../../core/language/pinyin_utils.dart';
import '../../core/widgets/common_widgets.dart';
import '../../app/query_providers.dart';
import '../../core/async/query_controller.dart';
import 'application/word_search.dart';
import 'favorite_item.dart';
import 'favorite_feedback.dart';

class WordStudyPage extends ConsumerStatefulWidget {
  const WordStudyPage({super.key});

  @override
  ConsumerState<WordStudyPage> createState() => _WordStudyPageState();
}

class _WordStudyPageState extends ConsumerState<WordStudyPage> {
  final _text = TextEditingController();
  final _pinyin = TextEditingController();
  final _readings = <String>[];
  final _session = Object();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    _pinyin.dispose();
    super.dispose();
  }

  void _searchText() {
    try {
      final query = WordQuery.text(_text.text);
      setState(() => _error = null);
      ref.read(wordSearchProvider(_session).notifier).search(query);
    } on FormatException catch (error) {
      setState(() => _error = error.message);
    }
  }

  bool _addReadings() {
    final values = _pinyin.text.trim().split(RegExp(r'\s+'));
    if (values.isEmpty ||
        values.any((value) => !PinyinUtils.isValidSyllable(value))) {
      setState(() => _error = '请输入有效拼音，多个拼音用空格分隔');
      return false;
    }
    setState(() {
      _error = null;
      _readings.addAll(values);
      _pinyin.clear();
    });
    return true;
  }

  void _searchPinyin() {
    if (_pinyin.text.trim().isNotEmpty && !_addReadings()) return;
    if (_readings.isEmpty) {
      setState(() => _error = '请先添加至少一个拼音');
      return;
    }
    setState(() => _error = null);
    ref
        .read(wordSearchProvider(_session).notifier)
        .search(WordQuery.pinyin(_readings));
  }

  void _selectReading(String reading) {
    final input = _pinyin.text.trim();
    final words = input.split(RegExp(r'\s+'));
    words[words.length - 1] = reading;
    _pinyin.text = words.join(' ');
    _addReadings();
  }

  @override
  Widget build(BuildContext context) {
    final search = ref.watch(wordSearchProvider(_session));
    final operation = ref.read(wordSearchProvider(_session).notifier);
    final searchedText = search.query?.query.text;
    final favorites = ref.watch(favoritesControllerProvider).valueOrNull ?? {};
    return Scaffold(
      appBar: AppBar(title: const Text('词语成语学习')),
      body: ResponsiveContent(
        maxWidth: 800,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextField(
              key: const Key('word-study-text'),
              controller: _text,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _searchText(),
              decoration: InputDecoration(
                labelText: '输入词语或成语',
                hintText: '支持查询未收录的自定义词语',
                suffixIcon: IconButton(
                  tooltip: '文字查找',
                  onPressed: _searchText,
                  icon: const Icon(Icons.search),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Text('逐字拼音查找', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            const Text('按字的顺序添加拼音。可只选一个，也可继续添加多个；无需输入声调。'),
            const SizedBox(height: 12),
            TextField(
              key: const Key('word-study-pinyin'),
              controller: _pinyin,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _addReadings(),
              decoration: InputDecoration(
                labelText: '拼音',
                hintText: '例如 zhong guo',
                suffixIcon: IconButton(
                  tooltip: '添加拼音',
                  onPressed: _addReadings,
                  icon: const Icon(Icons.add),
                ),
              ),
            ),
            if (_pinyin.text.trim().isNotEmpty)
              FutureBuilder<List<String>>(
                future: ref.watch(wordPinyinOptionsProvider.future),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return TextButton(
                        onPressed: () =>
                            ref.invalidate(wordPinyinOptionsProvider),
                        child: const Text('拼音候选加载失败，重试'));
                  }
                  final prefix = PinyinUtils.normalize(
                      _pinyin.text.trim().split(RegExp(r'\s+')).last);
                  final matches = snapshot.data
                          ?.where((value) => value.startsWith(prefix))
                          .take(8)
                          .toList() ??
                      const <String>[];
                  if (matches.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(spacing: 6, runSpacing: 4, children: [
                      for (final option in matches)
                        ActionChip(
                          label: Text(option),
                          onPressed: () => _selectReading(option),
                        ),
                    ]),
                  );
                },
              ),
            if (_readings.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 4, children: [
                for (var index = 0; index < _readings.length; index++)
                  InputChip(
                    label: Text('第 ${index + 1} 字：${_readings[index]}'),
                    onDeleted: () => setState(() => _readings.removeAt(index)),
                  ),
              ]),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                onPressed: _searchPinyin,
                icon: const Icon(Icons.search),
                label: const Text('按拼音查找'),
              ),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Text(error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 18),
            if (search.phase != QueryPhase.idle)
              Builder(
                builder: (context) {
                  if (search.data == null) {
                    if (search.error != null) {
                      return TextButton(
                          onPressed: operation.retry,
                          child: const Text('查找失败，点击重试'));
                    }
                    return const Center(child: CircularProgressIndicator());
                  }
                  final items = search.data!.items;
                  return Column(
                    children: [
                      if (searchedText case final query?)
                        if (!items.any((entry) => entry.word == query))
                          Card(
                            child: ListTile(
                              title: Text('查询“$query”'),
                              subtitle: const Text('词库未收录时仍可查看逐字释义并收藏'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => context.push(AppRoutes.word(query)),
                            ),
                          ),
                      if (items.isEmpty && searchedText == null)
                        const EmptyState(title: '没有匹配的词语', message: '试试其他逐字拼音'),
                      for (final item in items)
                        Card(
                          child: ListTile(
                            title: Text(item.word),
                            subtitle: Text('${item.pinyin}\n${item.definition}',
                                maxLines: 3, overflow: TextOverflow.ellipsis),
                            isThreeLine: true,
                            onTap: () =>
                                context.push(AppRoutes.word(item.word)),
                            trailing: (ref
                                        .watch(settingsControllerProvider)
                                        .valueOrNull
                                        ?.showFavorites ??
                                    true)
                                ? IconButton(
                                    tooltip: favorites.contains(FavoriteItem(
                                                FavoriteKind.word, item.word)
                                            .storageKey)
                                        ? '取消收藏词语'
                                        : '收藏词语',
                                    onPressed: () => toggleFavoriteWithFeedback(
                                        context,
                                        ref,
                                        FavoriteItem(
                                                FavoriteKind.word, item.word)
                                            .storageKey),
                                    icon: Icon(favorites.contains(FavoriteItem(
                                                FavoriteKind.word, item.word)
                                            .storageKey)
                                        ? Icons.star
                                        : Icons.star_border),
                                  )
                                : null,
                          ),
                        ),
                      if (search.isLoading) const LinearProgressIndicator(),
                      if (search.error != null)
                        TextButton(
                            onPressed: operation.retry,
                            child: const Text('加载失败，重试')),
                      if (search.data!.hasMore && search.error == null)
                        TextButton(
                          onPressed:
                              search.isLoading ? null : operation.loadMore,
                          child: const Text('加载更多'),
                        ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
