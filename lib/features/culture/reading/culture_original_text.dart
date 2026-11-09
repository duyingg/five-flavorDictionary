import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/learning_providers.dart';
import '../../reading/presentation/reading_text.dart';

class CultureOriginalText extends ConsumerWidget {
  const CultureOriginalText(
      {required this.text,
      required this.showPinyin,
      this.readings,
      this.onRetryReadings,
      this.style = const TextStyle(fontSize: 18, height: 2),
      super.key});
  final String text;
  final bool showPinyin;
  final Future<List<String>>? readings;
  final VoidCallback? onRetryReadings;
  final TextStyle style;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ReadingText(
        text: text,
        showPinyin: showPinyin,
        style: style,
        onRetryReadings: onRetryReadings ??
            (readings == null
                ? () => ref.invalidate(contextualPinyinProvider(text))
                : null),
        readings: showPinyin
            ? readings ?? ref.watch(contextualPinyinProvider(text).future)
            : null,
      );
}
