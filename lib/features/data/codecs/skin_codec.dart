import '../../domain/appearance.dart';

abstract final class SkinCodec {
  static ImportedSkin decode(Map<String, dynamic> json) {
    final colors = Map<String, dynamic>.from(
      json['colors'] as Map? ?? const <String, dynamic>{},
    );
    final name = json['name']?.toString().trim() ?? '';
    if (name.isEmpty || name.length > 32) {
      throw const FormatException('皮肤名称不能为空且不能超过32个字符');
    }
    int readColor(String key, [int? fallback]) {
      final raw = colors[key]?.toString().trim() ?? '';
      if (raw.isEmpty && fallback != null) return fallback;
      final normalized = raw.startsWith('#') ? raw.substring(1) : raw;
      final value = int.tryParse(normalized, radix: 16);
      if (value == null || (normalized.length != 6 && normalized.length != 8)) {
        throw FormatException('颜色 $key 必须使用 #RRGGBB 或 #AARRGGBB');
      }
      return normalized.length == 6 ? 0xFF000000 | value : value;
    }

    final rawIcons = Map<String, dynamic>.from(
      json['icons'] as Map? ?? const <String, dynamic>{},
    );
    final rawAssets = Map<String, dynamic>.from(
      json['assets'] as Map? ?? const <String, dynamic>{},
    );
    final appearance = Map<String, dynamic>.from(
      json['appearance'] as Map? ?? const <String, dynamic>{},
    );
    double readNumber(String key, double fallback, double min, double max) =>
        ((appearance[key] as num?)?.toDouble() ?? fallback).clamp(min, max);
    return ImportedSkin(
      name: name,
      description: json['description']?.toString().trim().isNotEmpty == true
          ? json['description'].toString().trim()
          : '从本地 JSON 文件导入',
      background: readColor('background'),
      surface: readColor('surface'),
      primary: readColor('primary'),
      secondary: readColor('secondary'),
      text: readColor('text'),
      border: readColor('border'),
      mutedText: readColor('mutedText', 0xFF7D7770),
      onPrimary: readColor('onPrimary', 0xFFFFFFFF),
      error: readColor('error', 0xFFB5483A),
      success: readColor('success', 0xFF32735E),
      icons: {
        for (final entry in rawIcons.entries)
          if (entry.key.length <= 64 && entry.value.toString().length <= 64)
            entry.key: entry.value.toString(),
      },
      assets: {
        for (final entry in rawAssets.entries)
          if (entry.key.length <= 128 &&
              entry.value.toString().length <= 28000000)
            entry.key: entry.value.toString(),
      },
      backgroundAsset: appearance['backgroundAsset']?.toString(),
      backgroundFit: appearance['backgroundFit']?.toString() ?? 'cover',
      backgroundOpacity: readNumber('backgroundOpacity', 1, 0, 1),
      surfaceOpacity: readNumber('surfaceOpacity', 1, 0, 1),
      cardRadius: readNumber('cardRadius', 16, 0, 40),
      inputRadius: readNumber('inputRadius', 14, 0, 40),
      buttonRadius: readNumber('buttonRadius', 12, 0, 40),
      cardElevation: readNumber('cardElevation', 0, 0, 16),
      fontFamily: json['fontFamily']?.toString().trim() ?? '',
    );
  }

  static Map<String, dynamic> encode(ImportedSkin value) => {
        'name': value.name,
        'description': value.description,
        'colors': {
          'background': _hex(value.background),
          'surface': _hex(value.surface),
          'primary': _hex(value.primary),
          'secondary': _hex(value.secondary),
          'text': _hex(value.text),
          'border': _hex(value.border),
          'mutedText': _hex(value.mutedText),
          'onPrimary': _hex(value.onPrimary),
          'error': _hex(value.error),
          'success': _hex(value.success),
        },
        if (value.icons.isNotEmpty) 'icons': value.icons,
        if (value.assets.isNotEmpty) 'assets': value.assets,
        'appearance': {
          if (value.backgroundAsset != null)
            'backgroundAsset': value.backgroundAsset,
          'backgroundFit': value.backgroundFit,
          'backgroundOpacity': value.backgroundOpacity,
          'surfaceOpacity': value.surfaceOpacity,
          'cardRadius': value.cardRadius,
          'inputRadius': value.inputRadius,
          'buttonRadius': value.buttonRadius,
          'cardElevation': value.cardElevation,
        },
        if (value.fontFamily.isNotEmpty) 'fontFamily': value.fontFamily,
      };

  static String _hex(int value) =>
      '#${value.toRadixString(16).padLeft(8, '0').toUpperCase()}';
}
