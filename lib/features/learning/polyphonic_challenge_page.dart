import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/polyphonic_providers.dart';
import '../../core/widgets/common_widgets.dart';
import 'application/polyphonic_challenge.dart';
import 'pinyin_choice_pool.dart';

class PolyphonicChallengePage extends ConsumerStatefulWidget {
  const PolyphonicChallengePage({super.key});
  @override
  ConsumerState<PolyphonicChallengePage> createState() => _ChallengePageState();
}

class _ChallengePageState extends ConsumerState<PolyphonicChallengePage> {
  final _session = Object();

  Future<void> _answer(PolyphonicChallengeRound round, String? reading) async {
    final controller = ref.read(polyphonicChallengeProvider(_session).notifier);
    final accepted = controller.answer(round.identity, reading);
    if (accepted == null) return;
    final lesson = accepted.lesson!;
    final index = accepted.reading;
    final meaning =
        index < lesson.meanings.length ? lesson.meanings[index] : '';
    await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
              icon:
                  const Icon(Icons.check_circle, color: Colors.green, size: 42),
              title: const Text('本音达成'),
              content: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(lesson.phrases[index],
                    style: const TextStyle(
                        fontSize: 28, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Text('${lesson.character} · ${lesson.readings[index]}'),
                const Divider(height: 28),
                Text(meaning.isEmpty ? '当前字典尚未收录该读音的释义。' : meaning,
                    style: const TextStyle(height: 1.6)),
              ])),
              actions: [
                FilledButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: Text(accepted.lastReading ? '下一关' : '下一个读音'))
              ],
            ));
    if (mounted) controller.acknowledge(accepted.identity);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('多音字闯关')),
        body: ref.watch(polyphonicChallengeProvider(_session)).when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) => Center(
                  child: TextButton(
                      onPressed: () => ref
                          .read(polyphonicChallengeProvider(_session).notifier)
                          .load(),
                      child: const Text('关卡加载失败，点击重试'))),
              data: (round) {
                if (round.lessons.isEmpty) {
                  return const EmptyState(
                      title: '暂无关卡', message: '题库中没有可学习的关卡');
                }
                if (round.complete) {
                  return const Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.emoji_events, size: 72),
                    SizedBox(height: 16),
                    Text('已通关', style: TextStyle(fontSize: 30))
                  ]));
                }
                final lesson = round.lesson!;
                final guessed = round.guessed;
                return ResponsiveContent(
                    maxWidth: 620,
                    child:
                        ListView(padding: const EdgeInsets.all(24), children: [
                      Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 12,
                          children: [
                            Text('本关汉字：${lesson.character}',
                                style: Theme.of(context).textTheme.titleMedium),
                            Text('第 ${round.level + 1} 关'),
                            Text('共 ${round.lessons.length} 关'),
                          ]),
                      const SizedBox(height: 20),
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(28),
                              child: Column(children: [
                                Text('请选择词组中“${lesson.character}”的读音'),
                                const SizedBox(height: 18),
                                Text(lesson.phrases[round.reading],
                                    style: const TextStyle(
                                        fontSize: 48,
                                        fontWeight: FontWeight.w600)),
                                const SizedBox(height: 22),
                                Wrap(spacing: 10, runSpacing: 10, children: [
                                  for (var index = 0;
                                      index < lesson.readings.length;
                                      index++)
                                    Container(
                                        width: 88,
                                        height: 42,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                            border: Border.all(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .primary),
                                            borderRadius:
                                                BorderRadius.circular(8)),
                                        child: Text(index < guessed.length
                                            ? guessed[index]
                                            : '')),
                                ]),
                                const SizedBox(height: 24),
                                PinyinChoicePool(
                                    key: ValueKey(round.identity),
                                    acceptedReadings: [
                                      lesson.readings[round.reading]
                                    ],
                                    onAnswer: (value) => _answer(round, value)),
                                if (round.correct != null) ...[
                                  const SizedBox(height: 14),
                                  Text(round.correct! ? '回答正确' : '当前词组的读音不正确',
                                      style: TextStyle(
                                          color: round.correct!
                                              ? Colors.green
                                              : Theme.of(context)
                                                  .colorScheme
                                                  .error)),
                                ],
                              ]))),
                    ]));
              },
            ),
      );
}
