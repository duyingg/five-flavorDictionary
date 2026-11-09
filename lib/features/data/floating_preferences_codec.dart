import '../domain/appearance.dart';
import 'dart:convert';

import '../../core/storage/versioned_record.dart';
import '../domain/floating_preferences.dart';
import 'floating_settings_snapshot.dart';

abstract final class FloatingPreferencesCodec {
  static const legacyKey = 'v3.floating.preferences';

  static Map<String, Object> encode(FloatingPreferences value) {
    final d = value.display;
    return {
      'enabled': value.enabled,
      'showSearchBox': value.showSearchBox,
      'ocrMagnifierEnabled': value.ocrMagnifierEnabled,
      'ocrRecognitionEnabled': value.ocrRecognitionEnabled,
      'textExtractionEnabled': value.textExtractionEnabled,
      'opacity': value.opacity,
      'windowWidth': value.windowWidth,
      'windowHeight': value.windowHeight,
      'display': {
        'fontScale': d.fontScale.name,
        'showPinyin': d.showPinyin,
        'showZhuyin': d.showZhuyin,
        'showWubi': d.showWubi,
        'showRadical': d.showRadical,
        'showStrokeCount': d.showStrokeCount,
        'showStructure': d.showStructure,
        'showUnicode': d.showUnicode,
        'showScriptRelations': d.showScriptRelations,
        'showCharacterLevel': d.showCharacterLevel,
        'showStrokeOrder': d.showStrokeOrder,
        'clipboardSearchEnabled': d.clipboardSearchEnabled,
        'globalHanLookupEnabled': d.globalHanLookupEnabled,
      }
    };
  }

  static FloatingPreferences decode(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['display'] is! Map<String, dynamic>) {
      throw const FormatException('Invalid floating preferences');
    }
    try {
      final d = value['display'] as Map<String, dynamic>;
      final scale = AppFontScale.values
          .where((s) => s.name == d['fontScale'])
          .firstOrNull;
      if (scale == null) {
        throw const FormatException('Invalid floating font scale');
      }
      return _window(
          value,
          FloatingDisplayOptions(
              fontScale: scale,
              showPinyin: d['showPinyin'] as bool,
              showZhuyin: d['showZhuyin'] as bool,
              showWubi: d['showWubi'] as bool,
              showRadical: d['showRadical'] as bool,
              showStrokeCount: d['showStrokeCount'] as bool,
              showStructure: d['showStructure'] as bool,
              showUnicode: d['showUnicode'] as bool,
              showScriptRelations: d['showScriptRelations'] as bool,
              showCharacterLevel: d['showCharacterLevel'] as bool,
              showStrokeOrder: d['showStrokeOrder'] as bool,
              clipboardSearchEnabled: d['clipboardSearchEnabled'] as bool,
              globalHanLookupEnabled: d['globalHanLookupEnabled'] as bool));
    } on TypeError {
      throw const FormatException('Invalid floating preferences fields');
    }
  }

  static double _number(Map<String, dynamic> json, String key, double fallback,
      double min, double max) {
    final raw = json[key];
    if (raw == null) return fallback;
    if (raw is! num || !raw.isFinite) {
      throw FormatException('Invalid floating $key');
    }
    return raw.toDouble().clamp(min, max);
  }

  static FloatingPreferences _window(
          Map<String, dynamic> json, FloatingDisplayOptions display) =>
      FloatingPreferences(
          enabled: json['enabled'] as bool? ?? false,
          showSearchBox: json['showSearchBox'] as bool? ?? true,
          ocrMagnifierEnabled: json['ocrMagnifierEnabled'] as bool? ?? true,
          ocrRecognitionEnabled: json['ocrRecognitionEnabled'] as bool? ?? true,
          textExtractionEnabled: json['textExtractionEnabled'] as bool? ?? true,
          opacity: _number(json, 'opacity', 1, .2, 1),
          windowWidth: _number(json, 'windowWidth', 1, .6, 1),
          windowHeight: _number(json, 'windowHeight', .4, .35, .95),
          display: display);

  static FloatingPreferences legacy(Object source) {
    try {
      final json = jsonDecode(source as String) as Map<String, dynamic>;
      final revision = json['defaultsRevision'] as int? ?? 1;
      if (revision > 2) throw UnsupportedRecordVersion(legacyKey, revision);
      final old = FloatingSettingsSnapshot.decode(json['display'] as String);
      var display = FloatingDisplayOptions.fromPrevious(old);
      if (revision < 2 &&
          old.showPinyin &&
          old.showRadical &&
          old.showZhuyin &&
          old.showWubi &&
          old.showStrokeCount &&
          old.showStructure &&
          old.showUnicode &&
          old.showStrokeOrder &&
          old.showScriptRelations &&
          old.showCharacterLevel &&
          old.showFavorites) {
        display = FloatingDisplayOptions(
            fontScale: old.fontScale,
            clipboardSearchEnabled: old.clipboardSearchEnabled,
            globalHanLookupEnabled: old.globalHanLookupEnabled);
      }
      var value = _window(json, display);
      if (revision < 2) {
        value = value.copyWith(
            windowWidth:
                (value.windowWidth - .95).abs() < .0001 ? 1 : value.windowWidth,
            windowHeight: (value.windowHeight - .78).abs() < .0001
                ? .4
                : value.windowHeight);
      }
      return value;
    } on TypeError {
      throw const FormatException('Invalid legacy floating preferences');
    }
  }
}
