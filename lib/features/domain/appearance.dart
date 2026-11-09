enum AppFontScale { small, standard, large, extraLarge, veryLarge }

extension AppFontScaleValue on AppFontScale {
  String get label => switch (this) {
        AppFontScale.small => '小',
        AppFontScale.standard => '标准',
        AppFontScale.large => '大',
        AppFontScale.extraLarge => '较大',
        AppFontScale.veryLarge => '特大',
      };
  double get factor => switch (this) {
        AppFontScale.small => .9,
        AppFontScale.standard => 1,
        AppFontScale.large => 1.15,
        AppFontScale.extraLarge => 1.3,
        AppFontScale.veryLarge => 1.5,
      };
}

enum AppSkin { parchment, jade, night, imported }

extension AppSkinLabel on AppSkin {
  String get label => switch (this) {
        AppSkin.parchment => '宣纸棕',
        AppSkin.jade => '青玉绿',
        AppSkin.night => '墨夜蓝',
        AppSkin.imported => '导入皮肤',
      };
}

class ImportedSkin {
  const ImportedSkin({
    required this.name,
    required this.description,
    required this.background,
    required this.surface,
    required this.primary,
    required this.secondary,
    required this.text,
    required this.border,
    this.mutedText = 0xFF7D7770,
    this.onPrimary = 0xFFFFFFFF,
    this.error = 0xFFB5483A,
    this.success = 0xFF32735E,
    this.icons = const {},
    this.assets = const {},
    this.backgroundAsset,
    this.backgroundFit = 'cover',
    this.backgroundOpacity = 1,
    this.surfaceOpacity = 1,
    this.cardRadius = 16,
    this.inputRadius = 14,
    this.buttonRadius = 12,
    this.cardElevation = 0,
    this.fontFamily = '',
  });

  final String name;
  final String description;
  final int background;
  final int surface;
  final int primary;
  final int secondary;
  final int text;
  final int border;
  final int mutedText;
  final int onPrimary;
  final int error;
  final int success;
  final Map<String, String> icons;
  final Map<String, String> assets;
  final String? backgroundAsset;
  final String backgroundFit;
  final double backgroundOpacity;
  final double surfaceOpacity;
  final double cardRadius;
  final double inputRadius;
  final double buttonRadius;
  final double cardElevation;
  final String fontFamily;
}
