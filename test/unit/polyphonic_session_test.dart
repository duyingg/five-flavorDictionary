import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wuwei_dictionary/features/domain/dictionary_entry.dart';
import 'package:wuwei_dictionary/features/domain/polyphonic_lesson.dart';
import 'package:wuwei_dictionary/features/domain/polyphonic_lesson_repository.dart';
import 'package:wuwei_dictionary/features/domain/polyphonic_practice.dart';
import 'package:wuwei_dictionary/features/domain/script.dart';
import 'package:wuwei_dictionary/features/data/codecs/polyphonic_lesson_codec.dart';
import 'package:wuwei_dictionary/features/learning/application/polyphonic_challenge.dart';
import 'package:wuwei_dictionary/features/learning/application/polyphonic_endless.dart';

const lesson = PolyphonicLesson(
    level: 1,
    character: '行',
    readings: ['xíng', 'háng'],
    phrases: ['行走', '银行'],
    meanings: []);

class Lessons implements PolyphonicLessonRepository {
  Lessons(this.read);
  final Future<List<PolyphonicLesson>> Function() read;
  @override
  Future<List<PolyphonicLesson>> all() => read();
}

ChineseEntry entry(String character,
        {List<String> readings = const ['xíng', 'háng'],
        int level = 1,
        bool difficult = false,
        CharacterScript script = CharacterScript.common}) =>
    ChineseEntry(
        character: character,
        pinyin: readings,
        radical: '',
        strokeCount: 1,
        structure: '',
        unicode: '',
        senses: const [],
        sourceId: 'test',
        characterLevel: level,
        difficult: difficult,
        script: script);

PolyphonicPool pool({bool emptyExpanded = false}) => PolyphonicPool(
        starter: [
          PolyphonicQuestion('行', ['xíng', 'háng'])
        ],
        expanded: emptyExpanded
            ? []
            : [
                PolyphonicQuestion('长', ['cháng', 'zhǎng'])
              ]);

