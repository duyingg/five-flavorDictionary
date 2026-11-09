import 'package:wuwei_dictionary/features/domain/script.dart';
import 'package:wuwei_dictionary/features/domain/dictionary_entry.dart';
import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wuwei_dictionary/features/domain/dictionary_repository.dart';
import 'package:wuwei_dictionary/features/domain/guess_progress_repository.dart';
import 'package:wuwei_dictionary/features/learning/application/guess_game.dart';

ChineseEntry _entry(String character,
        {CharacterScript script = CharacterScript.common}) =>
    ChineseEntry(
        character: character,
        pinyin: const ['zi'],
        radical: '一',
        strokeCount: 1,
        structure: '',
        unicode: '',
        senses: const [],
        sourceId: 'test',
        script: script,
        characterLevel: 1);

class _Dictionary implements DictionaryRepository {
  _Dictionary(this.load);
  final Future<List<ChineseEntry>> Function() load;
  @override
  Future<List<ChineseEntry>> all() => load();
  @override
  Future<ChineseEntry?> findExactCharacter(String value) async => null;
  @override
  Future<Map<String, String>> primaryPinyinFor(Iterable<String> values) async =>
      {};
}

class _Progress implements GuessProgressRepository {
  final values = <String>{};
  final writes = <String>[];
  Future<void> Function()? beforeSave;
  Future<void> Function()? beforeLoad;
  @override
  Future<Set<String>> load() async {
    await beforeLoad?.call();
    return Set.of(values);
  }

  @override
  Future<Set<String>> markGuessed(String value) async {
    writes.add(value);
    await beforeSave?.call();
    values.add(value);
    return Set.of(values);
  }
}

const _criteria = (display: ScriptDisplay.simplified, maxLevel: 2);

void main() {
  testWidgets(
      'progress restoration completes before the first question is selected',
      (tester) async {
    final loaded = Completer<void>();
    final progress = _Progress()
      ..values.add('甲')
      ..beforeLoad = () => loaded.future;
    final game = GuessGameController(
        _Dictionary(() async => [_entry('甲'), _entry('乙')]), progress);
    final pending = game.load(_criteria);
    expect(game.snapshot.isLoading, isTrue);
    loaded.complete();
    await pending;
    expect(game.snapshot.requireValue.current!.character, '乙');
    expect(game.snapshot.requireValue.guessed, {'甲'});
    game.dispose();
  });

  testWidgets(
      'manual skip cancels a previous answer timer without marking the next question',
      (tester) async {
    final progress = _Progress();
    final game = GuessGameController(
        _Dictionary(() async => [_entry('甲'), _entry('乙'), _entry('丙')]),
        progress,
        random: Random(1));
    await game.load(_criteria);
    final answered = game.snapshot.requireValue.current!.character;
    await game.answer('zi');
    expect(progress.writes, [answered]);
    game.skip();
    final next = game.snapshot.requireValue.current!.character;
    await tester.pump(const Duration(seconds: 1));
    expect(game.snapshot.requireValue.current!.character, next);
    expect(progress.values, {answered});
    expect(game.snapshot.requireValue.correct, isNull);
    game.dispose();
  });

  testWidgets(
      'write failure keeps the correct answer retryable and cannot be overwritten by another answer',
      (tester) async {
    final progress = _Progress()
      ..beforeSave = () async => throw StateError('disk full');
    final game =
        GuessGameController(_Dictionary(() async => [_entry('甲')]), progress);
    await game.load(_criteria);
    await game.answer('zi');
    expect(game.snapshot.requireValue.guessed, isEmpty);
    expect(game.snapshot.requireValue.failure!.character, '甲');
    expect(game.snapshot.requireValue.correct, isTrue);
    game.skip();
    await game.answer('zi');
    expect(progress.writes, ['甲']);
    progress.beforeSave = null;
    await game.retrySave();
    expect(progress.values, {'甲'});
    expect(game.snapshot.requireValue.failure, isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(game.snapshot.requireValue.current, isNull);
    game.dispose();
  });

  testWidgets(
      'filter reload waits for an admitted commit and ignores old auto-advance',
      (tester) async {
    final saved = Completer<void>();
    final progress = _Progress()..beforeSave = () => saved.future;
    final game = GuessGameController(
        _Dictionary(() async => [
              _entry('甲', script: CharacterScript.simplified),
              _entry('乙', script: CharacterScript.traditional)
            ]),
        progress);
    await game.load(_criteria);
    final saving = game.answer('zi');
    final reload = game.load((display: ScriptDisplay.traditional, maxLevel: 2));
    expect(game.snapshot.isLoading, isTrue);
    saved.complete();
    await saving;
    await reload;
    expect(game.snapshot.requireValue.current!.character, '乙');
    expect(game.snapshot.requireValue.guessed, {'甲'});
    await tester.pump(const Duration(seconds: 1));
    expect(progress.writes, ['甲']);
    expect(game.snapshot.requireValue.current!.character, '乙');
    game.dispose();
  });

  testWidgets('retry after filter change saves the failed original question',
      (tester) async {
    final progress = _Progress()
      ..beforeSave = () async => throw StateError('disk full');
    final game = GuessGameController(
        _Dictionary(() async => [
              _entry('甲', script: CharacterScript.simplified),
              _entry('乙', script: CharacterScript.traditional)
            ]),
        progress);
    await game.load(_criteria);
    await game.answer('zi');
    await game.load((display: ScriptDisplay.traditional, maxLevel: 2));
    await game.answer('zi');
    expect(progress.writes, ['甲']);
    progress.beforeSave = null;
    await game.retrySave();
    await tester.pump(const Duration(seconds: 1));
    expect(progress.writes, ['甲', '甲']);
    expect(game.snapshot.requireValue.current!.character, '乙');
    expect(game.snapshot.requireValue.correct, isNull);
    game.dispose();
  });

  testWidgets(
      'leaving the page does not discard an admitted correct-answer commit',
      (tester) async {
    final saved = Completer<void>();
    final progress = _Progress()..beforeSave = () => saved.future;
    final game =
        GuessGameController(_Dictionary(() async => [_entry('甲')]), progress);
    await game.load(_criteria);
    final saving = game.answer('zi');
    game.dispose();
    saved.complete();
    await saving;
    await tester.pump(const Duration(seconds: 1));
    expect(progress.values, {'甲'});
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a late load cannot replace newer filter results and both failures are observed',
      (tester) async {
    final old = Completer<List<ChineseEntry>>();
    var count = 0;
    final progress = _Progress();
    final game = GuessGameController(
        _Dictionary(() => ++count == 1
            ? old.future
            : Future.value([_entry('乙', script: CharacterScript.traditional)])),
        progress);
    final first = game.load(_criteria);
    await game.load((display: ScriptDisplay.traditional, maxLevel: 2));
    old.completeError(StateError('old load'));
    await first;
    expect(game.snapshot.requireValue.current!.character, '乙');
    game.dispose();
    final failing = GuessGameController(
        _Dictionary(() async => throw StateError('dictionary')),
        _Progress()..beforeLoad = () async => throw StateError('progress'));
    await failing.load(_criteria);
    expect(failing.snapshot.hasError, isTrue);
    expect(tester.takeException(), isNull);
    failing.dispose();
  });
}
