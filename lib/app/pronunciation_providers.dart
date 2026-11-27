import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const mandarinPronunciationAssetDirectory = 'assets/audio/mandarin_syllables/';

final mandarinPronunciationAssetsProvider =
    FutureProvider<Set<String>>((ref) async {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  return {
    for (final path in manifest.listAssets())
      if (path.startsWith(mandarinPronunciationAssetDirectory) &&
          path.endsWith('.mp3'))
        path,
  };
});
