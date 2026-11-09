import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/features/dictionary/stroke_order_view.dart';
import 'package:wuwei_dictionary/features/floating_search/cross_app_text_setting.dart';
import 'package:wuwei_dictionary/features/floating_search/floating_search_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() {
    messenger.setMockMethodCallHandler(FloatingSearchPlatform.channel, null);
    messenger.setMockMessageHandler('flutter/assets', null);
  });

  testWidgets('accessibility read failure stays unknown and retries',
      (tester) async {
    var calls = 0;
    messenger.setMockMethodCallHandler(FloatingSearchPlatform.channel,
        (call) async {
      expect(call.method, 'accessibilityTextState');
      if (++calls == 1) throw PlatformException(code: 'unavailable');
      return {'enabled': true};
    });
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: CrossAppTextSetting())));
    await tester.pumpAndSettle();
    expect(find.text('暂时无法读取无障碍服务状态，请重试。'), findsOneWidget);
    expect(find.textContaining('需要在系统设置开启'), findsNothing);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.textContaining('无障碍服务已开启。'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('latest lifecycle refresh owns accessibility status',
      (tester) async {
    final first = Completer<Object?>();
    var calls = 0;
    messenger.setMockMethodCallHandler(FloatingSearchPlatform.channel,
        (_) async {
      if (++calls == 1) return first.future;
      return {'enabled': true};
    });
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: CrossAppTextSetting())));
    tester.binding
        .handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    first.complete({'enabled': false});
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('管理'), findsOneWidget);
    expect(find.textContaining('需要在系统设置开启'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  for (final initial in ['missing', 'empty']) {
    testWidgets('$initial stroke resource fails visibly and retries',
        (tester) async {
      final asset = 'test-strokes-$initial.svg';
      var calls = 0;
      messenger.setMockMessageHandler('flutter/assets', (message) async {
        expect(
            utf8.decode(message!.buffer
                .asUint8List(message.offsetInBytes, message.lengthInBytes)),
            asset);
        if (++calls == 1 && initial == 'missing') return null;
        final source = calls == 1
            ? '<svg/>'
            : '<svg><path d="M0 0 L10 0 L10 10 Z" fill="lightgray"/></svg>';
        return ByteData.sublistView(Uint8List.fromList(utf8.encode(source)));
      });
      await tester.pumpWidget(
          MaterialApp(home: Scaffold(body: StrokeOrderView(assetPath: asset))));
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.tap(find.text('笔顺资源暂时无法显示，点击重试'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(calls, 2);
      expect(find.text('1 / 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
