import 'sentence_note.dart';
import 'app_settings.dart';

/// User-state contract. Controllers do not depend on Hive, plugin keys or codecs.
abstract interface class UserPreferencesRepository {
  Future<void> initializeSettings();
  Future<AppSettings> loadSettings();
  Future<void> saveSettings(AppSettings value);
  Future<Set<String>> loadFavorites();
  Future<void> saveFavorites(Set<String> values);
  Future<Set<String>> toggleFavorite(String value);
  Future<List<String>> loadSearchHistory();
  Future<void> saveSearchHistory(List<String> values);
  Future<List<String>> addSearchHistory(String value,
      {bool respectGlobalPreference = true});
  Future<List<SentenceNote>> loadSentenceNotes();
  Future<void> saveSentenceNotes(List<SentenceNote> values);
}
