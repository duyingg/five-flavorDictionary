import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/async/serial_task_queue.dart';
import '../features/domain/floating_preferences.dart';
import 'user_state_providers.dart';
import 'storage_providers.dart';

final floatingPreferencesProvider =
    AsyncNotifierProvider<FloatingPreferencesController, FloatingPreferences>(
        FloatingPreferencesController.new);

class FloatingPreferencesController extends AsyncNotifier<FloatingPreferences> {
  final _writes = SerialTaskQueue();
  @override
  Future<FloatingPreferences> build() async {
    final repository = ref.read(floatingPreferencesRepositoryProvider);
    final existing = await repository.read();
    if (existing != null) return repository.initialize(existing);
    // Initial migration from global settings is resolved outside the native
    // write transaction; settings initialization may itself require that lock.
    final previous = await ref.read(settingsControllerProvider.future);
    return repository.initialize(FloatingPreferences(
        enabled: previous.experimentalFeaturesEnabled &&
            previous.floatingSearchEnabled,
        display: FloatingDisplayOptions(
            fontScale: previous.fontScale,
            globalHanLookupEnabled: previous.globalHanLookupEnabled)));
  }

  Future<void> setPreferences(
          FloatingPreferences Function(FloatingPreferences) change) =>
      _writes.add(() async {
        await future;
        final next = await ref
            .read(floatingPreferencesRepositoryProvider)
            .update(change);
        state = AsyncData(next);
      });

  Future<void> setDisplay(
          FloatingDisplayOptions Function(FloatingDisplayOptions) change) =>
      setPreferences(
          (current) => current.copyWith(display: change(current.display)));
}
