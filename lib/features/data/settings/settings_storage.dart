import '../../domain/appearance.dart';
import '../../domain/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'bundled_skin_loader.dart';
import '../../../core/storage/versioned_record.dart';
import '../../../core/storage/storage_diagnostics.dart';
import '../legacy_preferences.dart';
import '../preference_transactions.dart';
import '../preferences_record_storage.dart';
import 'settings_codec.dart';
import 'settings_manifest.dart';
import 'skin_archive.dart';

class SettingsStorage {
  SettingsStorage(
      {Future<List<ImportedSkin>> Function()? loadBundledSkins,
      this.diagnostics,
      RecordStorage Function(SharedPreferences)? recordStorage})
      : _loadBundledSkins = loadBundledSkins ?? BundledSkinLoader.loadAll,
        _recordStorage = recordStorage ?? PreferencesRecordStorage.new,
        _skins = SkinArchive(diagnostics: diagnostics);
  final StorageDiagnostics? diagnostics;
  final Future<List<ImportedSkin>> Function() _loadBundledSkins;
  final RecordStorage Function(SharedPreferences) _recordStorage;
  final SkinArchive _skins;

  Future<void> _validateReferences(
      SettingsManifest manifest, SharedPreferences prefs) async {
    await _skins.read(manifest.skinArchive, prefs);
  }

  Future<StoredRecord<SettingsManifest>?> _read(
          RecordStorage storage, SharedPreferences prefs) =>
      diagnostics == null
          ? SettingsManifest.record.read(storage,
              validateReferences: (value) => _validateReferences(value, prefs))
          : diagnostics!.read(SettingsManifest.record, storage, '显示设置',
              validateReferences: (value) => _validateReferences(value, prefs));

  Future<void> _collectArchives(
      RecordStorage storage, SharedPreferences prefs) async {
    try {
      final current = await _read(storage, prefs);
      if (current?.recovered == true) {
        return; // Keep every archive while primary is damaged.
      }
      final previous = await SettingsManifest.record.readRecovery(storage,
          validateReferences: (value) => _validateReferences(value, prefs));
      await _skins.collectUnused({
        if (current?.value.skinArchive case final archive?) archive,
        if (previous?.value.skinArchive case final archive?) archive,
      }, prefs);
      diagnostics?.clear('settings.archiveCleanup');
    } on Object {
      diagnostics?.report(const StorageIssue('settings.archiveCleanup', '皮肤资源',
          StorageIssueKind.cleanup, '未使用的皮肤资源暂未清理，现有设置不受影响。下次加载或保存时会重试。'));
    }
  }

  Map<String, Object?> _legacyValues(SharedPreferences prefs) => {
        for (final key in SettingsCodec.encode(const AppSettings()).keys)
          if (prefs.containsKey(key)) key: prefs.get(key),
        if (!prefs.containsKey(PreferencesKeys.activeImportedSkin))
          PreferencesKeys.activeImportedSkin: _skins.legacyActiveName(prefs),
      };

  /// Explicit startup migration, separate from reads. Legacy keys/archives are
  /// retained intact. The manifest is the sole migration and seed completion
  /// marker; a failed write leaves initialization retryable.
  Future<void> initialize() =>
      PreferenceTransactions.write('settings', (prefs) async {
        final storage = _recordStorage(prefs);
        final current = await _read(storage, prefs);
        if (current?.value.bundledSkinsSeeded == true) {
          diagnostics?.clear('settings.bundledSkins');
          await _collectArchives(storage, prefs);
          return;
        }
        final legacy = current == null;
        final skins = legacy
            ? _skins.legacy(prefs)
            : await _skins.read(current.value.skinArchive, prefs);
        final values = Map<String, Object?>.of(
            current?.value.values ?? _legacyValues(prefs));
        if (legacy &&
            values[PreferencesKeys.activeImportedSkin] == null &&
            skins.isNotEmpty) {
          values[PreferencesKeys.activeImportedSkin] = skins.first.name;
        }
        var seeded =
            legacy && prefs.get(PreferencesKeys.bundledSkinsSeeded) == true;
        final nextSkins = [...skins];
        if (!seeded) {
          try {
            for (final bundled in await _loadBundledSkins()) {
              if (!nextSkins.any((skin) => skin.name == bundled.name)) {
                nextSkins.add(bundled);
              }
            }
            seeded = true;
            diagnostics?.clear('settings.bundledSkins');
          } on Object {
            // Optional bundled artwork must not prevent loading personal settings.
            // The manifest retains false; the next explicit initialization retries.
            diagnostics?.report(const StorageIssue(
                'settings.bundledSkins',
                '内置皮肤',
                StorageIssueKind.optionalAssets,
                '内置皮肤加载失败，个人设置仍然可用；可重试加载。'));
          }
        }
        if (!legacy && !seeded) return;
        final archive = await _skins.prepare(
            List.unmodifiable(nextSkins), prefs,
            revision: (current?.revision ?? 0) + 1,
            previous: current?.value.skinArchive);
        await SettingsManifest.record.commit(
            storage,
            SettingsManifest(
                values: SettingsCodec.encode(
                    SettingsCodec.decode(values, nextSkins)),
                skinArchive: archive,
                bundledSkinsSeeded: seeded),
            validateReferences: (value) => _validateReferences(value, prefs));
        diagnostics?.resolve(SettingsManifest.record.key);
        await _collectArchives(storage, prefs);
      });

  Future<AppSettings> read() async {
    final prefs = await PreferenceTransactions.fresh();
    final current = await _read(_recordStorage(prefs), prefs);
    if (current == null) {
      return SettingsCodec.decode(_legacyValues(prefs), _skins.legacy(prefs));
    }
    return SettingsCodec.decode(current.value.values,
        await _skins.read(current.value.skinArchive, prefs));
  }

  Future<void> save(AppSettings settings) =>
      PreferenceTransactions.write('settings', (prefs) async {
        final storage = _recordStorage(prefs);
        final current = await _read(storage, prefs);
        final archive = await _skins.prepare(settings.importedSkins, prefs,
            revision: (current?.revision ?? 0) + 1,
            previous: current?.value.skinArchive);
        await SettingsManifest.record.commit(
            storage,
            SettingsManifest(
                values: SettingsCodec.encode(settings),
                skinArchive: archive,
                bundledSkinsSeeded: current?.value.bundledSkinsSeeded ??
                    prefs.get(PreferencesKeys.bundledSkinsSeeded) == true),
            validateReferences: (value) => _validateReferences(value, prefs));
        diagnostics?.resolve(SettingsManifest.record.key);
        await _collectArchives(storage, prefs);
      });

  /// The floating engine needs this small policy value, never the Hive archive.
  static Future<bool> keepsHistory(SharedPreferences prefs) async {
    final current =
        await SettingsManifest.record.read(PreferencesRecordStorage(prefs));
    return (current?.value.values[PreferencesKeys.keepHistory] ??
            prefs.get(PreferencesKeys.keepHistory)) !=
        false;
  }
}
