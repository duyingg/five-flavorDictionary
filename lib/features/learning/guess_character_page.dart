import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/learning_providers.dart';
import '../../core/widgets/common_widgets.dart';
import 'application/guess_game.dart';
import 'pinyin_choice_pool.dart';

class GuessCharacterPage extends ConsumerStatefulWidget {
  const GuessCharacterPage({super.key});
  @override
  ConsumerState<GuessCharacterPage> createState() => _GuessCharacterPageState();
}

class _GuessCharacterPageState extends ConsumerState<GuessCharacterPage> {
  final _session = Object();
  @override
  Widget build(BuildContext context) {
    final game = ref.watch(guessGameProvider(_session));
    final controller = ref.read(guessGameProvider(_session).notifier);
    return Scaffold(
      appBar: AppBar(title: const Text('猜汉字')),
      body: game.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(
            child: TextButton(
                onPressed: controller.retryLoad,
                child: const Text('字库或进度读取失败，点击重试'))),
        data: (round) {
          if (round.pool.isEmpty) {
            return const EmptyState(title: '暂无题目', message: '当前字库中没有符合条件的题目');
          }
          if (round.current == null) {
            return const EmptyState(title: '全部猜完了', message: '当前字库中的汉字已经全部猜出');
          }
          return ResponsiveContent(
              maxWidth: 620,
              child: _GuessQuestion(
                  key: ValueKey(round.current!.character),
                  round: round,
                  onSkip: controller.skip,
                  onAnswer: controller.answer,
                  onRetrySave: controller.retrySave));
        },
      ),
    );
  }
}

class _GuessQuestion extends StatefulWidget {
  const _GuessQuestion(
      {required this.round,
      required this.onSkip,
      required this.onAnswer,
      required this.onRetrySave,
      super.key});
  final GuessRound round;
  final VoidCallback onSkip;
  final ValueChanged<String?> onAnswer;
  final VoidCallback onRetrySave;
  @override
  State<_GuessQuestion> createState() => _GuessQuestionState();
}

class _GuessQuestionState extends State<_GuessQuestion> {
  bool showHint = false;
  @override
  Widget build(BuildContext context) {
    final round = widget.round;
    final entry = round.current!;
    return ListView(padding: const EdgeInsets.all(24), children: [
      if (round.failure case final failure?)
        TextButton(
            onPressed: round.saving ? null : widget.onRetrySave,
            child: Text('“${failure.character}”的进度保存失败，点击重试')),
      Card(
          child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(children: [
                Row(children: [
                  Text('当前已猜出 ${round.guessed.length} 字',
                      style: TextStyle(
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant)),
                  const Spacer(),
                  TextButton.icon(
                      onPressed: round.saving || round.failure != null
                          ? null
                          : widget.onSkip,
                      icon: const Icon(Icons.casino_outlined),
                      label: const Text('换一个')),
                ]),
                Text('选择这个汉字的声母、韵母和声调',
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant)),
                Text(entry.character, style: const TextStyle(fontSize: 100)),
                IgnorePointer(
                    ignoring: round.saving ||
                        round.correct == true ||
                        round.failure != null,
                    child: PinyinChoicePool(
                        acceptedReadings: entry.pinyin,
                        onAnswer: widget.onAnswer)),
                const SizedBox(height: 20),
                Row(children: [
                  OutlinedButton.icon(
                      onPressed: () => setState(() => showHint = !showHint),
                      icon: const Icon(Icons.lightbulb_outline),
                      label: Text(showHint ? '收起提示' : '提示')),
                  const Spacer(),
                ]),
                if (showHint) ...[
                  const Divider(height: 30),
                  const Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text('文字语义')),
                  if (entry.senses.isNotEmpty)
                    Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(entry.senses
                            .map((sense) => sense.definition)
                            .join('\n')))
                  else
                    const SizedBox(height: 48),
                ],
                if (round.correct != null) ...[
                  const SizedBox(height: 18),
                  Text(round.correct! ? '回答正确' : '读音或声调不正确',
                      style: TextStyle(
                          color: round.correct!
                              ? Colors.green
                              : Theme.of(context).colorScheme.error,
                          fontWeight: FontWeight.w600)),
                ],
                if (round.saving) const Text('正在保存进度…'),
              ]))),
    ]);
  }
}
