import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/app/storage_providers.dart';
import 'package:wuwei_dictionary/app/user_state_providers.dart';
import 'package:wuwei_dictionary/features/data/preferences_store.dart';
import 'package:wuwei_dictionary/features/domain/app_settings.dart';

class _Store extends PreferencesStore {
  final favoriteLoads = <Completer<Set<String>>>[];
  final historyLoads = <Completer<List<String>>>[];
  final settingLoads = <Completer<AppSettings>>[];
  @override
  Future<void> initializeSettings() async {}
  @override
  Future<AppSettings> loadSettings() {
    final load = Completer<AppSettings>();
    settingLoads.add(load);
    return load.future;
  }

  @override
  Future<Set<String>> loadFavorites() {
    final load = Completer<Set<String>>();
    favoriteLoads.add(load);
    return load.future;
  }

  @override
  Future<List<String>> loadSearchHistory() {
    final load = Completer<List<String>>();
    historyLoads.add(load);
    return load.future;
  }
}

Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  late _Store store;
  late ProviderContainer container;
  setUp(() {
    store = _Store();
    container = ProviderContainer(overrides: [
      preferencesStoreProvider.overrideWithValue(store),
    ]);
  });
  tearDown(() => container.dispose());

  test(
      'favorites recover after first load failure; a later refresh failure remains retryable',
      () async {
    final controller = container.read(favoritesControllerProvider.notifier);
    final failed = expectLater(
        container.read(favoritesControllerProvider.future), throwsStateError);
    store.favoriteLoads.single.completeError(StateError('unavailable'));
    await failed;
    final refresh = controller.refreshFromStorage();
    await flush();
    expect(store.favoriteLoads.length, 2);
    store.favoriteLoads.last.complete({'甲'});
    await refresh;
    expect(container.read(favoritesControllerProvider).requireValue, {'甲'});

    final secondFailure =
        expectLater(controller.refreshFromStorage(), throwsStateError);
    await flush();
    store.favoriteLoads.last.completeError(StateError('still unavailable'));
    await secondFailure;
    expect(container.read(favoritesControllerProvider).requireValue, {'甲'});
    final retry = controller.refreshFromStorage();
    await flush();
    store.favoriteLoads.last.complete({'甲', '乙'});
    await retry;
    expect(
        container.read(favoritesControllerProvider).requireValue, {'甲', '乙'});
  });

  test(
      'history refresh waits for a pending initial failure and then reads fresh',
      () async {
    final controller = container.read(searchHistoryControllerProvider.notifier);
    final failed = expectLater(
        container.read(searchHistoryControllerProvider.future),
        throwsStateError);
    final refresh = controller.refreshFromStorage();
    await flush();
    expect(store.historyLoads.length, 1);
    store.historyLoads.single.completeError(StateError('initial failure'));
    await failed;
    await flush();
    expect(store.historyLoads.length, 2);
    store.historyLoads.last.complete(['新']);
    await refresh;
    await container.pump();
    expect(container.read(searchHistoryControllerProvider).requireValue, ['新']);
  });

  test(
      'settings reload cannot race an older initial load into the visible state',
      () async {
    final controller = container.read(settingsControllerProvider.notifier);
    await flush();
    final refresh = controller.reload();
    await flush();
    expect(store.settingLoads.length, 1);
    store.settingLoads.single.complete(const AppSettings(showPinyin: true));
    await flush();
    expect(store.settingLoads.length, 2);
    store.settingLoads.last.complete(const AppSettings(showPinyin: false));
    await refresh;
    await container.pump();
    expect(container.read(settingsControllerProvider).requireValue.showPinyin,
        isFalse);
  });

  test('settings reload can replace an initial read error', () async {
    final controller = container.read(settingsControllerProvider.notifier);
    final failed = expectLater(
        container.read(settingsControllerProvider.future), throwsStateError);
    await flush();
    store.settingLoads.single.completeError(StateError('initial failure'));
    await failed;
    final refresh = controller.reload();
    await flush();
    store.settingLoads.last.complete(const AppSettings());
    await refresh;
    expect(container.read(settingsControllerProvider).hasError, isFalse);
  });
}
