import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/data/preference_transactions.dart';
import 'user_state_providers.dart';
import 'storage_providers.dart';
import '../core/storage/storage_diagnostics.dart';

/// Keeps provider state fresh when another Flutter engine changes shared data.
class PreferenceSyncRegion extends ConsumerStatefulWidget {
  const PreferenceSyncRegion({required this.child, super.key});
  final Widget child;

  @override
  ConsumerState<PreferenceSyncRegion> createState() =>
      _PreferenceSyncRegionState();
}

class _PreferenceSyncRegionState extends ConsumerState<PreferenceSyncRegion>
    with WidgetsBindingObserver {
  StreamSubscription<String>? _changes;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _changes = PreferenceTransactions.changes.listen(_refresh);
  }

  void _refresh(String group) {
    if (!mounted || (group != 'favorites' && group != 'history')) return;
    final operation = group == 'favorites'
        ? ref.read(favoritesControllerProvider.notifier).refreshFromStorage()
        : ref
            .read(searchHistoryControllerProvider.notifier)
            .refreshFromStorage();
    final diagnostics = ref.read(storageDiagnosticsProvider);
    unawaited(operation.then<void>((_) => diagnostics.clear('sync.$group'),
        onError: (Object error, StackTrace stack) => diagnostics.report(
            StorageIssue('sync.$group', group == 'favorites' ? '收藏' : '查询历史',
                StorageIssueKind.unavailable, '另一窗口的数据变更暂未同步，请在相应页面重新加载。'))));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh('favorites');
      _refresh('history');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _changes?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
