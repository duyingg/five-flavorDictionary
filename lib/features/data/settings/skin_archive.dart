import '../codecs/skin_codec.dart';
import '../../domain/appearance.dart';
import 'dart:convert';
import 'dart:math';

import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../legacy_preferences.dart';
import '../../../core/storage/storage_diagnostics.dart';

/// Immutable skin archives are prepared before the settings manifest commits.
/// Existing archives are never overwritten, so a failed manifest cannot change
/// either the active skin or the archive referenced by its recovery snapshot.
class SkinArchive {
  SkinArchive({this.diagnostics});
  final StorageDiagnostics? diagnostics;
  static const boxName = 'skin_packages';
  String? _cachedKey;
  List<ImportedSkin>? _cachedSkins;
  final _random = Random.secure();

  Box<String>? get _box =>
      Hive.isBoxOpen(boxName) ? Hive.box<String>(boxName) : null;

  Future<List<ImportedSkin>> read(String? key, SharedPreferences prefs) async {
    if (key == null) return const [];
    if (key == _cachedKey && _cachedSkins != null) return _cachedSkins!;
    final String? encoded;
    if (key.startsWith('hive:')) {
      final box = _box;
      if (box == null) throw StateError('皮肤资源库尚未打开');
      encoded = box.get(key.substring(5));
    } else if (key.startsWith('prefs:')) {
      final raw = prefs.get(key.substring(6));
      if (raw != null && raw is! String) {
        throw const FormatException('Invalid skin archive type');
      }
      encoded = raw as String?;
    } else {
      throw const FormatException('Unknown skin archive');
    }
    if (encoded == null) throw FormatException('Missing skin archive', key);
    final json = jsonDecode(encoded);
    if (json is! List) throw const FormatException('Invalid skin archive');
    final List<ImportedSkin> skins;
    try {
      skins = List<ImportedSkin>.unmodifiable([
        for (final skin in json)
          SkinCodec.decode(Map<String, dynamic>.from(skin as Map)),
      ]);
    } on TypeError {
      throw const FormatException('Invalid skin archive item');
    }
    _cachedKey = key;
    _cachedSkins = skins;
    return skins;
  }

  Future<String?> prepare(List<ImportedSkin> skins, SharedPreferences prefs,
      {required int revision, String? previous}) async {
    if (skins.isEmpty) return null;
    if (previous == _cachedKey && identical(skins, _cachedSkins)) {
      return previous;
    }
    final encoded =
        jsonEncode([for (final skin in skins) SkinCodec.encode(skin)]);
    if (previous != null) {
      final old = await read(previous, prefs);
      if (encoded ==
          jsonEncode([for (final skin in old) SkinCodec.encode(skin)])) {
        _cachedSkins = skins;
        return previous;
      }
    }
    final box = _box;
    String name;
    do {
      name =
          'archive-v4-$revision-${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(0x7fffffff).toRadixString(16)}';
    } while (prefs.containsKey(name) || box?.containsKey(name) == true);
    final key = box == null ? 'prefs:$name' : 'hive:$name';
    // Recovery can reuse a revision number. A fresh address never overwrites
    // an archive referenced by the old primary, even when that archive is damaged.
    if (box != null) {
      await box.put(name, encoded);
      await box.flush();
    } else if (!await prefs.setString(name, encoded)) {
      throw StateError('无法保存皮肤资源');
    }
    _cachedKey = key;
    _cachedSkins = skins;
    return key;
  }

  /// Called only while the settings transaction is held, after validating both
  /// committed manifests. Legacy data and unrelated Hive/preferences keys stay intact.
  Future<void> collectUnused(
      Set<String> references, SharedPreferences prefs) async {
    final generated = RegExp(r'^archive-v4-[1-9][0-9]*(?:-[0-9]+-[0-9a-f]+)?$');
    final box = _box;
    if (box != null) {
      final unused = [
        for (final key in box.keys)
          if (key is String &&
              generated.hasMatch(key) &&
              !references.contains('hive:$key'))
            key
      ];
      if (unused.isNotEmpty) {
        await box.deleteAll(unused);
        await box.flush();
      }
    }
    for (final key in prefs.getKeys().toList()) {
      if (generated.hasMatch(key) && !references.contains('prefs:$key')) {
        if (!await prefs.remove(key)) throw StateError('无法清理未引用的皮肤归档');
      }
    }
    if (!references.contains(_cachedKey)) {
      _cachedKey = null;
      _cachedSkins = null;
    }
  }

  /// Import tolerantly and retain the raw legacy archive unchanged. A damaged
  /// legacy record must not hide valid siblings or destroy diagnostic evidence.
  List<ImportedSkin> legacy(SharedPreferences prefs) {
    final skins = <ImportedSkin>[];
    var damaged = false;
    final box = _box;
    final sources = [
      box?.get('imported_skins_v2'),
      prefs.get('imported_skins_v2'),
      box?.get('active_imported_skin'),
      prefs.get(PreferencesKeys.importedSkin)
    ];
    for (final source in sources) {
      if (source is! String) continue;
      try {
        final json = jsonDecode(source);
        for (final item in json is List ? json : [json]) {
          try {
            final skin =
                SkinCodec.decode(Map<String, dynamic>.from(item as Map));
            if (!skins.any((existing) => existing.name == skin.name)) {
              skins.add(skin);
            }
          } on Object {
            damaged = true;
          }
        }
      } on FormatException {
        damaged = true;
      }
    }
    if (damaged) {
      diagnostics?.report(const StorageIssue('settings.legacySkins', '皮肤资源',
          StorageIssueKind.legacyDamaged, '部分旧皮肤无法读取，已保留原始归档；可读取的皮肤仍然可用。'));
    }
    return List.unmodifiable(skins);
  }

  String? legacyActiveName(SharedPreferences prefs) {
    for (final raw in [
      _box?.get('active_imported_skin'),
      prefs.get(PreferencesKeys.importedSkin)
    ]) {
      if (raw is! String) continue;
      try {
        return SkinCodec.decode(
                Map<String, dynamic>.from(jsonDecode(raw) as Map))
            .name;
      } on Object {/* The other legacy source may still be valid. */}
    }
    return null;
  }
}
