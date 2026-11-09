import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/core/storage/storage_diagnostics.dart';
import 'package:wuwei_dictionary/features/data/legacy_preferences.dart';
import 'package:wuwei_dictionary/features/data/user_collections_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late StorageDiagnostics diagnostics;
  late UserCollectionsStorage storage;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    diagnostics = StorageDiagnostics();
    storage = UserCollectionsStorage(diagnostics: diagnostics);
  });
  tearDown(() => diagnostics.close());

  test(
      'invalid legacy collection types are visible and their raw values survive a new commit',
      () async {
    SharedPreferences.setMockInitialValues({
      PreferencesKeys.favorites: 'private broken favorites',
      PreferencesKeys.searchHistory: 42,
    });
    expect(await storage.loadFavorites(), isEmpty);
    expect(await storage.loadHistory(), isEmpty);
    expect(diagnostics.issues.map((issue) => issue.area), ['收藏', '查询历史']);
    expect(
        diagnostics.issues
            .every((issue) => issue.kind == StorageIssueKind.legacyDamaged),
        isTrue);
    expect(diagnostics.issues.any((issue) => issue.message.contains('private')),
        isFalse);
    await storage.toggleFavorite('甲');
    expect(await storage.loadFavorites(), {'甲'});
    expect(diagnostics.issues.length, 2); // Sticky until acknowledged.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.get(PreferencesKeys.favorites), 'private broken favorites');
    expect(prefs.get(PreferencesKeys.searchHistory), 42);
  });

  test(
      'partial legacy notes report counts without revealing content or erasing damaged records',
      () async {
    final raw = jsonEncode([
      {
        'id': '1',
        'character': '甲',
        'content': '私人便签',
        'createdAt': '2026-11-09T08:00:00'
      },
      {'id': 'bad', 'content': '私人损坏内容'},
      'bad row',
    ]);
    SharedPreferences.setMockInitialValues(
        {PreferencesKeys.sentenceNotes: raw});
    final notes = await storage.loadNotes();
    expect(notes.single.content, '私人便签');
    final issue = diagnostics.issues.single;
    expect(issue.kind, StorageIssueKind.legacyDamaged);
    expect(issue.message, contains('1 条便签'));
    expect(issue.message, contains('2 条记录'));
    expect(issue.message, isNot(contains('私人')));
    await storage.saveNotes(notes);
    expect((await storage.loadNotes()).single.id, '1');
    expect(diagnostics.issues.single, same(issue));
    expect(
        (await SharedPreferences.getInstance())
            .get(PreferencesKeys.sentenceNotes),
        raw);
  });

  test(
      'unreadable and wrongly shaped notes are diagnosed while absent or valid empty data is not',
      () async {
    for (final value in [17, '{broken', '{"not":"a list"}']) {
      SharedPreferences.setMockInitialValues(
          {PreferencesKeys.sentenceNotes: value});
      expect(await storage.loadNotes(), isEmpty);
      expect(diagnostics.issues.single.kind, StorageIssueKind.legacyDamaged);
      expect(
          (await SharedPreferences.getInstance())
              .get(PreferencesKeys.sentenceNotes),
          value);
      diagnostics.clear(diagnostics.issues.single.id);
    }
    SharedPreferences.setMockInitialValues(
        {PreferencesKeys.sentenceNotes: '[]'});
    expect(await storage.loadNotes(), isEmpty);
    expect(diagnostics.issues, isEmpty);
    SharedPreferences.setMockInitialValues({});
    expect(await storage.loadFavorites(), isEmpty);
    expect(await storage.loadHistory(), isEmpty);
    expect(await storage.loadNotes(), isEmpty);
    expect(diagnostics.issues, isEmpty);
  });
}
