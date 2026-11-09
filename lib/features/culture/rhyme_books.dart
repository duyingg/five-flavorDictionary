import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_routes.dart';
import '../../app/repository_providers.dart';
import '../../app/user_state_providers.dart';
import '../../app/rhyme_book_providers.dart';
import '../domain/rhyme_book.dart';

/// Convert navigation labels; dictionary glyphs and original notes stay intact.
String Function(String) _display(WidgetRef ref) {
  final settings = ref.watch(settingsControllerProvider).valueOrNull;
  final converter = ref.watch(hanScriptConverterProvider).valueOrNull;
  return (text) => settings == null
      ? text
      : converter?.convert(text, settings.scriptDisplay) ?? text;
}

class RhymeBooksPage extends ConsumerWidget {
  const RhymeBooksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final display = _display(ref);
    return Scaffold(
      appBar: AppBar(title: const Text('韵书')),
      body: ref.watch(rhymeBooksProvider).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) =>
                _LoadError(retry: () => ref.invalidate(rhymeBooksProvider)),
            data: (books) => ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: books.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final book = books[index];
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(16),
                    leading: const Icon(Icons.menu_book_outlined),
                    title: Text(display(book.title)),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(display(book.summary)),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(AppRoutes.rhymeBook(book.id)),
                  ),
                );
              },
            ),
          ),
    );
  }
}

class RhymeBookPage extends ConsumerStatefulWidget {
  const RhymeBookPage({required this.id, this.section, super.key});
  final String id;
  final int? section;

  @override
  ConsumerState<RhymeBookPage> createState() => _RhymeBookPageState();
}

class _RhymeBookPageState extends ConsumerState<RhymeBookPage> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _about(RhymeBook book) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('版本与来源'),
        content: SingleChildScrollView(
          child: SelectableText(
              '${book.title}\n\n${book.version}\n\n${book.source}\n\n${book.license}'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('关闭')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final display = _display(ref);
    // Watch conversion readiness so simplified queries update after it loads.
    ref.watch(hanScriptConverterProvider);
    return ref.watch(rhymeBooksProvider).when(
          loading: () => Scaffold(
            appBar: AppBar(title: const Text('韵书')),
            body: const Center(child: CircularProgressIndicator()),
          ),
          error: (_, __) => Scaffold(
            appBar: AppBar(title: const Text('韵书')),
            body: _LoadError(retry: () => ref.invalidate(rhymeBooksProvider)),
          ),
          data: (books) {
            final matches = books.where((b) => b.id == widget.id);
            if (matches.isEmpty) return _missing();
            final book = matches.first;
            final index = widget.section;
            if (index != null && (index < 0 || index >= book.sections.length)) {
              return _missing();
            }
            return Scaffold(
              appBar: AppBar(
                title: Text(display(index == null
                    ? book.title
                    : '${book.title} · ${book.sections[index].title}')),
                actions: [
                  IconButton(
                    tooltip: '版本与来源',
                    icon: const Icon(Icons.info_outline),
                    onPressed: () => _about(book),
                  ),
                ],
              ),
              body: index == null
                  ? _contents(book, display)
                  : _reader(book, index, display),
            );
          },
        );
  }

  Widget _missing() => Scaffold(
        appBar: AppBar(title: const Text('韵书')),
        body: const Center(child: Text('未找到该书或章节')),
      );

  Widget _search(String hint) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: TextField(
          controller: _query,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: hint,
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _query.text.isEmpty
                ? null
                : IconButton(
                    tooltip: '清空',
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(_query.clear),
                  ),
            border: const OutlineInputBorder(),
          ),
        ),
      );

  Widget _contents(RhymeBook book, String Function(String) display) {
    final request = (book: book, query: _query.text);
    final lookup = book.sections.any((s) => s.lookup.isNotEmpty);
    return Column(children: [
      _search(lookup ? '查韵部或韵字' : '查卷名'),
      Expanded(
          child: ref.watch(rhymeContentsSearchProvider(request)).when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => _LoadError(retry: () {
                  if (ref.read(hanScriptConverterProvider).hasError) {
                    ref.invalidate(hanScriptConverterProvider);
                  }
                  ref.invalidate(rhymeContentsSearchProvider(request));
                }),
                data: (visible) => Column(children: [
                  Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 6),
                      child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                              '${display(book.summary)} · ${visible.length} 项'))),
                  Expanded(
                      child: visible.isEmpty
                          ? const Center(child: Text('没有匹配项'))
                          : ListView.builder(
                              itemCount: visible.length,
                              itemBuilder: (context, row) {
                                final i = visible[row];
                                return ListTile(
                                    title:
                                        Text(display(book.sections[i].title)),
                                    subtitle:
                                        Text(display(book.sections[i].group)),
                                    trailing: const Icon(Icons.chevron_right),
                                    onTap: () => context.push(
                                        AppRoutes.rhymeSection(book.id, i)));
                              })),
                ]),
              )),
    ]);
  }

  Widget _reader(RhymeBook book, int index, String Function(String) display) {
    final asset = book.sections[index].asset;
    final request = (asset: asset, query: _query.text);
    return Column(children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                  display(
                      '${book.sections[index].group} · ${book.sections[index].title}'),
                  style: Theme.of(context).textTheme.titleMedium))),
      _search('查找本节文字'),
      Expanded(
          child: ref.watch(rhymeSectionSearchProvider(request)).when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => _LoadError(retry: () {
                  ref.invalidate(rhymeSectionProvider(asset));
                  if (ref.read(hanScriptConverterProvider).hasError) {
                    ref.invalidate(hanScriptConverterProvider);
                  }
                  ref.invalidate(rhymeSectionSearchProvider(request));
                }),
                data: (blocks) => Column(children: [
                  if (_query.text.trim().isNotEmpty)
                    Text(
                        '匹配 ${blocks.where((b) => b.kind != RhymeBlockKind.heading).length} 组'),
                  Expanded(
                      child: blocks.isEmpty
                          ? const Center(child: Text('没有匹配文字'))
                          : ListView.builder(
                              key: ValueKey('$asset:${_query.text}'),
                              padding: const EdgeInsets.all(20),
                              itemCount: blocks.length,
                              itemBuilder: (_, i) =>
                                  _block(blocks[i], (text) => text))),
                ]),
              )),
      SafeArea(
          top: false,
          child:
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            TextButton.icon(
                icon: const Icon(Icons.chevron_left),
                label: const Text('上一节'),
                onPressed: index == 0
                    ? null
                    : () => context
                        .replace(AppRoutes.rhymeSection(book.id, index - 1))),
            Text('${index + 1} / ${book.sections.length}'),
            TextButton.icon(
                label: const Text('下一节'),
                icon: const Icon(Icons.chevron_right),
                onPressed: index + 1 == book.sections.length
                    ? null
                    : () => context
                        .replace(AppRoutes.rhymeSection(book.id, index + 1))),
          ])),
    ]);
  }
}

