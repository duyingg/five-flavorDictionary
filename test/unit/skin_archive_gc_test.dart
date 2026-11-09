import 'package:wuwei_dictionary/features/domain/appearance.dart';
import 'package:wuwei_dictionary/features/domain/app_settings.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/core/storage/storage_diagnostics.dart';
import 'package:wuwei_dictionary/core/storage/versioned_record.dart';
import 'package:wuwei_dictionary/features/data/legacy_preferences.dart';
import 'package:wuwei_dictionary/features/data/preferences_record_storage.dart';
import 'package:wuwei_dictionary/features/data/settings/settings_manifest.dart';
import 'package:wuwei_dictionary/features/data/settings/settings_storage.dart';
import 'package:wuwei_dictionary/features/data/settings/skin_archive.dart';

ImportedSkin _skin(String name) => ImportedSkin(
    name: name,
    description: '',
    background: 0xffeeeeee,
    surface: 0xffffffff,
    primary: 0xff111111,
    secondary: 0xff222222,
    text: 0xff000000,
    border: 0xffdddddd);
AppSettings _settings(String name) {
  final skin = _skin(name);
  return AppSettings(
      skin: AppSkin.imported, importedSkin: skin, importedSkins: [skin]);
}

class _FailingStorage implements RecordStorage {
  _FailingStorage(this.delegate, this.fail);
  final RecordStorage delegate;
  final bool Function() fail;
  @override
  Future<String?> read(String key) => delegate.read(key);
  @override
  Future<void> write(String key, String value) {
    if (fail() && key == SettingsManifest.record.key) {
      throw StateError('commit failed');
    }
    return delegate.write(key, value);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(
      {PreferencesKeys.bundledSkinsSeeded: true}));
  test(
      'collection retains the current and recovery skins and never touches legacy or unrelated values',
      () async {
    final store = SettingsStorage();
    await store.save(_settings('甲'));
    await store.save(_settings('乙'));
    await store.save(_settings('丙'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().where((key) => key.startsWith('archive-v4-')),
        hasLength(2));
    await prefs.setString('archive-v4-999', 'orphan');
    await prefs.setString('archive-v4-user-data', 'unrelated');
    await prefs.setString('imported_skins_v2', 'legacy');
    await store.initialize();
    expect(prefs.containsKey('archive-v4-999'), isFalse);
    expect(prefs.getString('archive-v4-user-data'), 'unrelated');
    expect(prefs.getString('imported_skins_v2'), 'legacy');
    await prefs.setString(SettingsManifest.record.key, '{broken');
    expect((await SettingsStorage().read()).importedSkin!.name, '乙');
  });
  test(
      'failed prepare leaves an orphan which a later explicit initialization safely collects',
      () async {
    var fail = false;
    final store = SettingsStorage(
        recordStorage: (prefs) =>
            _FailingStorage(PreferencesRecordStorage(prefs), () => fail));
    await store.save(_settings('甲'));
    fail = true;
    await expectLater(store.save(_settings('乙')), throwsStateError);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().where((key) => key.startsWith('archive-v4-')),
        hasLength(2));
    fail = false;
    await store.initialize();
    expect(prefs.getKeys().where((key) => key.startsWith('archive-v4-')),
        hasLength(1));
    expect((await store.read()).importedSkin!.name, '甲');
  });
  test(
      'an unreadable recovery manifest suspends collection instead of guessing live references',
      () async {
    final diagnostics = StorageDiagnostics();
    final store = SettingsStorage(diagnostics: diagnostics);
    await store.save(_settings('甲'));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(SettingsManifest.record.backupKey, '{broken');
    await prefs.setString('archive-v4-999', 'unknown ownership');
    await store.initialize();
    expect(prefs.getString('archive-v4-999'), 'unknown ownership');
    expect(diagnostics.issues.single.kind, StorageIssueKind.cleanup);
    expect((await store.read()).importedSkin!.name, '甲');
    diagnostics.close();
  });
  test(
      'damaged referenced skin recovers the complete previous settings without overwriting its archive',
      () async {
    await SettingsStorage().save(_settings('甲').copyWith(showPinyin: false));
    await SettingsStorage().save(_settings('乙').copyWith(showPinyin: true));
    final prefs = await SharedPreferences.getInstance();
    final primary =
        (await SettingsManifest.record.read(PreferencesRecordStorage(prefs)))!;
    final damagedArchive = primary.value.skinArchive!.substring(6);
    await prefs.setString(damagedArchive, '{damaged skin');
    final diagnostics = StorageDiagnostics();
    var fail = true;
    final store = SettingsStorage(
        diagnostics: diagnostics,
        recordStorage: (prefs) =>
            _FailingStorage(PreferencesRecordStorage(prefs), () => fail));
    final recovered = await store.read();
    expect(recovered.importedSkin!.name, '甲');
    expect(recovered.showPinyin, isFalse);
    expect(
        diagnostics.issues
            .any((issue) => issue.kind == StorageIssueKind.recovered),
        isTrue);
    await expectLater(store.save(_settings('丙')), throwsStateError);
    expect(prefs.getString(damagedArchive), '{damaged skin');
    expect((await SettingsStorage().read()).importedSkin!.name, '甲');
    fail = false;
    await store.save(_settings('丙'));
    expect((await SettingsStorage().read()).importedSkin!.name, '丙');
    await prefs.setString(SettingsManifest.record.key, '{broken');
    expect((await SettingsStorage().read()).importedSkin!.name, '甲');
    diagnostics.close();
  });
  test(
      'missing both referenced archives fails closed and preserves both manifests',
      () async {
    await SettingsStorage().save(_settings('甲'));
    await SettingsStorage().save(_settings('乙'));
    final prefs = await SharedPreferences.getInstance();
    final primary = prefs.getString(SettingsManifest.record.key);
    final recovery = prefs.getString(SettingsManifest.record.backupKey);
    for (final key in prefs
        .getKeys()
        .where((key) => key.startsWith('archive-v4-'))
        .toList()) {
      await prefs.remove(key);
    }
    await expectLater(SettingsStorage().read(), throwsA(isA<CorruptRecord>()));
    await expectLater(SettingsStorage().save(const AppSettings()),
        throwsA(isA<CorruptRecord>()));
    expect(prefs.getString(SettingsManifest.record.key), primary);
    expect(prefs.getString(SettingsManifest.record.backupKey), recovery);
  });
  test(
      'wrong-typed committed settings recover as one record instead of silently defaulting fields',
      () async {
    final store = SettingsStorage();
    await store
        .save(const AppSettings(skin: AppSkin.jade, keepSearchHistory: false));
    await store
        .save(const AppSettings(skin: AppSkin.night, keepSearchHistory: true));
    final prefs = await SharedPreferences.getInstance();
    final corrupt = jsonDecode(prefs.getString(SettingsManifest.record.key)!)
        as Map<String, dynamic>;
    ((corrupt['data'] as Map)['values'] as Map)[PreferencesKeys.keepHistory] =
        'false';
    final raw = jsonEncode(corrupt);
    await prefs.setString(SettingsManifest.record.key, raw);
    final recovered = await store.read();
    expect(recovered.skin, AppSkin.jade);
    expect(recovered.keepSearchHistory, isFalse);
    expect(prefs.getString(SettingsManifest.record.key), raw);
  });
  test('Hive archive collection obeys the same two-commit reference rules',
      () async {
    final directory = await Directory.systemTemp.createTemp('wuwei-skin-gc-');
    Hive.init(directory.path);
    final box = await Hive.openBox<String>(SkinArchive.boxName);
    try {
      final store = SettingsStorage();
      await store.save(_settings('甲'));
      await store.save(_settings('乙'));
      await store.save(_settings('丙'));
      expect(box.keys.where((key) => (key as String).startsWith('archive-v4-')),
          hasLength(2));
      await box.put('imported_skins_v2', 'legacy');
      await box.put('archive-v4-999', 'orphan');
      await store.initialize();
      expect(box.containsKey('archive-v4-999'), isFalse);
      expect(box.get('imported_skins_v2'), 'legacy');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(SettingsManifest.record.key, '{broken');
      expect((await SettingsStorage().read()).importedSkin!.name, '乙');
    } finally {
      await box.close();
      // Only the fresh directory owned by this test may be removed.
      expect(
          directory.absolute.parent.path, Directory.systemTemp.absolute.path);
      await directory.delete(recursive: true);
    }
  });
}
