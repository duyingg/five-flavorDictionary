import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/widgets/action_feedback.dart';
import '../features/domain/app_settings.dart';
import 'user_state_providers.dart';

/// Presentation adapter shared by settings, home and index filters. Persistence
/// and serialization stay in SettingsController and its owned storage.
class SettingsActions {
  SettingsActions(this.context, WidgetRef ref)
      : _controller = ref.read(settingsControllerProvider.notifier);

  final BuildContext context;
  final SettingsController _controller;

  Future<void> setSettings(AppSettings Function(AppSettings) change) async {
    await runWithFeedback(context, () => _controller.setSettings(change),
        failureMessage: '设置保存失败，请重试');
  }

  Future<void> reset() async {
    await runWithFeedback(context, _controller.reset,
        failureMessage: '恢复默认设置失败，请重试');
  }
}
