import 'appearance.dart';
import 'daily_content.dart';
import 'script.dart';

class AppSettings {
  const AppSettings({
    this.dailyContentType = DailyContentType.character,
    this.fontScale = AppFontScale.standard,
    this.keepSearchHistory = true,
    this.experimentalFeaturesEnabled = false,
    this.clipboardSearchEnabled = false,
    this.floatingSearchEnabled = false,
    this.leftHanded = false,
    this.reduceDecoration = false,
    this.fullPoetryLibrary = false,
    this.globalHanLookupEnabled = true,
    this.scriptDisplay = ScriptDisplay.simplified,
    this.maxCharacterLevel = 3,
    this.skin = AppSkin.parchment,
    this.importedSkin,
    this.importedSkins = const [],
    this.sidebarWidth = 68,
    this.showPinyin = true,
    this.characterPronunciationEnabled = true,
    this.showZhuyin = true,
    this.showWubi = true,
    this.showRadical = true,
    this.showStrokeCount = true,
    this.showStructure = true,
    this.showUnicode = true,
    this.showScriptRelations = true,
    this.showCharacterLevel = true,
    this.showFavorites = true,
    this.showParagraphNumbers = true,
    this.showAnnotationMarkers = true,
    this.showStrokeOrder = true,
  });
  final DailyContentType dailyContentType;
  final AppFontScale fontScale;
  final bool keepSearchHistory;
  final bool experimentalFeaturesEnabled;
  final bool clipboardSearchEnabled;

  /// Legacy value retained only for the one-time floating settings migration.
  final bool floatingSearchEnabled;
  final bool leftHanded;
  final bool reduceDecoration;
  final bool fullPoetryLibrary;
  final bool globalHanLookupEnabled;
  final ScriptDisplay scriptDisplay;
  final int maxCharacterLevel;
  final AppSkin skin;
  final ImportedSkin? importedSkin;
  final List<ImportedSkin> importedSkins;
  final double sidebarWidth;
  final bool showPinyin;
  final bool characterPronunciationEnabled;
  final bool showZhuyin;
  final bool showWubi;
  final bool showRadical;
  final bool showStrokeCount;
  final bool showStructure;
  final bool showUnicode;
  final bool showScriptRelations;
  final bool showCharacterLevel;
  final bool showFavorites;
  final bool showParagraphNumbers;
  final bool showAnnotationMarkers;
  final bool showStrokeOrder;

  AppSettings copyWith({
    DailyContentType? dailyContentType,
    AppFontScale? fontScale,
    bool? keepSearchHistory,
    bool? experimentalFeaturesEnabled,
    bool? clipboardSearchEnabled,
    bool? floatingSearchEnabled,
    bool? leftHanded,
    bool? reduceDecoration,
    bool? fullPoetryLibrary,
    bool? globalHanLookupEnabled,
    ScriptDisplay? scriptDisplay,
    int? maxCharacterLevel,
    AppSkin? skin,
    ImportedSkin? importedSkin,
    List<ImportedSkin>? importedSkins,
    bool clearImportedSkin = false,
    double? sidebarWidth,
    bool? showPinyin,
    bool? characterPronunciationEnabled,
    bool? showZhuyin,
    bool? showWubi,
    bool? showRadical,
    bool? showStrokeCount,
    bool? showStructure,
    bool? showUnicode,
    bool? showScriptRelations,
    bool? showCharacterLevel,
    bool? showFavorites,
    bool? showParagraphNumbers,
    bool? showAnnotationMarkers,
    bool? showStrokeOrder,
  }) =>
      AppSettings(
        dailyContentType: dailyContentType ?? this.dailyContentType,
        fontScale: fontScale ?? this.fontScale,
        keepSearchHistory: keepSearchHistory ?? this.keepSearchHistory,
        experimentalFeaturesEnabled:
            experimentalFeaturesEnabled ?? this.experimentalFeaturesEnabled,
        clipboardSearchEnabled:
            clipboardSearchEnabled ?? this.clipboardSearchEnabled,
        floatingSearchEnabled:
            floatingSearchEnabled ?? this.floatingSearchEnabled,
        leftHanded: leftHanded ?? this.leftHanded,
        reduceDecoration: reduceDecoration ?? this.reduceDecoration,
        fullPoetryLibrary: fullPoetryLibrary ?? this.fullPoetryLibrary,
        globalHanLookupEnabled:
            globalHanLookupEnabled ?? this.globalHanLookupEnabled,
        scriptDisplay: scriptDisplay ?? this.scriptDisplay,
        maxCharacterLevel: maxCharacterLevel ?? this.maxCharacterLevel,
        skin: skin ?? this.skin,
        importedSkin:
            clearImportedSkin ? null : importedSkin ?? this.importedSkin,
        importedSkins: importedSkins ?? this.importedSkins,
        sidebarWidth: sidebarWidth ?? this.sidebarWidth,
        showPinyin: showPinyin ?? this.showPinyin,
        characterPronunciationEnabled:
            characterPronunciationEnabled ?? this.characterPronunciationEnabled,
        showZhuyin: showZhuyin ?? this.showZhuyin,
        showWubi: showWubi ?? this.showWubi,
        showRadical: showRadical ?? this.showRadical,
        showStrokeCount: showStrokeCount ?? this.showStrokeCount,
        showStructure: showStructure ?? this.showStructure,
        showUnicode: showUnicode ?? this.showUnicode,
        showScriptRelations: showScriptRelations ?? this.showScriptRelations,
        showCharacterLevel: showCharacterLevel ?? this.showCharacterLevel,
        showFavorites: showFavorites ?? this.showFavorites,
        showParagraphNumbers: showParagraphNumbers ?? this.showParagraphNumbers,
        showAnnotationMarkers:
            showAnnotationMarkers ?? this.showAnnotationMarkers,
        showStrokeOrder: showStrokeOrder ?? this.showStrokeOrder,
      );
}
