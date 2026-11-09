import '../domain/poetry_repository.dart';
import '../domain/poetry_item.dart';
import 'package:flutter/services.dart';

import '../../core/async/async_resource.dart';
import 'poetry_binary_codec.dart';

class AssetPoetryRepository implements PoetryRepository {
  AssetPoetryRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;
  final AssetBundle _bundle;

  final _fullResource = AsyncResource<PoetryCatalog>();
  final _defaultResource = AsyncResource<PoetryCatalog>();

  Future<PoetryCatalog> _full() => _fullResource.load(_readFull);

  Future<PoetryCatalog> _readFull() async {
    return PoetryBinaryCodec.open(
      await _bundle.load('assets/data/poetry_items_full.wvp'),
    );
  }

  Future<PoetryCatalog> _default() => _defaultResource.load(_readDefault);

  Future<PoetryCatalog> _readDefault() async {
    final full = await _full();
    final index = await _bundle.load('assets/data/poetry_standard_index.wvi');
    return full.subset(index);
  }

  @override
  Future<PoetryCatalog> catalog({bool fullLibrary = false}) =>
      fullLibrary ? _full() : _default();

  @override
  Future<PoetryItem?> getById(String id, {bool fullLibrary = false}) async {
    return (await catalog(fullLibrary: fullLibrary)).findById(id);
  }
}