void main() {
  test('published lesson corpus satisfies the session indexing contract', () {
    final raw = jsonDecode(
        File('assets/data/polyphonic_lessons.json').readAsStringSync()) as List;
    final lessons = raw
        .map((row) => PolyphonicLessonCodec.decode(row as Map<String, dynamic>))
        .toList();
    expect(preparePolyphonicLessons(lessons), hasLength(lessons.length));
    expect(lessons, isNotEmpty);
  });

  test(
      'lessons are frozen and mismatched phrases fail before a session is shown',
      () {
    final readings = ['xíng', 'háng'];
    final prepared = preparePolyphonicLessons([
      PolyphonicLesson(
          level: 1,
          character: '行',
          readings: readings,
          phrases: ['行走', '银行'],
          meanings: [])
    ]);
    readings.clear();
    expect(prepared.single.readings, ['xíng', 'háng']);
    expect(() => prepared.single.phrases.clear(), throwsUnsupportedError);
    expect(
        () => preparePolyphonicLessons([
              const PolyphonicLesson(
                  level: 1,
                  character: '行',
                  readings: ['xíng', 'háng'],
                  phrases: ['行走'],
                  meanings: [])
            ]),
        throwsFormatException);
  });

  test('expanded pool respects script, level, difficulty and distinct readings',
      () {
    final prepared = PolyphonicPool.prepare([
      lesson
    ], [
      entry('行'),
      entry('行'),
      entry('难', difficult: true),
      entry('高', level: 3),
      entry('傳', script: CharacterScript.traditional),
      entry('一', readings: ['yī', 'yi1']),
      entry('词', readings: ['cí yǔ', 'cí']),
    ], display: ScriptDisplay.simplified, maxLevel: 2);
    expect(prepared.expanded.map((item) => item.character), ['行']);
  });

  test(
      'selection is bounded for empty, singleton and duplicate-character pools',
      () {
    final question = PolyphonicQuestion('行', ['xíng', 'háng']);
    final duplicate =
        PolyphonicPool(starter: [question, question], expanded: []);
    expect(duplicate.choose(0, Random(0), previous: '行')!.character, '行');
    expect(duplicate.choose(10, Random(0)), isNull);
    final alternatives = PolyphonicPool(starter: [
      question,
      PolyphonicQuestion('长', ['cháng', 'zhǎng'])
    ], expanded: []);
    expect(alternatives.choose(0, Random(0), previous: '行')!.character, '长');
  });

  test('challenge validates answers and acknowledges each question only once',
      () async {
    final progress = <int>[];
    final game = PolyphonicChallengeController(Lessons(() async => [lesson]),
        completed: 0, onProgress: progress.add);
    addTearDown(game.dispose);
    await game.load();
    final first = game.snapshot.requireValue.identity;
    expect(game.answer(first, 'háng'), isNull);
    expect(game.snapshot.requireValue.correct, isFalse);
    expect(game.answer(first, 'xíng'), isNotNull);
    expect(game.answer(first, 'xíng'), isNull);
    game.acknowledge(first);
    game.acknowledge(first);
    expect(game.snapshot.requireValue.reading, 1);
    expect(game.answer(first, 'háng'), isNull);
    final second = game.snapshot.requireValue.identity;
    game.answer(second, 'háng');
    game.acknowledge(second);
    game.acknowledge(second);
    expect(game.snapshot.requireValue.complete, isTrue);
    expect(progress, [1]);
  });

  test(
      'challenge load failure is retryable and old load cannot replace new data',
      () async {
    final old = Completer<List<PolyphonicLesson>>();
    var attempt = 0;
    final game = PolyphonicChallengeController(Lessons(() {
      if (++attempt == 1) return Future.error(StateError('asset unavailable'));
      if (attempt == 2) return old.future;
      return Future.value([lesson]);
    }), completed: 0, onProgress: (_) {});
    addTearDown(game.dispose);
    await game.load();
    expect(game.snapshot.hasError, isTrue);
    final pending = game.load();
    await game.load();
    old.complete([]);
    await pending;
    expect(game.snapshot.requireValue.lesson!.character, '行');
  });

  testWidgets(
      'endless credits completion before delay and rejects duplicates and stale answers',
      (tester) async {
    final progress = <int>[];
    final game = PolyphonicEndlessController(
        loadPool: () async => pool(), completed: 0, onProgress: progress.add);
    addTearDown(game.dispose);
    await game.load();
    final first = game.snapshot.requireValue.identity;
    game.answer(first, 'fake');
    expect(game.snapshot.requireValue.feedback, PolyphonicAnswer.incorrect);
    game.answer(first, 'xíng');
    game.answer(first, 'xing2');
    expect(game.snapshot.requireValue.feedback, PolyphonicAnswer.duplicate);
    expect(game.snapshot.requireValue.guessed, hasLength(1));
    game.answer(first, 'háng');
    game.answer(first, 'háng');
    expect(progress, [1]);
    expect(game.snapshot.requireValue.correctCount, 1);
    await tester.pump(const Duration(milliseconds: 500));
    expect(game.snapshot.requireValue.identity, isNot(first));
    game.answer(first, 'xíng');
    expect(game.snapshot.requireValue.guessed, isEmpty);
    expect(progress, [1]);
  });

  testWidgets(
      'tenth completion switches pools and empty expanded pool has a stable empty state',
      (tester) async {
    for (final empty in [false, true]) {
      final game = PolyphonicEndlessController(
          loadPool: () async => pool(emptyExpanded: empty),
          completed: 9,
          onProgress: (_) {});
      await game.load();
      final id = game.snapshot.requireValue.identity;
      game.answer(id, 'xíng');
      game.answer(id, 'háng');
      await tester.pump(const Duration(milliseconds: 500));
      expect(game.snapshot.requireValue.correctCount, 10);
      expect(
          game.snapshot.requireValue.question?.character, empty ? null : '长');
      game.dispose();
    }
  });

  testWidgets(
      'leaving during feedback preserves accepted credit and cancels advance',
      (tester) async {
    final progress = <int>[];
    final game = PolyphonicEndlessController(
        loadPool: () async => pool(), completed: 0, onProgress: progress.add);
    await game.load();
    final id = game.snapshot.requireValue.identity;
    game.answer(id, 'xíng');
    game.answer(id, 'háng');
    game.dispose();
    await tester.pump(const Duration(seconds: 1));
    expect(progress, [1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'retry cancels old transition and late loads cannot change the new session',
      (tester) async {
    final old = Completer<PolyphonicPool>();
    var calls = 0;
    final game = PolyphonicEndlessController(
        loadPool: () {
          if (++calls == 1) return old.future;
          return Future.value(pool());
        },
        completed: 0,
        onProgress: (_) {});
    addTearDown(game.dispose);
    final pending = game.load();
    await game.load();
    final id = game.snapshot.requireValue.identity;
    old.complete(PolyphonicPool(starter: [], expanded: []));
    await pending;
    expect(game.snapshot.requireValue.identity, id);
    game.answer(id, 'xíng');
    game.answer(id, 'háng');
    await game.load();
    final reloaded = game.snapshot.requireValue.identity;
    await tester.pump(const Duration(seconds: 1));
    expect(game.snapshot.requireValue.identity, reloaded);
    expect(game.snapshot.requireValue.correctCount, 1);
  });

  test('both controllers discard failed resources arriving after disposal',
      () async {
    final lessons = Completer<List<PolyphonicLesson>>();
    final questions = Completer<PolyphonicPool>();
    final challenge = PolyphonicChallengeController(
        Lessons(() => lessons.future),
        completed: 0,
        onProgress: (_) => fail('disposed challenge wrote progress'));
    final endless = PolyphonicEndlessController(
        loadPool: () => questions.future,
        completed: 0,
        onProgress: (_) => fail('disposed endless wrote progress'));
    final first = challenge.load();
    final second = endless.load();
    challenge.dispose();
    endless.dispose();
    lessons.completeError(StateError('late lesson failure'));
    questions.completeError(StateError('late pool failure'));
    await Future.wait([first, second]);
  });
}
