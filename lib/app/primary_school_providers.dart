import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../features/data/primary_school_catalog_repository.dart';
import '../features/domain/primary_school_catalog.dart';
import 'repository_providers.dart';

final primarySchoolCatalogRepositoryProvider =
    Provider<PrimarySchoolCatalogRepository>(
        (ref) => AssetPrimarySchoolCatalogRepository());
final primarySchoolLearningProvider = FutureProvider.autoDispose((ref) async {
  // Attach to both futures immediately: either resource can fail first.
  final (catalog, entries) = await (
    ref.watch(primarySchoolCatalogRepositoryProvider).load(),
    ref.watch(dictionaryRepositoryProvider).all(),
  ).wait;
  return PrimarySchoolLearningData(catalog, entries);
});
