import '../features/domain/app_settings.dart';
import '../features/domain/appearance.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/design/app_theme.dart';
import '../core/widgets/skin_widgets.dart';
import '../core/widgets/global_han_lookup.dart';
import 'app_routes.dart';
import 'clipboard_search_coordinator.dart';
import 'floating_search_coordinator.dart';
import 'preference_sync_region.dart';
import 'repository_providers.dart';
import 'user_state_providers.dart';
import 'router.dart';
import '../features/privacy/privacy_notice_gate.dart';
import 'storage_status_region.dart';

class DictionaryApp extends ConsumerWidget {
  const DictionaryApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider).valueOrNull ??
        const AppSettings();
    return MaterialApp.router(
      title: '五味字典',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(settings.skin, settings.importedSkin),
      routerConfig: appRouter,
      builder: (context, child) => Directionality(
        textDirection:
            settings.experimentalFeaturesEnabled && settings.leftHanded
                ? TextDirection.rtl
                : TextDirection.ltr,
        child: GlobalHanLookupRegion(
          enabled: settings.globalHanLookupEnabled,
          onCharacter: (value) {
            final path = appRouter.routerDelegate.currentConfiguration.uri.path;
            if (AppRoutes.isSettingsPath(path)) return;
            appRouter.push(AppRoutes.character(value));
          },
          child: _DataWarmup(
            child: PrivacyNoticeGate(
              navigatorKey: rootNavigatorKey,
              child: StorageStatusRegion(
                  navigatorKey: rootNavigatorKey,
                  child: SkinBackdrop(
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        textScaler:
                            TextScaler.linear(settings.fontScale.factor),
                      ),
                      child: PreferenceSyncRegion(
                        child: FloatingSearchCoordinator(
                          child: ClipboardSearchCoordinator(
                            enabled: settings.clipboardSearchEnabled,
                            child: child!,
                          ),
                        ),
                      ),
                    ),
                  )),
            ),
          ),
        ),
      ),
    );
  }
}

class _DataWarmup extends ConsumerStatefulWidget {
  const _DataWarmup({required this.child});

  final Widget child;

  @override
  ConsumerState<_DataWarmup> createState() => _DataWarmupState();
}

class _DataWarmupState extends ConsumerState<_DataWarmup> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_warmUp());
    });
  }

  Future<void> _warmUp() async {
    try {
      await Future.wait<Object>([
        ref.read(dictionaryRepositoryProvider).all(),
        ref.read(hanScriptConverterProvider.future),
      ]);
    } catch (_) {
      // A later screen can retry and show its own data-loading error state.
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
