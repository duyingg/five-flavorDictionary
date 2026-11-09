import 'package:flutter/services.dart';
import '../../core/async/async_resource.dart';
import '../domain/primary_school_catalog.dart';
import 'codecs/primary_school_catalog_codec.dart';

class AssetPrimarySchoolCatalogRepository
    implements PrimarySchoolCatalogRepository {
  AssetPrimarySchoolCatalogRepository({AssetBundle? bundle})
      : _bundle = bundle ?? rootBundle;
  final AssetBundle _bundle;
  final _resource = AsyncResource<PrimarySchoolCatalog>();
  @override
  Future<PrimarySchoolCatalog> load() =>
      _resource.load(() async => PrimarySchoolCatalogCodec.decode(
          await _bundle.loadString('assets/data/primary_school_characters.json',
              cache: false)));
}
