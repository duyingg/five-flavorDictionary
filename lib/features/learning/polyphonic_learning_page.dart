import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/polyphonic_providers.dart';
import '../../core/widgets/common_widgets.dart';
import 'polyphonic_challenge_page.dart';
import 'polyphonic_endless_page.dart';

class PolyphonicLearningPage extends ConsumerWidget {
  const PolyphonicLearningPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('多音字学习')),
        body: ResponsiveContent(
          maxWidth: 680,
          child: ListView(padding: const EdgeInsets.all(24), children: [
            Text(
              '选择学习方式',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            const SizedBox(height: 20),
            _PolyphonicModeCard(
              icon: Icons.route_outlined,
              title: '闯关',
              progress: '已完成 ${ref.watch(polyphonicChallengeLevelProvider)} 关',
              description: '猜出多音字的全部读音',
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const PolyphonicChallengePage(),
              )),
            ),
            const SizedBox(height: 16),
            _PolyphonicModeCard(
              icon: Icons.refresh,
              title: '无尽模式',
              progress:
                  '当前第 ${ref.watch(polyphonicEndlessCorrectProvider) ~/ 10 + 1} 轮',
              description: '随机挑战，关卡会随着轮次增加难度',
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const PolyphonicEndlessPage(),
              )),
            ),
          ]),
        ),
      );
}

class _PolyphonicModeCard extends StatelessWidget {
  const _PolyphonicModeCard({
    required this.icon,
    required this.title,
    required this.progress,
    required this.description,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String progress;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon,
                      color: Theme.of(context).colorScheme.primary, size: 29),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(title,
                              style: Theme.of(context).textTheme.titleLarge),
                          const Spacer(),
                          Text(
                            progress,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Text(
                        description,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right,
                    color: Theme.of(context).colorScheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      );
}
