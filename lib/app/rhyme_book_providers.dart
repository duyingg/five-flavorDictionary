import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/async/query_cancellation.dart';
import '../features/culture/application/search_rhyme_book.dart';
import '../features/data/rhyme_book_repository.dart';
import '../features/domain/rhyme_book.dart';
import 'repository_providers.dart';

final rhymeBookRepositoryProvider =
    Provider<RhymeBookRepository>((ref) => AssetRhymeBookRepository());
final rhymeBooksProvider = FutureProvider<List<RhymeBook>>(
    (ref) => ref.watch(rhymeBookRepositoryProvider).books());
final rhymeSectionProvider = FutureProvider.autoDispose
    .family<List<RhymeBlock>, String>(
        (ref, asset) => ref.watch(rhymeBookRepositoryProvider).section(asset));

final rhymeContentsSearchProvider = FutureProvider.autoDispose
    .family<List<int>, ({RhymeBook book, String query})>((ref, request) async {
  final cancellation = QueryCancellation();
  ref.onDispose(cancellation.cancel);
  final converter = await ref.watch(hanScriptConverterProvider.future);
  return SearchRhymeBook(converter.toSimplified)
      .contents(request.book, request.query, cancellation);
});

final rhymeSectionSearchProvider = FutureProvider.autoDispose
    .family<List<RhymeBlock>, ({String asset, String query})>(
        (ref, request) async {
  final cancellation = QueryCancellation();
  ref.onDispose(cancellation.cancel);
  final (source, converter) = await (
    ref.watch(rhymeSectionProvider(request.asset).future),
    ref.watch(hanScriptConverterProvider.future),
  ).wait;
  return SearchRhymeBook(converter.toSimplified)
      .section(source, request.query, cancellation);
});
