import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/culture_providers.dart';
import '../../app/repository_providers.dart';
import '../domain/culture_content.dart';

class CultureModeSelector extends ConsumerWidget {
  const CultureModeSelector({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modes = ref.watch(cultureDisplayModeProvider);
    return SegmentedButton<CultureDisplayMode>(
      style: const ButtonStyle(
        visualDensity: VisualDensity.compact,
        padding: WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 7, vertical: 4)),
        textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12)),
      ),
      showSelectedIcon: false,
      segments: [
        for (final value in [
          CultureDisplayMode.reading,
          CultureDisplayMode.translation
        ])
          ButtonSegment(value: value, label: Text(value.label)),
      ],
      multiSelectionEnabled: true,
      selected: modes,
      emptySelectionAllowed: true,
      onSelectionChanged: (value) {
        ref.read(cultureDisplayModeProvider.notifier).state = value;
      },
    );
  }
}

void closeCultureTranslation(WidgetRef ref) {
  ref.read(cultureDisplayModeProvider.notifier).state = {
    for (final mode in ref.read(cultureDisplayModeProvider))
      if (mode == CultureDisplayMode.reading) mode,
  };
}

Widget cultureScriptConversionStatus(WidgetRef ref) =>
    ref.watch(hanScriptConverterProvider).hasError
        ? Center(
            child: TextButton(
                onPressed: () => ref.invalidate(hanScriptConverterProvider),
                child: const Text('简繁转换加载失败，点击重试')))
        : const Center(child: CircularProgressIndicator());
