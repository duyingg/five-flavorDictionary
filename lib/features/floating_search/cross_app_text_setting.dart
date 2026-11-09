import 'package:flutter/material.dart';

import 'floating_search_platform.dart';

class CrossAppTextSetting extends StatefulWidget {
  const CrossAppTextSetting(
      {this.textExtractionEnabled = true,
      this.ocrRecognitionEnabled = true,
      super.key});

  final bool textExtractionEnabled;
  final bool ocrRecognitionEnabled;

  @override
  State<CrossAppTextSetting> createState() => _CrossAppTextSettingState();
}

class _CrossAppTextSettingState extends State<CrossAppTextSetting>
    with WidgetsBindingObserver {
  bool? _enabled;
  bool _opening = false;
  bool _readFailed = false;
  int _refreshRevision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  Future<void> _refresh() async {
    if (!FloatingSearchPlatform.supported) return;
    final revision = ++_refreshRevision;
    try {
      final state = await FloatingSearchPlatform.channel
          .invokeMapMethod<Object?, Object?>('accessibilityTextState');
      if (state?['enabled'] is! bool) {
        throw StateError('accessibility state unavailable');
      }
      if (mounted && revision == _refreshRevision) {
        setState(() {
          _enabled = state!['enabled'] as bool;
          _readFailed = false;
        });
      }
    } catch (_) {
      if (mounted && revision == _refreshRevision) {
        setState(() => _readFailed = true);
      }
    }
  }

  Future<void> _open() async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final opened = await FloatingSearchPlatform.channel
          .invokeMethod<bool>('openAccessibilityTextSettings');
      if (opened != true) throw StateError('settings unavailable');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('请从系统无障碍设置开启“五味字典跨 APP 点字查询”')));
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  Widget build(BuildContext context) => ListTile(
        title: const Text('跨 APP 点字查询'),
        subtitle: Text(!FloatingSearchPlatform.supported
            ? '此功能仅支持 Android'
            : _readFailed
                ? '暂时无法读取无障碍服务状态，请重试。'
                : _enabled == null
                    ? '正在读取无障碍服务状态…'
                    : '${_enabled == true ? '无障碍服务已开启。' : '需要在系统设置开启无障碍服务。'}'
                        '${!widget.textExtractionEnabled ? '提取文字查询已关闭。' : widget.ocrRecognitionEnabled ? '拖到屏幕中央松手后先使用 OCR，检测到纯黑屏幕时自动切换文字提取。' : '将悬浮球拖到屏幕中央并松手，直接提取文字并点字查询，无需截图或 OCR。'}'),
        trailing: TextButton(
          onPressed: FloatingSearchPlatform.supported && !_opening
              ? (_readFailed ? _refresh : _open)
              : null,
          child: Text(_readFailed
              ? '重试'
              : _enabled == true
                  ? '管理'
                  : '开启'),
        ),
      );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
