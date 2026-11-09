class PrivacyConsent {
  const PrivacyConsent({required this.policyVersion, this.acceptedAt});
  final String policyVersion;

  /// Legacy consent had no timestamp; migration must not invent one.
  final DateTime? acceptedAt;
}

abstract interface class PrivacyConsentRepository {
  Future<PrivacyConsent?> read();
  Future<PrivacyConsent> accept(String policyVersion);
}
