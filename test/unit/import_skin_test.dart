import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/features/domain/app_settings.dart';
import 'package:wuwei_dictionary/features/domain/appearance.dart';
import 'package:wuwei_dictionary/features/profile/application/import_skin.dart';

ImportedSkin skin(String name, [int color = 0]) => ImportedSkin(
    name: name,
    description: '',
    background: color,
    surface: 0,
    primary: 0,
    secondary: 0,
    text: 0,
    border: 0);

void main() {
  test(
      'import merges against the committed snapshot and replaces only its own name',
      () async {
    var settings = AppSettings(importedSkins: [skin('同名'), skin('其他')]);
    final ready = Completer<void>();
    final imported = skin('同名', 42);
    final action = ImportSkin(
        parse: (_, __) => imported,
        commit: (change) async {
          await ready.future;
          settings = change(settings);
        });
    var finished = false;
    final pending = action.execute(Uint8List(0), 'test').then((value) {
      finished = true;
      return value;
    });
    settings = settings
        .copyWith(importedSkins: [...settings.importedSkins, skin('并发导入')]);
    expect(finished, isFalse);
    ready.complete();
    expect(await pending, same(imported));
    expect(settings.importedSkins.map((s) => s.name), ['其他', '并发导入', '同名']);
    expect(settings.importedSkin, same(imported));
  });
  test('decode failure never calls commit', () async {
    final action = ImportSkin(
        parse: (_, __) => throw const FormatException('bad skin'),
        commit: (_) async => fail('must not commit'));
    await expectLater(
        action.execute(Uint8List(0), 'bad'), throwsFormatException);
  });
  test('commit failure propagates and no successful import is returned',
      () async {
    final action = ImportSkin(
        parse: (_, __) => skin('未保存'),
        commit: (_) async => throw StateError('disk unavailable'));
    await expectLater(action.execute(Uint8List(0), 'test'), throwsStateError);
  });
}
