import '../features/domain/sentence_note.dart';
import '../features/domain/app_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/async/serial_task_queue.dart';
import 'storage_providers.dart';

class SettingsController extends AsyncNotifier<AppSettings> {
  final _writes = SerialTaskQueue();

  @override
  Future<AppSettings> build() async {
    final storage = ref.read(preferencesStoreProvider);
    await storage.initializeSettings();
    return storage.loadSettings();
  }

  Future<void> setSettings(AppSettings Function(AppSettings) change) =>
      _writes.add(() async {
        // Read after earlier writes finish, including initial asynchronous load.
        // Failed edits never become the input to a later successful edit.
        final previous = await future;
        final next = change(previous);
        if (identical(next, previous)) return;
        await ref.read(preferencesStoreProvider).saveSettings(next);
        state = AsyncData(next);
      });

  Future<void> reset() => setSettings(
        (current) => AppSettings(importedSkins: current.importedSkins),
      );

  Future<void> reload() => _writes.add(() async {
        await _settled(future);
        final storage = ref.read(preferencesStoreProvider);
        await storage.initializeSettings();
        state = AsyncData(await storage.loadSettings());
      });
}

final settingsControllerProvider =
    AsyncNotifierProvider<SettingsController, AppSettings>(
        SettingsController.new);

class FavoritesController extends AsyncNotifier<Set<String>> {
  final _writes = SerialTaskQueue();

  @override
  Future<Set<String>> build() =>
      ref.read(preferencesStoreProvider).loadFavorites();

  Future<void> toggle(String value) => _writes.add(() async {
        await ref.read(favoritesControllerProvider.future);
        final next =
            await ref.read(preferencesStoreProvider).toggleFavorite(value);
        state = AsyncData(next);
      });

  Future<void> clear() => _writes.add(() async {
        await ref.read(favoritesControllerProvider.future);
        await ref.read(preferencesStoreProvider).saveFavorites({});
        state = const AsyncData({});
      });

  Future<void> refreshFromStorage() => _writes.add(() async {
        await _settled(future);
        state =
            AsyncData(await ref.read(preferencesStoreProvider).loadFavorites());
      });
}

final favoritesControllerProvider =
    AsyncNotifierProvider<FavoritesController, Set<String>>(
        FavoritesController.new);

class SearchHistoryController extends AsyncNotifier<List<String>> {
  final _writes = SerialTaskQueue();

  @override
  Future<List<String>> build() =>
      ref.read(preferencesStoreProvider).loadSearchHistory();

  Future<void> add(String character) => _writes.add(() async {
        await ref.read(searchHistoryControllerProvider.future);
        final settings = await ref.read(settingsControllerProvider.future);
        if (!settings.keepSearchHistory) return;
        state = AsyncData(await ref
            .read(preferencesStoreProvider)
            .addSearchHistory(character));
      });

  Future<void> clear() => _writes.add(() async {
        await ref.read(searchHistoryControllerProvider.future);
        await ref.read(preferencesStoreProvider).saveSearchHistory(const []);
        state = const AsyncData([]);
      });

  Future<void> refreshFromStorage() => _writes.add(() async {
        await _settled(future);
        state = AsyncData(
            await ref.read(preferencesStoreProvider).loadSearchHistory());
      });
}

final searchHistoryControllerProvider =
    AsyncNotifierProvider<SearchHistoryController, List<String>>(
  SearchHistoryController.new,
);

class SentenceNotesController extends AsyncNotifier<List<SentenceNote>> {
  final _writes = SerialTaskQueue();

  @override
  Future<List<SentenceNote>> build() =>
      ref.read(preferencesStoreProvider).loadSentenceNotes();

  Future<void> refreshFromStorage() => _writes.add(() async {
        await _settled(future);
        state = AsyncData(
            await ref.read(preferencesStoreProvider).loadSentenceNotes());
      });

  Future<void> add(String character, String content) => _writes.add(() async {
        final previous = await future;
        final now = DateTime.now();
        await _save([
          SentenceNote(
            id: now.microsecondsSinceEpoch.toString(),
            character: character,
            content: content,
            createdAt: now,
          ),
          ...previous,
        ]);
      });

  Future<void> removeAll(Set<String> ids) {
    final selected = Set<String>.of(ids);
    return _writes.add(() async {
      if (selected.isEmpty) return;
      final previous = await future;
      await _save([
        for (final note in previous)
          if (!selected.contains(note.id)) note,
      ]);
    });
  }

  Future<void> _save(List<SentenceNote> next) async {
    await ref.read(preferencesStoreProvider).saveSentenceNotes(next);
    state = AsyncData(next);
  }
}

final sentenceNotesControllerProvider =
    AsyncNotifierProvider<SentenceNotesController, List<SentenceNote>>(
  SentenceNotesController.new,
);

// Wait until Riverpod has published the initial load before replacing its state.
// A prior read failure must not prevent an explicit fresh read. Only that prior
// result is observed here: the new read still propagates its own failure.
Future<void> _settled<T>(Future<T> pending) =>
    pending.then<void>((_) {}, onError: (Object error, StackTrace stack) {});
