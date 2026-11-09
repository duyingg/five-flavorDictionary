import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/storage/storage_diagnostics.dart';
import 'user_state_providers.dart';
import 'storage_providers.dart';

class StorageStatusRegion extends ConsumerWidget {
  const StorageStatusRegion(
      {required this.child, required this.navigatorKey, super.key});
  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final issues =
        ref.watch(storageIssuesProvider).valueOrNull ?? const <StorageIssue>[];
    if (issues.isEmpty) return child;
    return Column(children: [
      Material(
          color: Theme.of(context).colorScheme.secondaryContainer,
          child: SafeArea(
              bottom: false,
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(children: [
                    const Icon(Icons.info_outline),
                    const SizedBox(width: 8),
                    const Expanded(child: Text('本机数据有恢复或加载提示')),
                    TextButton(
                        onPressed: () {
                          final context = navigatorKey.currentContext;
                          if (context != null && context.mounted) {
                            showDialog<void>(
                                context: context,
                                builder: (_) => const _StorageStatusDialog());
                          }
                        },
                        child: const Text('查看')),
                  ])))),
      Expanded(child: child),
    ]);
  }
}

class _StorageStatusDialog extends ConsumerStatefulWidget {
  const _StorageStatusDialog();
  @override
  ConsumerState<_StorageStatusDialog> createState() =>
      _StorageStatusDialogState();
}

class _StorageStatusDialogState extends ConsumerState<_StorageStatusDialog> {
  bool _retrying = false;
  String? _retryError;
  Future<void> _retrySkins() async {
    setState(() {
      _retrying = true;
      _retryError = null;
    });
    try {
      await ref.read(settingsControllerProvider.notifier).reload();
    } on Object {
      if (mounted) setState(() => _retryError = '暂时无法重新加载，请稍后重试。');
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final issues =
        ref.watch(storageIssuesProvider).valueOrNull ?? const <StorageIssue>[];
    return AlertDialog(
        title: const Text('本机数据状态'),
        content: SingleChildScrollView(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              if (issues.isEmpty) const Text('当前没有待处理的提示。'),
              for (final issue in issues)
                Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(issue.area,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          Text(issue.message),
                        ])),
              if (_retryError != null) Text(_retryError!),
            ])),
        actions: [
          if (issues.any((issue) =>
              issue.kind == StorageIssueKind.optionalAssets ||
              issue.kind == StorageIssueKind.cleanup))
            TextButton(
                onPressed: _retrying ? null : _retrySkins,
                child: Text(_retrying ? '正在重试…' : '重试皮肤加载')),
          TextButton(
              onPressed: () {
                final diagnostics = ref.read(storageDiagnosticsProvider);
                for (final issue in issues) {
                  diagnostics.clear(issue.id);
                }
                Navigator.of(context).pop();
              },
              child: const Text('知道了')),
        ]);
  }
}
