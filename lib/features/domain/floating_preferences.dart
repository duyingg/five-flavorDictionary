import 'appearance.dart';
import 'app_settings.dart';

/// Only choices owned by the floating reader. Theme, history policy, script and
/// favorites remain owned by global settings and are resolved at the platform boundary.
class FloatingDisplayOptions {
  const FloatingDisplayOptions(
      {this.fontScale = AppFontScale.standard,
      this.showPinyin = true,
      this.showZhuyin = false,
      this.showWubi = false,
      this.showRadical = true,
      this.showStrokeCount = false,
      this.showStructure = false,
      this.showUnicode = false,
      this.showScriptRelations = false,
      this.showCharacterLevel = false,
      this.showStrokeOrder = false,
      this.clipboardSearchEnabled = false,
      this.globalHanLookupEnabled = true});
  final AppFontScale fontScale;
  final bool showPinyin,
      showZhuyin,
      showWubi,
      showRadical,
      showStrokeCount,
      showStructure,
      showUnicode,
      showScriptRelations,
      showCharacterLevel,
      showStrokeOrder,
      clipboardSearchEnabled,
      globalHanLookupEnabled;

  FloatingDisplayOptions copyWith(
          {AppFontScale? fontScale,
          bool? showPinyin,
          bool? showZhuyin,
          bool? showWubi,
          bool? showRadical,
          bool? showStrokeCount,
          bool? showStructure,
          bool? showUnicode,
          bool? showScriptRelations,
          bool? showCharacterLevel,
          bool? showStrokeOrder,
          bool? clipboardSearchEnabled,
          bool? globalHanLookupEnabled}) =>
      FloatingDisplayOptions(
          fontScale: fontScale ?? this.fontScale,
          showPinyin: showPinyin ?? this.showPinyin,
          showZhuyin: showZhuyin ?? this.showZhuyin,
          showWubi: showWubi ?? this.showWubi,
          showRadical: showRadical ?? this.showRadical,
          showStrokeCount: showStrokeCount ?? this.showStrokeCount,
          showStructure: showStructure ?? this.showStructure,
          showUnicode: showUnicode ?? this.showUnicode,
          showScriptRelations: showScriptRelations ?? this.showScriptRelations,
          showCharacterLevel: showCharacterLevel ?? this.showCharacterLevel,
          showStrokeOrder: showStrokeOrder ?? this.showStrokeOrder,
          clipboardSearchEnabled:
              clipboardSearchEnabled ?? this.clipboardSearchEnabled,
          globalHanLookupEnabled:
              globalHanLookupEnabled ?? this.globalHanLookupEnabled);

  AppSettings resolve(AppSettings global) => global.copyWith(
      fontScale: fontScale,
      showPinyin: showPinyin,
      showZhuyin: showZhuyin,
      showWubi: showWubi,
      showRadical: showRadical,
      showStrokeCount: showStrokeCount,
      showStructure: showStructure,
      showUnicode: showUnicode,
      showScriptRelations: showScriptRelations,
      showCharacterLevel: showCharacterLevel,
      showStrokeOrder: showStrokeOrder,
      clipboardSearchEnabled: clipboardSearchEnabled,
      globalHanLookupEnabled: globalHanLookupEnabled,
      experimentalFeaturesEnabled: false,
      floatingSearchEnabled: false,
      leftHanded: global.experimentalFeaturesEnabled && global.leftHanded,
      importedSkins: const []);

  factory FloatingDisplayOptions.fromPrevious(AppSettings value) =>
      FloatingDisplayOptions(
          fontScale: value.fontScale,
          showPinyin: value.showPinyin,
          showZhuyin: value.showZhuyin,
          showWubi: value.showWubi,
          showRadical: value.showRadical,
          showStrokeCount: value.showStrokeCount,
          showStructure: value.showStructure,
          showUnicode: value.showUnicode,
          showScriptRelations: value.showScriptRelations,
          showCharacterLevel: value.showCharacterLevel,
          showStrokeOrder: value.showStrokeOrder,
          clipboardSearchEnabled: value.clipboardSearchEnabled,
          globalHanLookupEnabled: value.globalHanLookupEnabled);
}

class FloatingPreferences {
  const FloatingPreferences(
      {this.enabled = false,
      this.showSearchBox = true,
      this.ocrMagnifierEnabled = true,
      this.ocrRecognitionEnabled = true,
      this.textExtractionEnabled = true,
      this.opacity = 1,
      this.windowWidth = 1,
      this.windowHeight = .4,
      this.display = const FloatingDisplayOptions()});
  final bool enabled,
      showSearchBox,
      ocrMagnifierEnabled,
      ocrRecognitionEnabled,
      textExtractionEnabled;
  final double opacity, windowWidth, windowHeight;
  final FloatingDisplayOptions display;

  static final fallbackDisplay = const FloatingDisplayOptions()
      .resolve(const AppSettings(showFavorites: false));

  FloatingPreferences copyWith(
          {bool? enabled,
          bool? showSearchBox,
          bool? ocrMagnifierEnabled,
          bool? ocrRecognitionEnabled,
          bool? textExtractionEnabled,
          double? opacity,
          double? windowWidth,
          double? windowHeight,
          FloatingDisplayOptions? display}) =>
      FloatingPreferences(
          enabled: enabled ?? this.enabled,
          showSearchBox: showSearchBox ?? this.showSearchBox,
          ocrMagnifierEnabled: ocrMagnifierEnabled ?? this.ocrMagnifierEnabled,
          ocrRecognitionEnabled:
              ocrRecognitionEnabled ?? this.ocrRecognitionEnabled,
          textExtractionEnabled:
              textExtractionEnabled ?? this.textExtractionEnabled,
          opacity: (opacity ?? this.opacity).clamp(.2, 1),
          windowWidth: (windowWidth ?? this.windowWidth).clamp(.6, 1),
          windowHeight: (windowHeight ?? this.windowHeight).clamp(.35, .95),
          display: display ?? this.display);
}

abstract interface class FloatingPreferencesRepository {
  Future<FloatingPreferences?> read();
  Future<FloatingPreferences> initialize(FloatingPreferences initial);
  Future<FloatingPreferences> update(
      FloatingPreferences Function(FloatingPreferences) change);
}
