import '../../../core/storage/versioned_record.dart';
import 'settings_codec.dart';

class SettingsManifest {
  SettingsManifest(
      {required Map<String, Object?> values,
      this.skinArchive,
      this.bundledSkinsSeeded = false})
      : values = Map.unmodifiable(values);
  final Map<String, Object?> values;
  final String? skinArchive;
  final bool bundledSkinsSeeded;

  static final record = VersionedRecord<SettingsManifest>(
    key: 'v4.user.settings',
    decode: (data) {
      if (data is! Map<String, dynamic> ||
          data['values'] is! Map<String, dynamic> ||
          (data['skinArchive'] != null && data['skinArchive'] is! String) ||
          data['bundledSkinsSeeded'] is! bool) {
        throw const FormatException('Invalid settings manifest');
      }
      SettingsCodec.validateSnapshot(data['values'] as Map<String, dynamic>);
      return SettingsManifest(
          values: data['values'] as Map<String, dynamic>,
          skinArchive: data['skinArchive'] as String?,
          bundledSkinsSeeded: data['bundledSkinsSeeded'] as bool);
    },
    encode: (value) => {
      'values': value.values,
      'skinArchive': value.skinArchive,
      'bundledSkinsSeeded': value.bundledSkinsSeeded,
    },
  );
}
