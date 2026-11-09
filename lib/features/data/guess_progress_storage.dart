import 'package:shared_preferences/shared_preferences.dart';

import '../../core/storage/storage_diagnostics.dart';
import '../../core/storage/versioned_record.dart';
import '../domain/guess_progress_repository.dart';
import 'preference_record.dart';

class GuessProgressStorage implements GuessProgressRepository {
  GuessProgressStorage(
      {StorageDiagnostics? diagnostics,
      RecordStorage Function(SharedPreferences)? storage})
      : _values = PreferenceRecord(
            record: record,
            group: 'guessProgress',
            area: '猜字进度',
            diagnostics: diagnostics,
            storage: storage,
            legacy: (prefs) {
              final value = prefs.get(legacyKey);
              return value == null ? null : _decode(value);
            });
  static const legacyKey = 'learning.guessed-characters.v1';
  static final record = VersionedRecord<Set<String>>(
      key: 'v4.learning.guessed-characters',
      decode: _decode,
      encode: (value) => value.toList()..sort());
  final PreferenceRecord<Set<String>> _values;

  static Set<String> _decode(Object? value) {
    if (value is! List ||
        value.any((item) => item is! String || item.isEmpty)) {
      throw const FormatException('Invalid guessed characters');
    }
    return Set.unmodifiable(value.cast<String>());
  }

  @override
  Future<Set<String>> load() async => await _values.read() ?? const {};
  @override
  Future<Set<String>> markGuessed(String character) {
    if (character.isEmpty) throw ArgumentError.value(character);
    return _values.update((previous) => {...?previous, character});
  }
}
