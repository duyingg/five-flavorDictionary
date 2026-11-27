import '../../domain/script.dart';
import '../../domain/daily_content.dart';
import '../../domain/appearance.dart';
import '../../domain/app_settings.dart';
import '../legacy_preferences.dart';

/// Small settings only; large skin resources are stored in a separate archive.
abstract final class SettingsCodec {
  static const _characterPronunciation = 'characterPronunciationEnabled';

  /// New snapshots have an explicit schema. Tolerant per-field defaults below
  /// are reserved for legacy import, not for hiding damage to a committed record.
  static void validateSnapshot(Map<String, Object?> values) {
    for (final entry in encode(const AppSettings()).entries) {
      // Earlier committed snapshots predate this setting.
      if (entry.key == _characterPronunciation &&
          !values.containsKey(entry.key)) {
        continue;
      }
      final value = values[entry.key];
      final expected = entry.value;
      final valid = values.containsKey(entry.key) &&
          switch (expected) {
            bool() => value is bool,
            int() => value is int,
            double() => value is num && value.isFinite,
            String() => value is String,
            null => value == null || value is String,
            _ => false,
          };
      if (!valid) throw FormatException('Invalid settings field', entry.key);
    }
    void enumeration(String key, Iterable<Enum> options) {
      if (!options.any((option) => option.name == values[key])) {
        throw FormatException('Invalid settings enum', key);
      }
    }

    enumeration(PreferencesKeys.dailyType, DailyContentType.values);
    enumeration(PreferencesKeys.fontScale, AppFontScale.values);
    enumeration(PreferencesKeys.scriptDisplay, ScriptDisplay.values);
    enumeration(PreferencesKeys.skin, AppSkin.values);
    final level = values[PreferencesKeys.maxCharacterLevel] as int;
    final width = values[PreferencesKeys.sidebarWidth] as num;
    if (level < 1 || level > 3 || width < 48 || width > 120) {
      throw const FormatException('Invalid settings range');
    }
  }

  static Map<String, Object?> encode(AppSettings value) => {
        PreferencesKeys.dailyType: value.dailyContentType.name,
        PreferencesKeys.fontScale: value.fontScale.name,
        PreferencesKeys.keepHistory: value.keepSearchHistory,
        PreferencesKeys.experimentalFeatures: value.experimentalFeaturesEnabled,
        PreferencesKeys.clipboardSearch: value.clipboardSearchEnabled,
        PreferencesKeys.floatingSearch: value.floatingSearchEnabled,
        PreferencesKeys.leftHanded: value.leftHanded,
        PreferencesKeys.reduceDecoration: value.reduceDecoration,
        PreferencesKeys.fullPoetryLibrary: value.fullPoetryLibrary,
        PreferencesKeys.globalHanLookup: value.globalHanLookupEnabled,
        PreferencesKeys.scriptDisplay: value.scriptDisplay.name,
        PreferencesKeys.maxCharacterLevel: value.maxCharacterLevel,
        PreferencesKeys.skin: value.skin.name,
        PreferencesKeys.activeImportedSkin: value.importedSkin?.name,
        PreferencesKeys.sidebarWidth: value.sidebarWidth,
        PreferencesKeys.showPinyin: value.showPinyin,
        _characterPronunciation: value.characterPronunciationEnabled,
        PreferencesKeys.showZhuyin: value.showZhuyin,
        PreferencesKeys.showWubi: value.showWubi,
        PreferencesKeys.showRadical: value.showRadical,
        PreferencesKeys.showStrokeCount: value.showStrokeCount,
        PreferencesKeys.showStructure: value.showStructure,
        PreferencesKeys.showUnicode: value.showUnicode,
        PreferencesKeys.showScriptRelations: value.showScriptRelations,
        PreferencesKeys.showCharacterLevel: value.showCharacterLevel,
        PreferencesKeys.showFavorites: value.showFavorites,
        PreferencesKeys.showParagraphNumbers: value.showParagraphNumbers,
        PreferencesKeys.showAnnotationMarkers: value.showAnnotationMarkers,
        PreferencesKeys.showStrokeOrder: value.showStrokeOrder,
      };

