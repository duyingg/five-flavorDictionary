import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/core/app_version.dart';

void main() {
  test('displayed version is supplied by the same manifest as Flutter builds',
      () {
    final manifest = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(r'^version:\s*(\S+)', multiLine: true)
        .firstMatch(manifest)!
        .group(1)!;
    expect(appVersion, version);
  });
}
