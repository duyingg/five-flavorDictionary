import 'package:shared_preferences/shared_preferences.dart';

import '../../core/privacy/privacy_policy.dart';
import '../../core/storage/storage_diagnostics.dart';
import '../../core/storage/versioned_record.dart';
import '../domain/privacy_consent.dart';
import 'preference_record.dart';

class PrivacyConsentStorage implements PrivacyConsentRepository {
  PrivacyConsentStorage(
      {StorageDiagnostics? diagnostics,
      RecordStorage Function(SharedPreferences)? storage,
      DateTime Function()? now})
      : _now = now ?? DateTime.now,
        _values = PreferenceRecord(
            record: record,
            group: 'privacy',
            area: '隐私确认',
            diagnostics: diagnostics,
            storage: storage,
            legacy: (prefs) {
              final raw = prefs.get(PrivacyPolicy.acceptedKey);
              if (raw != null && raw is! bool) {
                throw const FormatException('Invalid legacy consent');
              }
              return raw == true
                  ? const PrivacyConsent(policyVersion: '2026-09-17')
                  : null;
            });
  static final record = VersionedRecord<PrivacyConsent>(
      key: 'v4.privacy.consent',
      decode: (data) {
        if (data is! Map<String, dynamic> ||
            data['policyVersion'] is! String ||
            (data['policyVersion'] as String).isEmpty ||
            (data['acceptedAt'] != null && data['acceptedAt'] is! String)) {
          throw const FormatException('Invalid privacy consent');
        }
        return PrivacyConsent(
            policyVersion: data['policyVersion'] as String,
            acceptedAt: data['acceptedAt'] == null
                ? null
                : DateTime.parse(data['acceptedAt'] as String));
      },
      encode: (value) => {
            'policyVersion': value.policyVersion,
            'acceptedAt': value.acceptedAt?.toUtc().toIso8601String()
          });
  final PreferenceRecord<PrivacyConsent> _values;
  final DateTime Function() _now;
  @override
  Future<PrivacyConsent?> read() => _values.read();
  @override
  Future<PrivacyConsent> accept(String policyVersion) {
    if (policyVersion.isEmpty) throw ArgumentError.value(policyVersion);
    return _values.update((_) => PrivacyConsent(
        policyVersion: policyVersion, acceptedAt: _now().toUtc()));
  }
}
