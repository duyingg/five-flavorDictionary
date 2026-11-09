import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/polyphonic_providers.dart';
import '../../core/widgets/common_widgets.dart';
import 'application/polyphonic_endless.dart';
import 'pinyin_choice_pool.dart';

class PolyphonicEndlessPage extends ConsumerStatefulWidget {
  const PolyphonicEndlessPage({super.key});
  @override
  ConsumerState<PolyphonicEndlessPage> createState() => _EndlessPageState();
}

class _EndlessPageState extends ConsumerState<PolyphonicEndlessPage> {
  final _session = Object();
  void _reload() =>
      ref.read(polyphonicEndlessProvider(_session).notifier).load();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('多音字无尽模式')),
        body: ref.watch(polyphonicEndlessProvider(_session)).when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) => Center(
                  child: TextButton(
                      onPressed: _reload, child: const Text('题库加载失败，点击重试'))),
              data: (round) {
                final question = round.question;
                if (question == null) {
                  return Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('当前范围暂无可用的多音字'),
                    Text('已猜中 ${round.correctCount} 个'),
                    TextButton(onPressed: _reload, child: const Text('重新加载')),
                  ]));
                }
                final feedback = switch (round.feedback) {
                  PolyphonicAnswer.incorrect => '读音不正确',
                  PolyphonicAnswer.duplicate => '这个读音已答对',
                  PolyphonicAnswer.accepted => '回答正确，继续回答其他读音',
                  PolyphonicAnswer.complete => '全部读音答对',
                  null => null,
                };
                return ResponsiveContent(
                    maxWidth: 620,
                    child:
                        ListView(padding: const EdgeInsets.all(24), children: [
                      Row(children: [
                        Text('第 ${round.correctCount ~/ 10 + 1} 轮',
                            style: Theme.of(context).textTheme.titleLarge),
                        const Spacer(),
                        Text('已猜中 ${round.correctCount} 个'),
                      ]),
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(28),
                              child: Column(children: [
                                const Text('请答出这个字的全部读音'),
                                Text(question.character,
                                    style: const TextStyle(fontSize: 100)),
                                Text(
                                    '已答对 ${round.guessed.length}/${question.readings.length} 个读音'),
                                AbsorbPointer(
                                    absorbing: round.advancing,
                                    child: PinyinChoicePool(
                                        key: ValueKey(round.identity),
                                        acceptedReadings: question.readings,
                                        onAnswer: (reading) => ref
                                            .read(polyphonicEndlessProvider(
                                                    _session)
                                                .notifier)
                                            .answer(round.identity, reading))),
                                if (feedback != null) ...[
                                  const SizedBox(height: 14),
                                  Text(feedback,
                                      style: TextStyle(
                                          color: round.feedback ==
                                                  PolyphonicAnswer.incorrect
                                              ? Theme.of(context)
                                                  .colorScheme
                                                  .error
                                              : Colors.green)),
                                ],
                              ]))),
                    ]));
              },
            ),
      );
}
