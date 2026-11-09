import 'codecs/sentence_note_codec.dart';
import '../domain/sentence_note.dart';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/storage/versioned_record.dart';
import '../../core/storage/storage_diagnostics.dart';
import 'legacy_preferences.dart';
import 'preference_transactions.dart';
import 'preferences_record_storage.dart';
import 'settings/settings_storage.dart';

List<String> _strings(Object? data) {
  if (data is! List || data.any((value) => value is! String)) {
    throw const FormatException('Invalid string collection');
  }
  return List<String>.unmodifiable(data.cast<String>());
}

class UserCollectionsStorage {
  UserCollectionsStorage({this.diagnostics});
  final StorageDiagnostics? diagnostics;

  void _legacyDamage(String recordKey, String area, String detail) {
    diagnostics?.report(StorageIssue('$recordKey.legacy', area,
        StorageIssueKind.legacyDamaged, '$detail，旧版原始数据已保留。'));
  }

  Future<StoredRecord<T>?> _read<T>(
          VersionedRecord<T> record, SharedPreferences prefs, String area) =>
      diagnostics == null
          ? record.read(PreferencesRecordStorage(prefs))
          : diagnostics!.read(record, PreferencesRecordStorage(prefs), area);
  static final favorites = VersionedRecord<List<String>>(
      key: 'v4.user.favorites', decode: _strings, encode: (value) => value);
  static final history = VersionedRecord<List<String>>(
      key: 'v4.user.history', decode: _strings, encode: (value) => value);
  static final notes = VersionedRecord<List<SentenceNote>>(
      key: 'v4.user.notes',
      decode: (data) {
        if (data is! List) throw const FormatException('Invalid notes');
        try {
          return List.unmodifiable([
            for (final item in data)
              SentenceNoteCodec.decode(Map<String, dynamic>.from(item as Map)),
          ]);
        } on Object {
          throw const FormatException('Invalid note');
        }
      },
      encode: (values) =>
          [for (final value in values) SentenceNoteCodec.encode(value)]);

  Future<List<String>> _readStrings(SharedPreferences prefs,
      VersionedRecord<List<String>> record, String legacyKey) async {
    final current =
        await _read(record, prefs, record == favorites ? '收藏' : '查询历史');
    if (current != null) return current.value;
    final legacy = prefs.get(legacyKey);
    if (legacy == null) return const [];
    if (legacy is List<String>) return List.unmodifiable(legacy);
    _legacyDamage(
        record.key, record == favorites ? '收藏' : '查询历史', '旧版数据格式异常，未能载入');
    return const [];
  }

  Future<Set<String>> loadFavorites() async =>
      Set.unmodifiable(await _readStrings(await PreferenceTransactions.fresh(),
          favorites, PreferencesKeys.favorites));

  Future<void> saveFavorites(Set<String> values) {
    final snapshot = values.toList(growable: false);
    return PreferenceTransactions.write('favorites', (prefs) async {
      await favorites.commit(PreferencesRecordStorage(prefs), snapshot);
    });
  }

  Future<Set<String>> toggleFavorite(String value) =>
      PreferenceTransactions.write('favorites', (prefs) async {
        final next =
            (await _readStrings(prefs, favorites, PreferencesKeys.favorites))
                .toSet();
        next.contains(value) ? next.remove(value) : next.add(value);
        await favorites.commit(PreferencesRecordStorage(prefs), next.toList());
        return Set.unmodifiable(next);
      });

  Future<List<String>> loadHistory() async => _readStrings(
      await PreferenceTransactions.fresh(),
      history,
      PreferencesKeys.searchHistory);

  Future<void> saveHistory(List<String> values) {
    final snapshot = values.take(100).toList(growable: false);
    return PreferenceTransactions.write('history', (prefs) async {
      await history.commit(PreferencesRecordStorage(prefs), snapshot);
    });
  }

  Future<List<String>> addHistory(String value,
          {bool respectGlobalPreference = true}) =>
      PreferenceTransactions.write('history', (prefs) async {
        final previous =
            await _readStrings(prefs, history, PreferencesKeys.searchHistory);
        if (respectGlobalPreference &&
            !await SettingsStorage.keepsHistory(prefs)) {
          return previous;
        }
        final next = [
          value,
          for (final item in previous)
            if (item != value) item
        ].take(100).toList(growable: false);
        await history.commit(PreferencesRecordStorage(prefs), next);
        return List.unmodifiable(next);
      });

  Future<List<SentenceNote>> loadNotes() async {
    final prefs = await PreferenceTransactions.fresh();
    final current = await _read(notes, prefs, '便签');
    if (current != null) return current.value;
    final raw = prefs.get(PreferencesKeys.sentenceNotes);
    if (raw == null) return const [];
    if (raw is! String) {
      _legacyDamage(notes.key, '便签', '旧版便签格式异常，未能载入');
      return const [];
    }
    final valid = <SentenceNote>[];
    var damaged = 0;
    try {
      final data = jsonDecode(raw);
      if (data is! List) {
        _legacyDamage(notes.key, '便签', '旧版便签格式异常，未能载入');
        return const [];
      }
      for (final item in data) {
        try {
          valid.add(
              SentenceNoteCodec.decode(Map<String, dynamic>.from(item as Map)));
        } on Object {
          damaged++;
        }
      }
    } on FormatException {
      _legacyDamage(notes.key, '便签', '旧版便签内容损坏，未能载入');
      return const [];
    }
    if (damaged > 0) {
      _legacyDamage(
          notes.key, '便签', '已载入 ${valid.length} 条便签，另有 $damaged 条记录无法解析');
    }
    return List.unmodifiable(valid);
  }

  Future<void> saveNotes(List<SentenceNote> values) {
    final snapshot = List<SentenceNote>.of(values);
    return PreferenceTransactions.write('notes', (prefs) async {
      await notes.commit(PreferencesRecordStorage(prefs), snapshot);
    });
  }
}
