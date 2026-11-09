import '../domain/sentence_note.dart';
import '../domain/appearance.dart';
import '../domain/app_settings.dart';
import '../domain/user_preferences_repository.dart';
import 'settings/settings_storage.dart';
import 'user_collections_storage.dart';
import '../../core/storage/storage_diagnostics.dart';

/// User-data adapter. Each aggregate has its own schema, recovery copy and
/// migration boundary; cross-engine writes share one transaction coordinator.
class PreferencesStore implements UserPreferencesRepository {
  PreferencesStore(
      {Future<List<ImportedSkin>> Function()? loadBundledSkins,
      StorageDiagnostics? diagnostics})
      : _settings = SettingsStorage(
            loadBundledSkins: loadBundledSkins, diagnostics: diagnostics),
        _collections = UserCollectionsStorage(diagnostics: diagnostics);
  final SettingsStorage _settings;
  final UserCollectionsStorage _collections;

  @override
  Future<void> initializeSettings() => _settings.initialize();
  @override
  Future<AppSettings> loadSettings() => _settings.read();
  @override
  Future<void> saveSettings(AppSettings value) => _settings.save(value);
  @override
  Future<Set<String>> loadFavorites() => _collections.loadFavorites();
  @override
  Future<void> saveFavorites(Set<String> values) =>
      _collections.saveFavorites(values);
  @override
  Future<Set<String>> toggleFavorite(String value) =>
      _collections.toggleFavorite(value);
  @override
  Future<List<String>> loadSearchHistory() => _collections.loadHistory();
  @override
  Future<void> saveSearchHistory(List<String> values) =>
      _collections.saveHistory(values);
  @override
  Future<List<String>> addSearchHistory(String value,
          {bool respectGlobalPreference = true}) =>
      _collections.addHistory(value,
          respectGlobalPreference: respectGlobalPreference);
  @override
  Future<List<SentenceNote>> loadSentenceNotes() => _collections.loadNotes();
  @override
  Future<void> saveSentenceNotes(List<SentenceNote> values) =>
      _collections.saveNotes(values);
}