  static AppSettings decode(
      Map<String, Object?> values, List<ImportedSkin> importedSkins) {
    T? read<T>(String key) => values[key] is T ? values[key] as T : null;
    double? number(String key) => read<num>(key)?.toDouble();
    final storedSkin = read<String>(PreferencesKeys.skin) ?? 'parchment';
    final selectedSkin =
        AppSkin.values.where((value) => value.name == storedSkin).firstOrNull;
    final activeName = read<String>(PreferencesKeys.activeImportedSkin);
    final importedSkin = importedSkins
            .where((skin) => skin.name == activeName)
            .firstOrNull ??
        (selectedSkin == AppSkin.imported ? importedSkins.firstOrNull : null);
    return AppSettings(
      dailyContentType: _enumValue(DailyContentType.values,
          read<String>(PreferencesKeys.dailyType), DailyContentType.character),
      fontScale: _enumValue(AppFontScale.values,
          read<String>(PreferencesKeys.fontScale), AppFontScale.standard),
      keepSearchHistory: read<bool>(PreferencesKeys.keepHistory) ?? true,
      experimentalFeaturesEnabled:
          read<bool>(PreferencesKeys.experimentalFeatures) ?? false,
      clipboardSearchEnabled:
          read<bool>(PreferencesKeys.clipboardSearch) ?? false,
      floatingSearchEnabled:
          read<bool>(PreferencesKeys.floatingSearch) ?? false,
      leftHanded: read<bool>(PreferencesKeys.leftHanded) ?? false,
      reduceDecoration: read<bool>(PreferencesKeys.reduceDecoration) ?? false,
      fullPoetryLibrary: read<bool>(PreferencesKeys.fullPoetryLibrary) ?? false,
      globalHanLookupEnabled:
          read<bool>(PreferencesKeys.globalHanLookup) ?? true,
      scriptDisplay: _enumValue(
          ScriptDisplay.values,
          read<String>(PreferencesKeys.scriptDisplay),
          ScriptDisplay.simplified),
      maxCharacterLevel:
          (read<int>(PreferencesKeys.maxCharacterLevel) ?? 3).clamp(1, 3),
      skin: selectedSkin == AppSkin.imported && importedSkin == null
          ? AppSkin.parchment
          : selectedSkin ?? AppSkin.parchment,
      importedSkin: importedSkin,
      importedSkins: importedSkins,
      sidebarWidth: _finiteWidth(number(PreferencesKeys.sidebarWidth))
          .clamp(48, 120)
          .toDouble(),
      showPinyin: read<bool>(PreferencesKeys.showPinyin) ?? true,
      characterPronunciationEnabled:
          read<bool>(_characterPronunciation) ?? true,
      showZhuyin: read<bool>(PreferencesKeys.showZhuyin) ?? true,
      showWubi: read<bool>(PreferencesKeys.showWubi) ?? true,
      showRadical: read<bool>(PreferencesKeys.showRadical) ?? true,
      showStrokeCount: read<bool>(PreferencesKeys.showStrokeCount) ?? true,
      showStructure: read<bool>(PreferencesKeys.showStructure) ?? true,
      showUnicode: read<bool>(PreferencesKeys.showUnicode) ?? true,
      showScriptRelations:
          read<bool>(PreferencesKeys.showScriptRelations) ?? true,
      showCharacterLevel:
          read<bool>(PreferencesKeys.showCharacterLevel) ?? true,
      showFavorites: read<bool>(PreferencesKeys.showFavorites) ?? true,
      showParagraphNumbers:
          read<bool>(PreferencesKeys.showParagraphNumbers) ?? true,
      showAnnotationMarkers:
          read<bool>(PreferencesKeys.showAnnotationMarkers) ?? true,
      showStrokeOrder: read<bool>(PreferencesKeys.showStrokeOrder) ?? true,
    );
  }
}

T _enumValue<T extends Enum>(List<T> values, String? name, T fallback) =>
    values.where((value) => value.name == name).firstOrNull ?? fallback;
double _finiteWidth(double? value) =>
    value != null && value.isFinite ? value : 68;
