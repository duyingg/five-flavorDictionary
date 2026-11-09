import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/data/preferences_store.dart';
import '../features/domain/user_preferences_repository.dart';
import '../core/storage/storage_diagnostics.dart';
import '../features/data/guess_progress_storage.dart';
import '../features/domain/guess_progress_repository.dart';
import '../features/data/floating_preferences_storage.dart';
import '../features/domain/floating_preferences.dart';
import '../features/domain/privacy_consent.dart';
import '../features/data/privacy_consent_storage.dart';

final privacyConsentRepositoryProvider = Provider<PrivacyConsentRepository>(
    (ref) => PrivacyConsentStorage(
        diagnostics: ref.watch(storageDiagnosticsProvider)));

final floatingPreferencesRepositoryProvider =
    Provider<FloatingPreferencesRepository>((ref) => FloatingPreferencesStorage(
        diagnostics: ref.watch(storageDiagnosticsProvider)));

final storageDiagnosticsProvider = Provider((ref) {
  final diagnostics = StorageDiagnostics();
  ref.onDispose(diagnostics.close);
  return diagnostics;
});
final storageIssuesProvider = StreamProvider<List<StorageIssue>>(
    (ref) => ref.watch(storageDiagnosticsProvider).watch());

final guessProgressRepositoryProvider = Provider<GuessProgressRepository>(
    (ref) => GuessProgressStorage(
        diagnostics: ref.watch(storageDiagnosticsProvider)));

/// Storage composition root; controllers consume only the domain contract.
final preferencesStoreProvider = Provider<UserPreferencesRepository>((ref) =>
    PreferencesStore(diagnostics: ref.watch(storageDiagnosticsProvider)));
