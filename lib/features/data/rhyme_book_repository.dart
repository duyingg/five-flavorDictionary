import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../core/async/async_resource.dart';
import '../domain/rhyme_book.dart';
import 'codecs/rhyme_book_codec.dart';

class AssetRhymeBookRepository implements RhymeBookRepository {
  AssetRhymeBookRepository({AssetBundle? bundle})
      : _bundle = bundle ?? rootBundle;
  final AssetBundle _bundle;
  final _catalog = AsyncResource<List<RhymeBook>>();
  @override
  Future<List<RhymeBook>> books() =>
      _catalog.load(() async => RhymeBookCodec.books(await _bundle
          .loadString('assets/data/rhyme_books/catalog.json', cache: false)));
  @override
  Future<List<RhymeBlock>> section(String asset) async => compute(
      RhymeBookCodec.section, await _bundle.loadString(asset, cache: false));
}
