import 'package:wuwei_dictionary/features/domain/sentence_note.dart';
import 'package:wuwei_dictionary/features/domain/script.dart';
import 'package:wuwei_dictionary/features/domain/daily_content.dart';
import 'package:wuwei_dictionary/features/domain/app_settings.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/app/user_state_providers.dart';
import 'package:wuwei_dictionary/app/storage_providers.dart';
import 'package:wuwei_dictionary/app/daily_content_providers.dart';
import 'package:wuwei_dictionary/features/data/preferences_store.dart';

class _Store extends PreferencesStore {
  final settingsLoad = Completer<AppSettings>();
  final notesLoad = Completer<List<SentenceNote>>();
  AppSettings? savedSettings;
  List<SentenceNote>? savedNotes;
  int failures = 0;

  @override
  Future<void> initializeSettings() async {}

  @override
  Future<AppSettings> loadSettings() => settingsLoad.future;
  @override
  Future<List<SentenceNote>> loadSentenceNotes() => notesLoad.future;
  @override
  Future<void> saveSettings(AppSettings value) async {
    if (failures > 0) {
      failures--;
      throw StateError('disk unavailable');
    }
    savedSettings = value;
  }

  @override
  Future<void> saveSentenceNotes(List<SentenceNote> values) async {
    if (failures > 0) {
      failures--;
      throw StateError('disk unavailable');
    }
    savedNotes = values;
  }
}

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

  test('display-only edits preserve daily rotation; changing type resets it',
      () async {
    store.settingsLoad.complete(const AppSettings());
    await container.read(settingsControllerProvider.future);
    container.read(dailyRerollProvider.notifier).state = 4;
    final controller = container.read(settingsControllerProvider.notifier);
    await controller.setSettings((s) => s.copyWith(showWubi: false));
    expect(container.read(dailyRerollProvider), 4);
    await controller.setSettings(
        (s) => s.copyWith(dailyContentType: DailyContentType.verse));
    expect(container.read(dailyRerollProvider), 0);
  });

  test('editing before settings load preserves the persisted choices',
      () async {
    final controller = container.read(settingsControllerProvider.notifier);
    final write = controller.setSettings((s) => s.copyWith(showPinyin: false));
    store.settingsLoad.complete(const AppSettings(
      scriptDisplay: ScriptDisplay.traditional,
      keepSearchHistory: false,
    ));
    await write;
    final settings = await container.read(settingsControllerProvider.future);
    expect(settings.scriptDisplay, ScriptDisplay.traditional);
    expect(settings.keepSearchHistory, isFalse);
    expect(settings.showPinyin, isFalse);
    expect(store.savedSettings?.scriptDisplay, ScriptDisplay.traditional);
  });

  test('a failed settings write cannot leak into the next queued edit',
      () async {
    store.settingsLoad.complete(const AppSettings());
    await container.read(settingsControllerProvider.future);
    store.failures = 1;
    final controller = container.read(settingsControllerProvider.notifier);
    final failed = expectLater(
      controller.setSettings((s) => s.copyWith(showPinyin: false)),
      throwsStateError,
    );
    final next = controller.setSettings((s) => s.copyWith(showWubi: false));
    await Future.wait([failed, next]);
    final settings = await container.read(settingsControllerProvider.future);
    expect(settings.showPinyin, isTrue);
    expect(settings.showWubi, isFalse);
    expect(store.savedSettings?.showPinyin, isTrue);
  });

  test('adding a note before load preserves existing notes', () async {
    final controller = container.read(sentenceNotesControllerProvider.notifier);
    final write = controller.add('新', '新句');
    store.notesLoad.complete([
      SentenceNote(
          id: 'old', character: '旧', content: '旧句', createdAt: DateTime(2026)),
    ]);
    await write;
    expect(store.savedNotes?.map((n) => n.content), ['新句', '旧句']);
    expect(
        (await container.read(sentenceNotesControllerProvider.future))
            .map((n) => n.content),
        ['新句', '旧句']);
  });

  test('failed note writes are not resurrected by later queued writes',
      () async {
    store.notesLoad.complete([]);
    await container.read(sentenceNotesControllerProvider.future);
    store.failures = 1;
    final controller = container.read(sentenceNotesControllerProvider.notifier);
    final failed = expectLater(controller.add('错', '失败'), throwsStateError);
    final next = controller.add('成', '成功');
    await Future.wait([failed, next]);
    expect(store.savedNotes?.map((n) => n.content), ['成功']);
  });
}
