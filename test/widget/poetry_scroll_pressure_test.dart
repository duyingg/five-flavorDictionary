import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/app/user_state_providers.dart';
import 'package:wuwei_dictionary/features/culture/poetry_browser.dart';
import 'package:wuwei_dictionary/features/data/han_script_converter.dart';
import 'package:wuwei_dictionary/features/domain/app_settings.dart';
import 'package:wuwei_dictionary/features/domain/poetry_item.dart';
import 'package:wuwei_dictionary/features/domain/poetry_query.dart';
import 'package:wuwei_dictionary/features/domain/poetry_repository.dart';

class _Settings extends SettingsController {
  @override
  Future<AppSettings> build() async => const AppSettings();
}

class _LargeCatalog implements PoetryLibrary, PoetryItems {
  int selections = 0;
  final readPositions = <int>{};
  @override
  int get length => 1000000;
  @override
  PoetryItem itemAt(int position) {
    RangeError.checkValidIndex(position, this, 'position', length);
    readPositions.add(position);
    return PoetryItem(
        id: 'stress-$position',
        title: '压力诗 $position',
        author: '作者',
        dynasty: '唐',
        form: '',
        style: '',
        theme: '',
        emotion: '',
        content: '山水清音',
        shuffleKey: position,
        sequence: position,
        searchText: '',
        sourceId: 'synthetic-pressure');
  }

  @override
  PoetryItem? findById(String id) => null;
  @override
  PoetryItems select(PoetryQuery query) {
    selections++;
    return this;
  }

  @override
  Future<PoetryItems?> selectAsync(PoetryQuery query,
          {int chunkSize = 4096, bool Function()? isCancelled}) async =>
      select(query);
}

class _Repository implements PoetryRepository {
  _Repository(this.data);
  final _LargeCatalog data;
  @override
  Future<PoetryLibrary> catalog({bool fullLibrary = false}) async => data;
  @override
  Future<PoetryItem?> getById(String id, {bool fullLibrary = false}) async =>
      null;
}

void main() {
  testWidgets(
      'million-row browser keeps widgets lazy through 100 page extensions',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final catalog = _LargeCatalog();
    await tester.pumpWidget(ProviderScope(overrides: [
      settingsControllerProvider.overrideWith(_Settings.new),
      poetryRepositoryProvider.overrideWithValue(_Repository(catalog)),
      hanScriptConverterProvider
          .overrideWith((_) async => const HanScriptConverter.empty()),
    ], child: const MaterialApp(home: Scaffold(body: PoetryBrowser()))));
    await tester.pumpAndSettle();
    final selections = catalog.selections;
    expect(catalog.readPositions.length, lessThan(20));
    final scroll = tester.widget<ListView>(find.byType(ListView)).controller!;
    for (var page = 0; page < 100; page++) {
      scroll.jumpTo(scroll.position.maxScrollExtent * .75);
      await tester.pump();
      await tester.pump();
      expect(find.byType(Card).evaluate().length, lessThan(20));
      expect(tester.takeException(), isNull);
    }
    expect(catalog.selections, selections,
        reason: 'Paging must reuse the original selection');
    expect(catalog.readPositions.reduce((a, b) => a > b ? a : b),
        greaterThan(5000));
    expect(catalog.readPositions.length, lessThan(3000),
        reason: 'Do not decode all revealed rows');
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.text('压力诗 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
