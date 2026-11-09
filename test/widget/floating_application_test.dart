import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/features/data/floating_settings_snapshot.dart';
import 'package:wuwei_dictionary/features/data/legacy_preferences.dart';
import 'package:wuwei_dictionary/features/domain/app_settings.dart';
import 'package:wuwei_dictionary/features/domain/appearance.dart';
import 'package:wuwei_dictionary/features/domain/dictionary_entry.dart';
import 'package:wuwei_dictionary/features/domain/dictionary_repository.dart';
import 'package:wuwei_dictionary/features/domain/word_entry.dart';
import 'package:wuwei_dictionary/features/domain/word_repository.dart';
import 'package:wuwei_dictionary/features/floating_search/floating_dictionary_app.dart';
import 'package:wuwei_dictionary/features/floating_search/floating_detail_page.dart';

class _Dictionary implements DictionaryRepository {
  @override
  Future<ChineseEntry?> findExactCharacter(String character) async =>
      ChineseEntry(
          character: character,
          pinyin: const ['jiǎ'],
          radical: '一',
          strokeCount: 5,
          structure: '独体',
          unicode: '7532',
          senses: const [ChineseSense(definition: '测试释义', examples: [])],
          sourceId: 'test');
  @override
  Future<List<ChineseEntry>> all() async => [];
  @override
  Future<Map<String, String>> primaryPinyinFor(
          Iterable<String> characters) async =>
      {};
}

class _Words implements WordRepository {
  @override
  Future<WordEntry?> findExact(String word) async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel =
      MethodChannel('com.duyingg.fiveflavordictionary/floating_view');
  final commands = <String>[];
  setUp(() {
    commands.clear();
    SharedPreferences.setMockInitialValues(
        {PreferencesKeys.bundledSkinsSeeded: true});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      commands.add(call.method);
      return null;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, null));

  testWidgets(
      'floating chrome owns an Overlay across search navigation and live configuration',
      (tester) async {
    tester.view.physicalSize = const Size(400, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final snapshot = ValueNotifier<FloatingWindowSnapshot?>(null);
    final query = ValueNotifier<String?>(null);
    await tester.pumpWidget(ProviderScope(overrides: [
      dictionaryRepositoryProvider.overrideWithValue(_Dictionary()),
      wordRepositoryProvider.overrideWithValue(_Words()),
    ], child: FloatingDictionaryApp(snapshot: snapshot, ocrQuery: query)));
    expect(find.byType(TextField), findsNothing);
    snapshot.value =
        (display: const AppSettings(showPinyin: false), showSearchBox: true);
    await tester.pumpAndSettle();
    expect(find.text('悬浮查询'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);

    // The native launch query and manual search must retain the same shell.
    query.value = '甲';
    await tester.pumpAndSettle();
    expect(find.byType(FloatingDetailPage), findsOneWidget);
    expect(
        tester
            .widget<FloatingDetailPage>(find.byType(FloatingDetailPage))
            .value,
        '甲');
    await tester.enterText(find.byType(TextField), '乙');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<FloatingDetailPage>(find.byType(FloatingDetailPage))
            .value,
        '乙');

    await tester.tap(find.byTooltip('收藏'));
    await tester.pumpAndSettle();
    expect(find.text('收藏成功'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // RawTooltip and text-field selection use the surrounding route Overlay.
    await tester.longPress(find.byTooltip('在应用中查看'));
    await tester.pump();
    expect(find.text('在应用中查看'), findsOneWidget);
    expect(tester.takeException(), isNull);
    snapshot.value = (
      display:
          const AppSettings(fontScale: AppFontScale.large, leftHanded: true),
      showSearchBox: false
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(FloatingDetailPage), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('悬浮查询'))),
        TextDirection.rtl);
    await tester.tap(find.byTooltip('收起'));
    await tester.pump();
    expect(commands, contains('collapse'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    snapshot.dispose();
    query.dispose();
  });
}