extension on _RhymeBookPageState {
  Widget _block(RhymeBlock block, String Function(String) display) {
    final colors = Theme.of(context).colorScheme;
    final kind = block.kind;
    Widget content;
    if (kind == RhymeBlockKind.entries) {
      final items = block.entries;
      content = Wrap(spacing: 14, runSpacing: 12, children: [
        for (var i = 0; i < items.length; i++)
          SelectableText.rich(
              TextSpan(children: [
                TextSpan(
                    text: display(items[i].term),
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w600)),
                if ((items[i].note).isNotEmpty)
                  TextSpan(
                      text: display('（${items[i].note}）'),
                      style: TextStyle(
                          fontSize: 16, color: colors.onSurfaceVariant)),
              ]),
              style: const TextStyle(fontSize: 18, height: 1.9)),
      ]);
    } else if (kind == RhymeBlockKind.gloss) {
      content = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
            width: 48,
            child: SelectableText(block.term,
                style: const TextStyle(
                    fontSize: 22, fontWeight: FontWeight.w600))),
        Expanded(
            child: SelectableText(block.text,
                style: const TextStyle(fontSize: 17, height: 1.8))),
      ]);
    } else if (kind == RhymeBlockKind.definition) {
      content = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SelectableText(display(block.term),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        SelectableText(display(block.text),
            style: const TextStyle(fontSize: 18, height: 1.85)),
      ]);
    } else if (kind == RhymeBlockKind.editorNote) {
      content = ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('转录者校记',
            style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant)),
        children: [
          SelectableText(display(block.text),
              style: const TextStyle(fontSize: 14, height: 1.6))
        ],
      );
    } else {
      content = SelectableText(display(block.text),
          style: TextStyle(
              fontSize: kind == RhymeBlockKind.heading ? 20 : 18,
              fontWeight: kind == RhymeBlockKind.heading
                  ? FontWeight.w600
                  : FontWeight.normal,
              color: kind == RhymeBlockKind.heading
                  ? colors.primary
                  : colors.onSurface,
              height: 1.85));
    }
    return Center(
        child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 800),
      child: SizedBox(
          width: double.infinity,
          child: Padding(
              padding: const EdgeInsets.only(bottom: 16), child: content)),
    ));
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.retry});
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('韵书加载失败'),
          TextButton(onPressed: retry, child: const Text('重试')),
        ]),
      );
}
