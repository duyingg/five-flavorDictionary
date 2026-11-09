import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/culture_providers.dart';
import '../../app/app_routes.dart';
import '../domain/culture_content.dart';
import 'school_books.dart';

class SchoolBooksSection extends ConsumerWidget {
  const SchoolBooksSection({required this.schoolId, super.key});

  final String schoolId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = schoolBookIds[schoolId];
    if (ids == null || ids.isEmpty) return const SizedBox.shrink();
    return ref.watch(cultureItemsProvider(CultureCategory.classics)).when(
          data: (items) {
            final byId = {for (final item in items) item.id: item};
            final books = [
              for (final id in ids)
                if (byId[id] != null) byId[id]!
            ];
            if (books.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 28),
                Text('相关典籍', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                for (final book in books)
                  Card(
                    child: ListTile(
                      title: Text('《${book.title}》'),
                      subtitle: Text(book.subtitle),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () =>
                          context.push(AppRoutes.cultureDetail(book.id)),
                    ),
                  ),
              ],
            );
          },
          loading: () => const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, __) => TextButton(
              onPressed: () => ref
                  .invalidate(cultureItemsProvider(CultureCategory.classics)),
              child: const Text('相关典籍加载失败，点击重试')),
        );
  }
}
