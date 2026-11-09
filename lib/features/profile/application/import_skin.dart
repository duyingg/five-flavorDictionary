import 'dart:typed_data';
import '../../domain/app_settings.dart';
import '../../domain/appearance.dart';

class ImportSkin {
  const ImportSkin({required this.parse, required this.commit});
  final ImportedSkin Function(Uint8List bytes, String filename) parse;
  final Future<void> Function(AppSettings Function(AppSettings)) commit;

  Future<ImportedSkin> execute(Uint8List bytes, String filename) async {
    final skin = parse(bytes, filename);
    // Resolve replacements inside the settings transaction, not against the
    // page snapshot from before a file picker/read completed.
    await commit((current) => current.copyWith(
            skin: AppSkin.imported,
            importedSkin: skin,
            importedSkins: [
              for (final existing in current.importedSkins)
                if (existing.name != skin.name) existing,
              skin,
            ]));
    return skin;
  }
}
