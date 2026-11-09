import 'package:wuwei_dictionary/features/domain/script.dart';
import 'package:wuwei_dictionary/features/domain/appearance.dart';
import 'package:wuwei_dictionary/features/domain/app_settings.dart';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/app/floating_preferences_provider.dart';
import 'package:wuwei_dictionary/core/privacy/privacy_policy.dart';
import 'package:wuwei_dictionary/core/storage/versioned_record.dart';
import 'package:wuwei_dictionary/features/data/floating_preferences_codec.dart';
import 'package:wuwei_dictionary/features/data/floating_preferences_storage.dart';
import 'package:wuwei_dictionary/features/data/floating_settings_snapshot.dart';
import 'package:wuwei_dictionary/features/data/preferences_record_storage.dart';
import 'package:wuwei_dictionary/features/data/privacy_consent_storage.dart';
import 'package:wuwei_dictionary/features/domain/floating_preferences.dart';

class _FailingStorage implements RecordStorage {
  _FailingStorage(this.delegate, this.shouldFail);
  final RecordStorage delegate;
  final bool Function(String) shouldFail;
  @override
  Future<String?> read(String key) => delegate.read(key);
  @override
  Future<void> write(String key, String value) {
    if (shouldFail(key)) throw StateError('disk full');
    return delegate.write(key, value);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
      'legacy overlay options migrate explicitly without storing global policy or skins',
      () async {
    final legacy = jsonEncode({
      'defaultsRevision': 2,
      'enabled': true,
      'opacity': .6,
      'windowWidth': .8,
      'windowHeight': .65,
      'display': FloatingSettingsSnapshot.encode(const AppSettings(
          skin: AppSkin.night,
          keepSearchHistory: false,
          scriptDisplay: ScriptDisplay.traditional,
          fontScale: AppFontScale.large,
          showWubi: true,
          clipboardSearchEnabled: true)),
    });
    SharedPreferences.setMockInitialValues(
        {FloatingPreferencesCodec.legacyKey: legacy});
    final store = FloatingPreferencesStorage();
    final before = (await store.read())!;
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(FloatingPreferencesStorage.record.key), isFalse);
    final migrated = await store.initialize(before);
    expect(migrated.enabled, isTrue);
    expect(migrated.display.fontScale, AppFontScale.large);
    expect(migrated.display.clipboardSearchEnabled, isTrue);
    expect(prefs.getString(FloatingPreferencesCodec.legacyKey), legacy);
    final raw = prefs.getString(FloatingPreferencesStorage.record.key)!;
    for (final global in [
      'keepSearchHistory',
      'scriptDisplay',
      'importedSkin',
      'showFavorites',
      'leftHanded'
    ]) {
      expect(raw, isNot(contains(global)));
    }
    final resolved = migrated.display.resolve(const AppSettings(
        skin: AppSkin.jade,
        keepSearchHistory: true,
        showFavorites: false,
        experimentalFeaturesEnabled: true,
        leftHanded: true));
    expect(resolved.skin, AppSkin.jade);
    expect(resolved.keepSearchHistory, isTrue);
    expect(resolved.showFavorites, isFalse);
    expect(resolved.leftHanded, isTrue);
    expect(resolved.showWubi, isTrue);
    expect(resolved.fontScale, AppFontScale.large);
  });
  test(
      'legacy default adjustment is deterministic and does not rewrite its source',
      () async {
    final legacy = jsonEncode({
      'defaultsRevision': 1,
      'windowWidth': .95,
      'windowHeight': .78,
      'display': FloatingSettingsSnapshot.encode(const AppSettings())
    });
    SharedPreferences.setMockInitialValues(
        {FloatingPreferencesCodec.legacyKey: legacy});
    final store = FloatingPreferencesStorage();
    final first = (await store.read())!;
    expect(first.windowWidth, 1);
    expect(first.windowHeight, .4);
    expect(first.display.showPinyin, isTrue);
    expect(first.display.showZhuyin, isFalse);
    await store.initialize(first);
    expect((await store.read())!.display.showZhuyin, isFalse);
    expect(
        (await SharedPreferences.getInstance())
            .getString(FloatingPreferencesCodec.legacyKey),
        legacy);
  });
  test(
      'overlay updates re-read the latest transaction and survive a failed commit',
      () async {
    var fail = false;
    final first = FloatingPreferencesStorage(
        storage: (prefs) => _FailingStorage(PreferencesRecordStorage(prefs),
            (key) => fail && key == FloatingPreferencesStorage.record.key));
    final second = FloatingPreferencesStorage();
    await first.initialize(const FloatingPreferences());
    await Future.wait([
      first.update((s) => s.copyWith(enabled: true)),
      second.update((s) => s.copyWith(opacity: .6)),
    ]);
    expect((await second.read())!.enabled, isTrue);
    expect((await second.read())!.opacity, .6);
    fail = true;
    await expectLater(first.update((s) => s.copyWith(showSearchBox: false)),
        throwsStateError);
    expect((await second.read())!.showSearchBox, isTrue);
    fail = false;
    await first.update((s) => s.copyWith(ocrRecognitionEnabled: false));
    final value = (await second.read())!;
    expect(value.showSearchBox, isTrue);
    expect(value.ocrRecognitionEnabled, isFalse);
    expect(value.opacity, .6);
  });
  test('unsupported overlay storage is never replaced by defaults', () async {
    final source = jsonEncode({'schema': 999, 'revision': 1, 'data': {}});
    SharedPreferences.setMockInitialValues(
        {FloatingPreferencesStorage.record.key: source});
    final store = FloatingPreferencesStorage();
    await expectLater(store.read(), throwsA(isA<UnsupportedRecordVersion>()));
    await expectLater(store.initialize(const FloatingPreferences()),
        throwsA(isA<UnsupportedRecordVersion>()));
    expect(
        (await SharedPreferences.getInstance())
            .getString(FloatingPreferencesStorage.record.key),
        source);
  });
  test(
      'new overlay controller initializes global migration without nesting transactions',
      () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final value = await container.read(floatingPreferencesProvider.future);
    expect(value.enabled, isFalse);
    await container
        .read(floatingPreferencesProvider.notifier)
        .setDisplay((d) => d.copyWith(showWubi: true));
    expect(
        (await FloatingPreferencesStorage().read())!.display.showWubi, isTrue);
  });
  test(
      'legacy consent preserves its actual policy version and unknown timestamp',
      () async {
    SharedPreferences.setMockInitialValues({PrivacyPolicy.acceptedKey: true});
    final store = PrivacyConsentStorage();
    final old = (await store.read())!;
    expect(old.policyVersion, '2026-09-17');
    expect(old.acceptedAt, isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(PrivacyConsentStorage.record.key), isFalse);
    expect(old.policyVersion == '2030-01-01', isFalse);
  });
  test(
      'consent is committed only on successful write and raw legacy state remains untouched',
      () async {
    var fail = true;
    final instant = DateTime.utc(2026, 11, 9, 8);
    final store = PrivacyConsentStorage(
        now: () => instant,
        storage: (prefs) =>
            _FailingStorage(PreferencesRecordStorage(prefs), (key) => fail));
    await expectLater(store.accept(PrivacyPolicy.version), throwsStateError);
    expect(await store.read(), isNull);
    fail = false;
    await store.accept(PrivacyPolicy.version);
    final value = (await store.read())!;
    expect(value.policyVersion, PrivacyPolicy.version);
    expect(value.acceptedAt, instant);
    expect(
        (await SharedPreferences.getInstance()).get(PrivacyPolicy.acceptedKey),
        isNull);
  });
}
