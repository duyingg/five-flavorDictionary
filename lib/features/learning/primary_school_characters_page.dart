import '../domain/dictionary_entry.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_routes.dart';
import '../../app/primary_school_providers.dart';
import '../../core/widgets/common_widgets.dart';

class PrimarySchoolCharactersPage extends ConsumerStatefulWidget {
  const PrimarySchoolCharactersPage({super.key});

  @override
  ConsumerState<PrimarySchoolCharactersPage> createState() =>
      _PrimarySchoolCharactersPageState();
}

class _PrimarySchoolCharactersPageState
    extends ConsumerState<PrimarySchoolCharactersPage> {
  var _grade = 1;
  var _semester = '上';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('小学语文生字')),
        body: ref.watch(primarySchoolLearningProvider).when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) => Center(
                  child: TextButton(
                      onPressed: () =>
                          ref.invalidate(primarySchoolLearningProvider),
                      child: const Text('字表加载失败，点击重试'))),
              data: (pageData) {
                final book = pageData.catalog.book(_grade, _semester);
                final characters = book?.characters ?? const <String>[];
                return ResponsiveContent(
                  maxWidth: 960,
                  child: CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (var grade = 1; grade <= 6; grade++)
                                    ChoiceChip(
                                      key: Key('primary-school-grade-$grade'),
                                      label: Text('$grade 年级'),
                                      selected: _grade == grade,
                                      onSelected: (_) =>
                                          setState(() => _grade = grade),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              SegmentedButton<String>(
                                segments: const [
                                  ButtonSegment(value: '上', label: Text('上册')),
                                  ButtonSegment(value: '下', label: Text('下册')),
                                ],
                                selected: {_semester},
                                onSelectionChanged: (value) =>
                                    setState(() => _semester = value.single),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                '$_grade 年级$_semester册 · ${characters.length} 字',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (book == null)
                        const SliverToBoxAdapter(
                            child: EmptyState(
                                title: '当前册暂无字表', message: '请选择其他年级或册次')),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                        sliver: SliverGrid.builder(
                          itemCount: characters.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount:
                                MediaQuery.sizeOf(context).width >= 720 ? 6 : 3,
                            childAspectRatio: .9,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                          ),
                          itemBuilder: (context, index) {
                            final character = characters[index];
                            return _CharacterCard(
                              character: character,
                              entry: pageData.entriesByCharacter[character],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
      );
}

class _CharacterCard extends StatelessWidget {
  const _CharacterCard({required this.character, required this.entry});

  final String character;
  final ChineseEntry? entry;

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => context.push(AppRoutes.character(character)),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  entry?.pinyin.firstOrNull ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(character, style: const TextStyle(fontSize: 38)),
                const SizedBox(height: 3),
                Text(
                  entry == null ? '' : '${entry!.strokeCount} 画',
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
