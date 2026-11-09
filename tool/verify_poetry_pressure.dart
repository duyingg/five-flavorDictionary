// Host-side contracts/measurements, not Android frame-rate acceptance.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:wuwei_dictionary/features/data/poetry_binary_codec.dart';
import 'package:wuwei_dictionary/features/domain/poetry_query.dart';

void require(bool condition, String message) {
  if (!condition) throw StateError(message);
}

Future<void> main() async {
  final load = Stopwatch()..start();
  final catalog = PoetryBinaryCodec.open(ByteData.sublistView(
      File('assets/data/poetry_items_full.wvp').readAsBytesSync()));
  final standard = catalog.subset(ByteData.sublistView(
      File('assets/data/poetry_standard_index.wvi').readAsBytesSync()));
  load.stop();
  require(catalog.length > 50000, 'Expected the shipped large catalog');
  final first = catalog.itemAt(0);
  require(
      identical(first, catalog.itemAt(0)), 'Nearby row cache is not reused');
  final scroll = Stopwatch()..start();
  var decoded = 0;
  for (var page = 0; page < 100; page++) {
    final start = (page * 997) % (catalog.length - 100);
    for (var row = start; row < start + 100; row++) {
      require(catalog.itemAt(row).id.isNotEmpty, 'Invalid visible row');
      decoded++;
    }
  }
  scroll.stop();
  // Recent rows remain cached, early rows are released after long navigation.
  require(!identical(first, catalog.itemAt(0)), 'Long scroll retained old row');
  final recent = catalog.itemAt(catalog.length - 1);
  require(identical(recent, catalog.itemAt(catalog.length - 1)),
      'Recent row cache disappeared');

  final searches = <Map<String, Object>>[];
  for (final query in [
    const PoetryQuery(text: '明月'),
    const PoetryQuery(author: '李白', exactAuthor: true),
    const PoetryQuery(translatedOnly: true),
  ]) {
    var heartbeats = 0;
    final timer =
        Timer.periodic(const Duration(milliseconds: 1), (_) => heartbeats++);
    final watch = Stopwatch()..start();
    final selection = (await catalog.selectAsync(query))!;
    watch.stop();
    timer.cancel();
    require(selection.length == catalog.select(query).length,
        'Chunked search differs from synchronous selection');
    require(heartbeats > 0, 'Search never yielded to the event loop');
    searches.add({
      'matches': selection.length,
      'elapsedMs': watch.elapsedMilliseconds,
      'eventLoopTicks': heartbeats
    });
  }

  var cancelled = 0;
  final cancellationTimes = <int>[];
  for (var run = 0; run < 30; run++) {
    var obsolete = false;
    var checks = 0;
    final watch = Stopwatch()..start();
    final pending =
        catalog.selectAsync(const PoetryQuery(text: '明月'), isCancelled: () {
      checks++;
      return obsolete;
    });
    Timer.run(() => obsolete = true);
    final result = await pending;
    watch.stop();
    require(result == null, 'Obsolete search published a selection');
    require(checks <= 3, 'Cancellation continued scanning too many chunks');
    cancellationTimes.add(watch.elapsedMilliseconds);
    cancelled++;
  }

  for (final view in [catalog, standard]) {
    final ascending =
        view.select(const PoetryQuery(order: PoetryOrder.ascending));
    final descending =
        view.select(const PoetryQuery(order: PoetryOrder.descending));
    for (var position = 0; position < view.length; position += 127) {
      final item = ascending.itemAt(position);
      require(item.id == descending.itemAt(view.length - position - 1).id,
          'Order reversal changed row identity');
      require(view.findById(item.id)?.id == item.id,
          'Indexed detail lookup differs');
    }
  }
  stdout.writeln(const JsonEncoder.withIndent('  ').convert({
    'environment':
        'Windows host Dart JIT; not Android frames or durable storage',
    'fullCount': catalog.length,
    'standardCount': standard.length,
    'loadMs': load.elapsedMilliseconds,
    'visibleRowReads': decoded,
    'rowReadMs': scroll.elapsedMilliseconds,
    'recentCacheReusedAndOldRowEvicted': true,
    'searches': searches,
    'cancelledRequests': cancelled,
    'cancellationMs': cancellationTimes,
    'orderAndDetailIdentity': 'passed',
    'processRssBytesAtEnd': ProcessInfo.currentRss,
  }));
}
