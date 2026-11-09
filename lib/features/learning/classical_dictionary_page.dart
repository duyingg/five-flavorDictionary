import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_routes.dart';
import '../../app/repository_providers.dart';
import '../../app/query_providers.dart';
import '../../core/widgets/common_widgets.dart';

class ClassicalDictionaryPage extends ConsumerStatefulWidget {
  const ClassicalDictionaryPage({super.key});

  @override
  ConsumerState<ClassicalDictionaryPage> createState() =>
      _ClassicalDictionaryPageState();
}

class _ClassicalDictionaryPageState
    extends ConsumerState<ClassicalDictionaryPage> {
  final _controller = TextEditingController();
  final _session = Object();

  Future<void> _search([String? value]) async {
    final query = (value ?? _controller.text).trim();
    if (query.isEmpty) return;
    _controller.value = TextEditingValue(
        text: query, selection: TextSelection.collapsed(offset: query.length));
    FocusManager.instance.primaryFocus?.unfocus();
    await ref.read(classicalSearchProvider(_session).notifier).run(query);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _excerpt(String source, String query, {int radius = 34}) {
    final converter = ref.read(hanScriptConverterProvider).valueOrNull;
    final hit = converter == null
        ? source.indexOf(query)
        : converter.toSimplified(source).indexOf(converter.toSimplified(query));
    if (hit < 0) {
      return source.length <= radius * 2
          ? source
          : '${source.substring(0, radius * 2)}…';
    }
    final start = (hit - radius).clamp(0, source.length);
    final end = (hit + query.length + radius).clamp(0, source.length);
    return '${start > 0 ? '…' : ''}${source.substring(start, end)}${end < source.length ? '…' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final request = ref.watch(classicalSearchProvider(_session));
    final result = request.data;
    final query = request.query ?? '';
    final loading = request.isLoading;
    final error = request.error == null ? null : '查询资源读取失败，请重试。';
    final character = result?.character;
    final word = result?.word;
    final matches = result?.examples.matches ?? const [];
    final bookCount = result?.examples.bookCount ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('文言文字典')),
      body: ResponsiveContent(
        maxWidth: 860,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const Text('查字词与典籍用例',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text('输入文言文中的字或词，查看字词释义，以及本机典籍中的原句和对应译文。',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  textInputAction: TextInputAction.search,
                  onSubmitted: _search,
                  decoration: const InputDecoration(
                    labelText: '查询字词',
                    hintText: '如：之、无为、君子',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(onPressed: _search, child: const Text('查询')),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              for (final sample in const ['之', '而', '无为', '仁', '君子'])
                ActionChip(
                    label: Text(sample), onPressed: () => _search(sample)),
            ]),
            if (loading) ...[
              const SizedBox(height: 20),
              const LinearProgressIndicator(),
            ],
            if (error != null) ...[
              const SizedBox(height: 20),
              Text(error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            if (error != null)
              TextButton(
                  onPressed: () => ref
                      .read(classicalSearchProvider(_session).notifier)
                      .retry(),
                  child: const Text('重试')),
            if (query.isNotEmpty && !loading && error == null) ...[
              const SizedBox(height: 28),
              Text('“$query”的释义',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 10),
              if (character case final entry?) ...[
                if (entry.pinyin.isNotEmpty)
                  Text(entry.pinyin.join(' · '),
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.primary)),
                for (final sense in entry.senses.take(16))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('• ${sense.definition}'),
                  ),
                TextButton(
                  onPressed: () =>
                      context.push(AppRoutes.character(entry.character)),
                  child: const Text('查看完整字条'),
                ),
              ] else if (word case final word?) ...[
                if (word.pinyin.isNotEmpty)
                  Text(word.pinyin,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.primary)),
                const SizedBox(height: 8),
                Text(word.definition),
              ] else
                const Text('现有字词库暂无整词释义，可参考下方典籍用例。'),
              const SizedBox(height: 24),
              Text('典籍用例', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 5),
              Text('从 $bookCount 部本机文献中按原文匹配；译文解释整段语意，具体字义须结合上下文判断。',
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 12),
              if (matches.isEmpty)
                const Text('本机文献中未找到相同字词。')
              else
                for (final row in matches)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              '《${row.title}》${row.heading.isEmpty ? '' : ' · ${row.heading}'}',
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 8),
                          Text(_excerpt(row.original, query)),
                          if (row.translation.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                                '译文：${_excerpt(row.translation, query, radius: 55)}',
                                style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant)),
                          ],
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: TextButton(
                              onPressed: () => context
                                  .push(AppRoutes.cultureDetail(row.bookId)),
                              child: const Text('打开原文'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}
