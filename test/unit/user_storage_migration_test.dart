import 'package:wuwei_dictionary/features/domain/appearance.dart';
import 'package:wuwei_dictionary/features/domain/app_settings.dart';
import 'package:wuwei_dictionary/features/data/codecs/skin_codec.dart';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/core/storage/versioned_record.dart';
import 'package:wuwei_dictionary/features/data/preferences_store.dart';
import 'package:wuwei_dictionary/features/data/legacy_preferences.dart';
import 'package:wuwei_dictionary/features/data/preferences_record_storage.dart';
import 'package:wuwei_dictionary/features/data/settings/settings_manifest.dart';
import 'package:wuwei_dictionary/features/data/settings/settings_storage.dart';

const _skin = ImportedSkin(
    name: '个人皮肤',
    description: 'custom',
    background: 0xFFFFFFFF,
    surface: 0xFFFFFFFF,
    primary: 0xFF111111,
    secondary: 0xFF222222,
    text: 0xFF333333,
    border: 0xFF444444,
    assets: {'background': 'data:image/png;base64,AAAA'});

class _FailingStorage implements RecordStorage {
  _FailingStorage(this.delegate, this.failKey);
  final RecordStorage delegate;
  final String? failKey;
  @override
  Future<String?> read(String key) => delegate.read(key);
  @override
  Future<void> write(String key, String value) {
    if (key == failKey) throw StateError('injected commit failure');
    return delegate.write(key, value);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a failed settings commit cannot publish a newly prepared skin archive',
      () async {
    String? failKey;
    final storage = SettingsStorage(
        loadBundledSkins: () async => [],
        recordStorage: (prefs) =>
            _FailingStorage(PreferencesRecordStorage(prefs), failKey));
    await storage.save(const AppSettings(
        skin: AppSkin.imported,
        importedSkin: _skin,
        importedSkins: [_skin],
        showPinyin: false));
    final newer =
        SkinCodec.decode({...SkinCodec.encode(_skin), 'name': '新版皮肤'});
    failKey = SettingsManifest.record.key;
    await expectLater(
        storage.save(AppSettings(
            skin: AppSkin.imported,
            importedSkin: newer,
            importedSkins: [newer],
            showPinyin: true)),
        throwsStateError);
    final previous = await storage.read();
    expect(previous.importedSkin!.name, '个人皮肤');
    expect(previous.importedSkins.map((skin) => skin.name), ['个人皮肤']);
    expect(previous.showPinyin, isFalse);
    failKey = null;
    await storage.save(previous.copyWith(showPinyin: true));
    expect((await storage.read()).importedSkin!.name, '个人皮肤');
  });

  test('legacy active skin selection survives an existing multi-skin archive',
      () async {
    final other =
        SkinCodec.decode({...SkinCodec.encode(_skin), 'name': '其他皮肤'});
    SharedPreferences.setMockInitialValues({
      'imported_skins_v2':
          jsonEncode([SkinCodec.encode(other), SkinCodec.encode(_skin)]),
      PreferencesKeys.importedSkin: jsonEncode(SkinCodec.encode(_skin)),
      PreferencesKeys.skin: 'imported',
      PreferencesKeys.sidebarWidth: double.nan,
    });
    final store = PreferencesStore(loadBundledSkins: () async => []);
    await store.initializeSettings();
    final settings = await store.loadSettings();
    expect(settings.importedSkin!.name, '个人皮肤');
    expect(settings.sidebarWidth, 68);
  });

  test(
      'ordinary reads are side-effect free; explicit initialization is idempotent',
      () async {
    final original = jsonEncode(SkinCodec.encode(_skin));
    SharedPreferences.setMockInitialValues({
      PreferencesKeys.importedSkin: original,
      PreferencesKeys.skin: 'imported',
      PreferencesKeys.keepHistory: false,
    });
    var seeds = 0;
    final store = PreferencesStore(loadBundledSkins: () async {
      seeds++;
      return [];
    });
    final prefs = await SharedPreferences.getInstance();
    final before = {for (final key in prefs.getKeys()) key: prefs.get(key)};
    expect((await store.loadSettings()).keepSearchHistory, isFalse);
    expect({for (final key in prefs.getKeys()) key: prefs.get(key)}, before);
    expect(seeds, 0);
    await store.initializeSettings();
    final committed = prefs.getString(SettingsManifest.record.key);
    await store.initializeSettings();
    expect(prefs.getString(SettingsManifest.record.key), committed);
    expect(prefs.getString(PreferencesKeys.importedSkin), original);
    expect((await store.loadSettings()).importedSkin!.name, _skin.name);
    expect(seeds, 1);
  });

  test('small setting edits reuse a separate immutable skin archive', () async {
    final store = PreferencesStore(loadBundledSkins: () async => []);
    await store.saveSettings(const AppSettings(
        skin: AppSkin.imported, importedSkin: _skin, importedSkins: [_skin]));
    await store.initializeSettings();
    for (var i = 0; i < 15; i++) {
      final current = await store.loadSettings();
      await store.saveSettings(current.copyWith(showPinyin: i.isEven));
    }
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().where((key) => key.startsWith('archive-v4-')),
        hasLength(1));
    expect(prefs.getString(SettingsManifest.record.key),
        isNot(contains('data:image')));
    expect((await PreferencesStore().loadSettings()).importedSkin!.assets,
        _skin.assets);
  });

  test(
      'damaged settings recover one complete commit without mixing legacy fields',
      () async {
    SharedPreferences.setMockInitialValues({PreferencesKeys.skin: 'jade'});
    final store = PreferencesStore(loadBundledSkins: () async => []);
    await store.initializeSettings();
    await store.saveSettings(
        const AppSettings(skin: AppSkin.night, keepSearchHistory: false));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(SettingsManifest.record.key, '{truncated');
    final recovered = await PreferencesStore().loadSettings();
    expect(recovered.skin, AppSkin.jade);
    expect(recovered.keepSearchHistory, isTrue);
    expect(prefs.getString(SettingsManifest.record.key), '{truncated');
    await prefs.setString(SettingsManifest.record.backupKey, '{broken too');
    await expectLater(
        store.saveSettings(const AppSettings()), throwsA(isA<CorruptRecord>()));
    expect(prefs.getString(SettingsManifest.record.key), '{truncated');
  });

  test(
      'two repositories concurrently edit shared collections without lost updates',
      () async {
    SharedPreferences.setMockInitialValues({
      PreferencesKeys.favorites: ['原收藏']
    });
    final main = PreferencesStore(loadBundledSkins: () async => []);
    final floating = PreferencesStore();
    await Future.wait([
      for (var i = 0; i < 50; i++)
        (i.isEven ? main : floating).toggleFavorite('字$i'),
    ]);
    expect(await main.loadFavorites(), hasLength(51));
    expect(
        (await SharedPreferences.getInstance())
            .getStringList(PreferencesKeys.favorites),
        ['原收藏']);
    await Future.wait([
      for (var i = 0; i < 120; i++)
        (i.isEven ? main : floating).addSearchHistory('词$i'),
    ]);
    final history = await main.loadSearchHistory();
    expect(history, hasLength(100));
    expect(history.first, '词119');
    await main.initializeSettings();
    await main.saveSettings(
        (await main.loadSettings()).copyWith(keepSearchHistory: false));
    await floating.addSearchHistory('不记录');
    expect(await main.loadSearchHistory(), history);
  });
}
