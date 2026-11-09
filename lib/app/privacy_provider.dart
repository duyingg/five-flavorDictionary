import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/async/serial_task_queue.dart';
import '../core/privacy/privacy_policy.dart';
import '../features/domain/privacy_consent.dart';
import 'storage_providers.dart';

final privacyConsentProvider =
    AsyncNotifierProvider<PrivacyConsentController, PrivacyConsent?>(
        PrivacyConsentController.new);

class PrivacyConsentController extends AsyncNotifier<PrivacyConsent?> {
  final _writes = SerialTaskQueue();
  bool _alive = true;
  @override
  Future<PrivacyConsent?> build() {
    _alive = true;
    ref.onDispose(() => _alive = false);
    return ref.read(privacyConsentRepositoryProvider).read();
  }

  Future<void> acceptCurrentPolicy() => _writes.add(() async {
        await future;
        final value = await ref
            .read(privacyConsentRepositoryProvider)
            .accept(PrivacyPolicy.version);
        if (_alive) state = AsyncData(value);
      });
}
