import '../domain/script.dart';
import '../domain/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_routes.dart';
import '../../app/user_state_providers.dart';
import '../../app/query_providers.dart';
import '../../core/widgets/common_widgets.dart';
import 'application/poetry_browse.dart';
import '../domain/poetry_query.dart';
import 'poetry_author_profiles.dart';

class PoetryAuthorPage extends ConsumerStatefulWidget {
  const PoetryAuthorPage({
    required this.author,
    required this.dynasty,
    super.key,
  });

  final String author;
  final String dynasty;

  @override
  ConsumerState<PoetryAuthorPage> createState() => _PoetryAuthorPageState();
}

class _PoetryAuthorPageState extends ConsumerState<PoetryAuthorPage> {
  late PoetryBrowseSession _session = _newSession();

  PoetryBrowseSession _newSession() => PoetryBrowseSession(
      pageSize: 20,
      initialQuery: PoetryQuery(
          author: widget.author,
          dynasty: widget.dynasty,
          exactAuthor: true,
          order: PoetryOrder.ascending));

  @override
  void didUpdateWidget(covariant PoetryAuthorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.author != widget.author ||
        oldWidget.dynasty != widget.dynasty) {
      _session = _newSession();
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider).valueOrNull ??
        const AppSettings();
    final request = ref.watch(poetryBrowseProvider(_session));
    return Scaffold(
      appBar: AppBar(title: const Text('作者介绍')),
      body: request.data == null
          ? request.error == null
              ? const Center(child: CircularProgressIndicator())
              : Center(
                  child: TextButton(
                      onPressed: () => ref
                          .read(poetryBrowseProvider(_session).notifier)
                          .retry(),
                      child: const Text('作者资料加载失败，点击重试')))
          : Column(children: [
              if (request.isLoading) const LinearProgressIndicator(),
              if (request.error != null)
                TextButton(
                    onPressed: () => ref
                        .read(poetryBrowseProvider(_session).notifier)
                        .retry(),
                    child: const Text('作品更新失败，点击重试')),
              Expanded(
                  child: _body(context, request.data!, settings.scriptDisplay)),
            ]),
    );
  }

  Widget _body(BuildContext context, PoetryBrowsePage data,
      ScriptDisplay scriptDisplay) {
    String display(String value) =>
        data.converter.convert(value, scriptDisplay);
    final profile =
        poetryAuthorProfiles[data.converter.toSimplified(widget.author)];
    final isAnonymous = {'佚名', '无名氏', '不详'}
        .contains(data.converter.toSimplified(widget.author));
    final visible = [
      for (var i = 0; i < data.visibleCount; i++) data.matches.itemAt(i)
    ];
    return ResponsiveContent(
      maxWidth: 760,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(display(widget.author),
              style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 6),
          Text(display(widget.dynasty),
              style: TextStyle(color: Theme.of(context).colorScheme.primary)),
          const Divider(height: 30),
          Text('人物简介', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          if (profile != null) ...[
            ParagraphText(display(profile.life),
                style: const TextStyle(fontSize: 16, height: 1.8)),
            const SizedBox(height: 14),
            Text('创作与作品', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ParagraphText(display(profile.writing),
                style: const TextStyle(fontSize: 16, height: 1.8)),
          ] else
            ParagraphText(
              isAnonymous
                  ? '“佚名”表示作品未能确定个人作者。同一署名下可能有不同时期、不同来源的作品，不能视为一人的生平与创作。'
                  : '本应用暂未收录经过核实的生平简介。下方列出本地诗词库中署名和朝代相符的作品。',
              style: const TextStyle(fontSize: 16, height: 1.8),
            ),
          const Divider(height: 40),
          Text('本库作品 · ${data.matches.length} 首',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          ParagraphText('仅统计当前诗词库中朝代与作者署名相符的条目。',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          if (data.matches.length == 0)
            const Text('当前诗词库暂无匹配作品。')
          else ...[
            for (final item in visible)
              Card(
                child: ListTile(
                  title: Text(display(item.title)),
                  subtitle: Text(display(item.form)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(AppRoutes.poetryDetail(item.id)),
                ),
              ),
            if (visible.length < data.matches.length)
              Align(
                alignment: Alignment.center,
                child: TextButton(
                  onPressed: () => ref
                      .read(poetryBrowseProvider(_session).notifier)
                      .loadMore(),
                  child: Text(
                      '继续查看（还剩 ${data.matches.length - visible.length} 首）'),
                ),
              ),
          ],
          const SizedBox(height: 24),
          ParagraphText('人物简介由本应用编写；作品列表来自本地诗词库。',
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
