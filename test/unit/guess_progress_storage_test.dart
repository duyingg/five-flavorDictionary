import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wuwei_dictionary/core/storage/storage_diagnostics.dart';
import 'package:wuwei_dictionary/core/storage/versioned_record.dart';
import 'package:wuwei_dictionary/features/data/guess_progress_storage.dart';
import 'package:wuwei_dictionary/features/data/preferences_record_storage.dart';

class _FailingStorage implements RecordStorage {
  _FailingStorage(this.delegate, this.fail);
  final RecordStorage delegate;
  final bool Function() fail;
  @override
  Future<String?> read(String key) => delegate.read(key);
  @override
  Future<void> write(String key, String value) {
    if (fail() && key == GuessProgressStorage.record.key) {
      throw StateError('disk full');
    }
    return delegate.write(key, value);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
      'legacy progress is preserved and two writers merge their latest completed answers',
      () async {
    SharedPreferences.setMockInitialValues({
      GuessProgressStorage.legacyKey: ['旧']
    });
    final first = GuessProgressStorage();
    final second = GuessProgressStorage();
    expect(await first.load(), {'旧'});
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(GuessProgressStorage.record.key), isFalse);
    await Future.wait([
      for (var i = 0; i < 50; i++)
        (i.isEven ? first : second).markGuessed('字$i')
    ]);
    expect((await first.load()).length, 51);
    expect(prefs.getStringList(GuessProgressStorage.legacyKey), ['旧']);
  });
  test('failed commit is not published and corruption recovery is reported',
      () async {
    var fail = false;
    final diagnostics = StorageDiagnostics();
    final store = GuessProgressStorage(
        diagnostics: diagnostics,
        storage: (prefs) =>
            _FailingStorage(PreferencesRecordStorage(prefs), () => fail));
    await store.markGuessed('甲');
    fail = true;
    await expectLater(store.markGuessed('乙'), throwsStateError);
    expect(await store.load(), {'甲'});
    fail = false;
    await store.markGuessed('乙');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(GuessProgressStorage.record.key, '{broken');
    expect(await store.load(), {'甲'});
    expect(diagnostics.issues.single.kind, StorageIssueKind.recovered);
    expect(prefs.getString(GuessProgressStorage.record.key), '{broken');
    await store.markGuessed('丙');
    expect(await store.load(), {'甲', '丙'});
    expect(diagnostics.issues.single.kind, StorageIssueKind.recovered);
    diagnostics.clear(GuessProgressStorage.record.key);
    expect(diagnostics.issues, isEmpty);
    diagnostics.close();
  });
  test('malformed legacy progress is not silently replaced by an empty set',
      () async {
    SharedPreferences.setMockInitialValues(
        {GuessProgressStorage.legacyKey: 42});
    final store = GuessProgressStorage();
    await expectLater(store.load(), throwsFormatException);
    await expectLater(store.markGuessed('甲'), throwsFormatException);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.get(GuessProgressStorage.legacyKey), 42);
    expect(prefs.containsKey(GuessProgressStorage.record.key), isFalse);
  });
}
