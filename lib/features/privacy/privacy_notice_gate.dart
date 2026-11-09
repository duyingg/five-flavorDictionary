import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/privacy_provider.dart';
import '../../core/privacy/privacy_policy.dart';
import '../../core/widgets/global_han_lookup.dart';

/// Presentation owns the modal lifetime; consent reads and commits belong to
/// the repository/controller and cannot be acknowledged before a successful commit.
class PrivacyNoticeGate extends ConsumerStatefulWidget {
  const PrivacyNoticeGate(
      {required this.child, required this.navigatorKey, super.key});
  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;
  @override
  ConsumerState<PrivacyNoticeGate> createState() => _PrivacyNoticeGateState();
}

class _PrivacyNoticeGateState extends ConsumerState<PrivacyNoticeGate> {
  bool _scheduled = false;
  bool _showing = false;
  @override
  void initState() {
    super.initState();
    ref.listenManual(privacyConsentProvider, (_, next) {
      if (!next.isLoading &&
          (next.hasError ||
              next.valueOrNull?.policyVersion != PrivacyPolicy.version)) {
        _schedule();
      }
    }, fireImmediately: true);
  }

  void _schedule() {
    if (_scheduled || _showing) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || _showing) return;
      final consent = ref.read(privacyConsentProvider);
      if (!consent.hasError &&
          consent.valueOrNull?.policyVersion == PrivacyPolicy.version) {
        return;
      }
      final context = widget.navigatorKey.currentContext;
      if (context == null || !context.mounted) return;
      _showing = true;
      unawaited(showDialog<void>(
              context: context,
              barrierDismissible: false,
              builder: (_) => const PrivacyDecisionDialog())
          .whenComplete(() => _showing = false));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class PrivacyDecisionDialog extends ConsumerStatefulWidget {
  const PrivacyDecisionDialog({super.key});
  @override
  ConsumerState<PrivacyDecisionDialog> createState() =>
      _PrivacyDecisionDialogState();
}

class _PrivacyDecisionDialogState extends ConsumerState<PrivacyDecisionDialog> {
  bool _saving = false;
  bool _closing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ref.listenManual(privacyConsentProvider, (_, next) {
      if (_closing ||
          next.hasError ||
          next.valueOrNull?.policyVersion != PrivacyPolicy.version) {
        return;
      }
      _closing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final route = ModalRoute.of(context);
        if (route == null || !route.isActive) return;
        // A platform launch can push another page while consent is saving.
        // Retire this dialog even when covered, without popping that new page.
        if (route.isCurrent) {
          Navigator.of(context).pop();
        } else {
          Navigator.of(context).removeRoute(route);
        }
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }, fireImmediately: true);
  }

  Future<void> _accept() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(privacyConsentProvider.notifier).acceptCurrentPolicy();
    } on Object {
      if (mounted) setState(() => _error = '确认状态保存失败，请重试。');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _viewPolicy() async {
    try {
      if (!await launchUrl(Uri.parse(PrivacyPolicy.url),
          mode: LaunchMode.externalApplication)) {
        await Clipboard.setData(const ClipboardData(text: PrivacyPolicy.url));
        if (mounted) setState(() => _error = '政策链接已复制，可粘贴到浏览器查看。');
      }
    } on Object {
      if (mounted) setState(() => _error = '暂时无法打开政策链接，请稍后重试。');
    }
  }

  @override
  Widget build(BuildContext context) {
    final consent = ref.watch(privacyConsentProvider);
    return GlobalHanLookupBlocker(
        child: PopScope(
            canPop: false,
            child: AlertDialog(
                icon: const Icon(Icons.privacy_tip_outlined),
                title: const Text('隐私政策提示'),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text(
                      '欢迎使用五味字典。应用无需注册账号，不含广告或统计分析 SDK；搜索历史、收藏和设置默认只保存在本机。\n\n'
                      '使用前请阅读《五味字典隐私政策》。点击“同意并继续”即表示您已阅读并同意本政策，此提示以后不再显示。',
                      style: TextStyle(height: 1.65)),
                  if (consent.hasError)
                    TextButton(
                        onPressed: () => ref.invalidate(privacyConsentProvider),
                        child: const Text('确认状态读取失败，点击重试')),
                  if (_error != null)
                    Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(_error!)),
                ])),
                actions: [
                  TextButton(
                      onPressed: _saving ? null : SystemNavigator.pop,
                      style: TextButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error),
                      child: const Text('不同意并退出')),
                  TextButton(
                      onPressed: _viewPolicy, child: const Text('查看完整政策')),
                  FilledButton(
                      onPressed:
                          _saving || consent.isLoading || consent.hasError
                              ? null
                              : _accept,
                      child: Text(_saving ? '正在保存…' : '同意并继续')),
                ])));
  }
}
