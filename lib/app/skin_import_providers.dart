import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../features/data/settings/bundled_skin_loader.dart';
import '../features/data/settings/skin_package_loader.dart';
import '../features/profile/application/import_skin.dart';
import 'user_state_providers.dart';

final bundledSkinNamesProvider =
    Provider<Set<String>>((ref) => BundledSkinLoader.names);
final importSkinProvider = Provider((ref) => ImportSkin(
    parse: SkinPackageLoader.parse,
    commit: (change) =>
        ref.read(settingsControllerProvider.notifier).setSettings(change)));
