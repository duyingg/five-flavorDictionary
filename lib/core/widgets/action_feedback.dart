import 'package:flutter/material.dart';

/// UI boundary for a user-initiated command. Domain failures remain failures;
/// this caller observes them and shows feedback only while its page is alive.
Future<bool> runWithFeedback(
    BuildContext context, Future<void> Function() operation,
    {required String failureMessage, String? successMessage}) async {
  if (!context.mounted) return false;
  try {
    await operation();
  } catch (_) {
    if (context.mounted) _show(context, failureMessage);
    return false;
  }
  if (context.mounted && successMessage != null) _show(context, successMessage);
  return true;
}

void _show(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(content: Text(message)));
}
