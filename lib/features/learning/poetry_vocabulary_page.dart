import '../domain/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/repository_providers.dart';
import '../../app/user_state_providers.dart';
import '../../core/widgets/common_widgets.dart';
import '../../app/poetry_vocabulary_providers.dart';

class PoetryVocabularyPage extends ConsumerStatefulWidget {
  const PoetryVocabularyPage({super.key});

  @override
  ConsumerState<PoetryVocabularyPage> createState() =>
      _PoetryVocabularyPageState();
}

class _PoetryVocabularyPageState extends ConsumerState<PoetryVocabularyPage> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _updateQuery(String value) {
    final query = value.trim();
    if (query == _query) return;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() => _query = query);
  }

  @override
  Widget build(BuildContext context) {
    final vocabulary = ref.watch(poetryVocabularySearchProvider(_query));
    final converter = ref.watch(hanScriptConverterProvider).valueOrNull;
    final script =
        ref.watch(settingsControllerProvider).valueOrNull?.scriptDisplay ??
            const AppSettings().scriptDisplay;
    String display(String text) => converter?.convert(text, script) ?? text;
    return Scaffold(
      appBar: AppBar(title: const Text('古诗文词汇')),
      body: ResponsiveContent(
        maxWidth: 800,
        child: CustomScrollView(
          controller: _scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverAppBar(
              primary: false,
              automaticallyImplyLeading: false,
              floating: true,
              snap: true,
              toolbarHeight: 76,
              title: TextField(
                controller: _search,
                autocorrect: false,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  labelText: '搜索汉字或拼音',
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清空搜索',
                          onPressed: () {
                            _search.clear();
                            _updateQuery('');
                          },
                          icon: const Icon(Icons.clear),
                        ),
                ),
                onChanged: _updateQuery,
              ),
            ),
            vocabulary.when(
              loading: () => const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, __) => SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: TextButton(
                    onPressed: () {
                      ref.invalidate(poetryVocabularyProvider);
                      if (ref.read(hanScriptConverterProvider).hasError) {
                        ref.invalidate(hanScriptConverterProvider);
                      }
                    },
                    child: const Text('加载失败，点击重试'),
                  ),
                ),
              ),
              data: (entries) {
                if (entries.isEmpty) {
                  return const SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(title: '未找到词汇', message: '请换一个字词或拼音搜索'),
                  );
                }
                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  sliver: SliverList.builder(
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(display(entry.term),
                                  style:
                                      Theme.of(context).textTheme.titleLarge),
                              const SizedBox(height: 8),
                              for (var i = 0; i < entry.definitions.length; i++)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: entry.definitions.length == 1
                                      ? Text(display(entry.definitions[i]))
                                      : Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text('${i + 1}.  '),
                                            Expanded(
                                              child: Text(display(
                                                  entry.definitions[i])),
                                            ),
                                          ],
                                        ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
