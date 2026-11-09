import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/app/polyphonic_providers.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/features/domain/dictionary_entry.dart';
import 'package:wuwei_dictionary/features/domain/dictionary_repository.dart';
import 'package:wuwei_dictionary/features/domain/polyphonic_lesson.dart';
import 'package:wuwei_dictionary/features/domain/polyphonic_lesson_repository.dart';
import 'package:wuwei_dictionary/features/learning/pinyin_choice_pool.dart';
import 'package:wuwei_dictionary/features/learning/polyphonic_learning_page.dart';

const _lesson = PolyphonicLesson(
    level: 1,
    character: '行',
    readings: ['xíng', 'háng'],
    phrases: ['行走', '银行'],
    meanings: []);

class _Lessons implements PolyphonicLessonRepository {
  _Lessons({this.failOnce = false, this.empty = false});
  final bool failOnce;
  final bool empty;
  int attempts = 0;
  @override
  Future<List<PolyphonicLesson>> all() async {
    if (++attempts == 1 && failOnce) throw StateError('lesson unavailable');
    return empty ? [] : [_lesson];
  }
}

class _Dictionary implements DictionaryRepository {
  _Dictionary({this.failOnce = false});
  final bool failOnce;
  int attempts = 0;
  @override
  Future<List<ChineseEntry>> all() async {
    if (++attempts == 1 && failOnce) throw StateError('dictionary unavailable');
    return [];
  }

  @override
  Future<ChineseEntry?> findExactCharacter(String value) async => null;
  @override
  Future<Map<String, String>> primaryPinyinFor(Iterable<String> values) async =>
      {};
}

Future<void> _show(WidgetTester tester,
    {_Lessons? lessons, _Dictionary? dictionary}) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(ProviderScope(overrides: [
    polyphonicLearningRepositoryProvider
        .overrideWithValue(lessons ?? _Lessons()),
    dictionaryRepositoryProvider.overrideWithValue(dictionary ?? _Dictionary()),
  ], child: const MaterialApp(home: PolyphonicLearningPage())));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'challenge page retries resource failure and opens one acknowledgement per question',
      (tester) async {
    final lessons = _Lessons(failOnce: true);
    await _show(tester, lessons: lessons);
    await tester.tap(find.text('闯关'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('关卡加载失败，点击重试'));
    await tester.pumpAndSettle();
    expect(lessons.attempts, 2);
    expect(find.text('请选择词组中“行”的读音'), findsOneWidget);
    final first =
        tester.widget<PinyinChoicePool>(find.byType(PinyinChoicePool));
    first.onAnswer('xíng');
    first.onAnswer('xíng');
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('下一个读音'));
    await tester.pumpAndSettle();
    first.onAnswer('xíng');
    await tester.pump();
    expect(find.byType(AlertDialog), findsNothing);
    final second =
        tester.widget<PinyinChoicePool>(find.byType(PinyinChoicePool));
    second.onAnswer('háng');
    await tester.pumpAndSettle();
    await tester.tap(find.text('下一关'));
    await tester.pumpAndSettle();
    expect(find.text('已通关'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('已完成 1 关'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'endless page reloads failed dictionary instead of keeping a failed Future',
      (tester) async {
    final dictionary = _Dictionary(failOnce: true);
    await _show(tester, dictionary: dictionary);
    await tester.tap(find.text('无尽模式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('题库加载失败，点击重试'));
    await tester.pumpAndSettle();
    expect(dictionary.attempts, 2);
    expect(find.text('请答出这个字的全部读音'), findsOneWidget);
    expect(find.text('行'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty endless resources render a retryable empty state',
      (tester) async {
    final lessons = _Lessons(empty: true);
    await _show(tester, lessons: lessons);
    await tester.tap(find.text('无尽模式'));
    await tester.pumpAndSettle();
    expect(find.text('当前范围暂无可用的多音字'), findsOneWidget);
    await tester.tap(find.text('重新加载'));
    await tester.pumpAndSettle();
    expect(lessons.attempts, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'leaving immediately after an accepted answer keeps progress for the next route',
      (tester) async {
    await _show(tester);
    final container = ProviderScope.containerOf(
        tester.element(find.byType(PolyphonicLearningPage)));
    await tester.tap(find.text('无尽模式'));
    await tester.pumpAndSettle();
    final choices =
        tester.widget<PinyinChoicePool>(find.byType(PinyinChoicePool));
    choices.onAnswer('xíng');
    choices.onAnswer('háng');
    choices.onAnswer('háng');
    expect(container.read(polyphonicEndlessCorrectProvider), 1);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('无尽模式'));
    await tester.pumpAndSettle();
    expect(find.text('已猜中 1 个', skipOffstage: false), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(polyphonicEndlessCorrectProvider), 1);
    expect(tester.takeException(), isNull);
  });
}
