import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/core/storage/versioned_record.dart';

class _Disk implements RecordStorage {
  final values = <String, String>{};
  String? failKey;
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    if (key == failKey) throw StateError('disk write failed');
    values[key] = value;
  }
}

void main() {
  final record = VersionedRecord<Map<String, dynamic>>(
    key: 'settings',
    decode: (data) {
      if (data is! Map<String, dynamic> ||
          data['theme'] is! String ||
          data['size'] is! int) {
        throw const FormatException('Invalid settings');
      }
      return data;
    },
    encode: (data) => data,
  );
  const original = {'theme': 'jade', 'size': 1};
  const changed = {'theme': 'night', 'size': 2};

  for (final phase in ['settings.recovery', 'settings']) {
    test('failure writing $phase leaves the entire previous commit intact',
        () async {
      final disk = _Disk();
      await record.commit(disk, original);
      disk.failKey = phase;
      await expectLater(record.commit(disk, changed), throwsStateError);
      expect((await record.read(disk))!.value, original);
      disk.failKey = null;
      expect((await record.commit(disk, changed)).revision, 2);
      expect((await record.read(disk))!.value, changed);
    });
  }

  test('corrupt primary recovers previous valid snapshot and can commit again',
      () async {
    final disk = _Disk();
    await record.commit(disk, original);
    await record.commit(disk, changed);
    disk.values[record.key] = '{truncated';
    final restored = (await record.read(disk))!;
    expect(restored.recovered, isTrue);
    expect(restored.value, original);
    expect(disk.values[record.key], '{truncated'); // Reads never rewrite data.
    await record.commit(disk, changed);
    expect((await record.read(disk))!.value, changed);
  });

  test(
      'unrecoverable data is preserved and never silently replaced by defaults',
      () async {
    final disk = _Disk()..values['settings'] = '{broken';
    await expectLater(record.read(disk), throwsA(isA<CorruptRecord>()));
    await expectLater(
        record.commit(disk, original), throwsA(isA<CorruptRecord>()));
    expect(disk.values, {'settings': '{broken'});
  });

  test('newer schemas cannot be downgraded using an older backup', () async {
    final disk = _Disk();
    await record.commit(disk, original);
    await record.commit(disk, changed);
    disk.values['settings'] = '{"schema":99,"revision":3,"data":{}}';
    await expectLater(record.commit(disk, original),
        throwsA(isA<UnsupportedRecordVersion>()));
    expect(disk.values['settings'], contains('"schema":99'));
  });
}
