import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/features/culture/rhyme_books.dart';
import 'package:wuwei_dictionary/features/data/han_script_converter.dart';

void main() {
  testWidgets('all six text readers lay out at phone width', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final converter = await tester.runAsync(HanScriptConverter.load);
    const evidence = bool.fromEnvironment('RHYME_LAYOUT_EVIDENCE');
    if (evidence) {
      await tester.runAsync(() async {
        final font = File('C:/Windows/Fonts/msyh.ttc');
        final loader = FontLoader('RhymeReview');
        loader.addFont(
            Future.value(ByteData.sublistView(await font.readAsBytes())));
        await loader.load();
        final icons = FontLoader('MaterialIcons');
        icons.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
        await icons.load();
      });
    }
    const cases = {
      'pingshui': 0,
      'cilin': 0,
      'zhongyuan': 3,
      'shiyun': 0,
      'yunfu': 2,
      'tongyun': 2
    };
    for (final entry in cases.entries) {
      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(
          key: key,
          child: ProviderScope(
            overrides: [
              hanScriptConverterProvider.overrideWith((ref) async => converter!)
            ],
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: ThemeData(fontFamily: evidence ? 'RhymeReview' : null),
                home: RhymeBookPage(
                    key: ValueKey(entry.key),
                    id: entry.key,
                    section: entry.value)),
          )));
      for (var i = 0;
          i < 50 && find.byType(SelectableText).evaluate().isEmpty;
          i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      expect(find.byType(SelectableText), findsWidgets, reason: entry.key);
      expect(find.byType(Image), findsNothing,
          reason: 'Every book must be text');
      expect(tester.takeException(), isNull, reason: entry.key);
      if (evidence) {
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 1.5);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          final output = File('docs/韵书排版核验_2026-10-29/${entry.key}.png');
          await output.parent.create(recursive: true);
          await output.writeAsBytes(data!.buffer.asUint8List());
          image.dispose();
        });
      }
    }
  });
}
