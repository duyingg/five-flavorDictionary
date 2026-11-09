import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/query_providers.dart';

class LookupHistoryNotice extends ConsumerWidget {
  const LookupHistoryNotice({required this.value, super.key});
  final String value;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(lookupHistoryProvider(value));
    return history.hasError
        ? TextButton(
            onPressed: () => ref.invalidate(lookupHistoryProvider(value)),
            child: const Text('历史记录保存失败，点击重试'),
          )
        : const SizedBox.shrink();
  }
}
