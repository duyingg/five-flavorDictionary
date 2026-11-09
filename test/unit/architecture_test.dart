import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'repository contracts and daily selection do not live in data implementations',
      () {
    for (final file
        in Directory('lib/features/data').listSync().whereType<File>()) {
      if (!file.path.endsWith('_repository.dart')) continue;
      expect(
          file.readAsStringSync(), isNot(contains('abstract interface class')),
          reason: file.path);
    }
    expect(File('lib/features/domain/daily_content_service.dart').existsSync(),
        isTrue);
  });
  test('migrated learning pages do not own resource loading or decoding', () {
    for (final name in [
      'polyphonic_learning_page',
      'polyphonic_challenge_page',
      'polyphonic_endless_page',
      'primary_school_characters_page',
      'favorites_page'
    ]) {
      final source =
          File('lib/features/learning/$name.dart').readAsStringSync();
      expect(source, isNot(contains('repository_providers.dart')),
          reason: name);
      expect(source, isNot(contains('rootBundle')), reason: name);
      expect(source, isNot(contains('jsonDecode')), reason: name);
      expect(source, isNot(contains('FutureBuilder')), reason: name);
    }
  });
  test('domain models own semantics while serialization stays in data adapters',
      () {
    for (final file in Directory('lib/features/domain')
        .listSync(recursive: true)
        .whereType<File>()) {
      final source = file.readAsStringSync();
      expect(
          RegExp(r'\b(?:fromJson|toJson|jsonDecode|jsonEncode)\b')
              .hasMatch(source),
          isFalse,
          reason: file.path);
    }
    for (final path in [
      'lib/features/domain/models.dart',
      'lib/app/providers.dart',
      'lib/features/data/repositories.dart',
      'lib/features/data/content_repositories.dart',
      'lib/features/culture/culture_pages.dart',
      'lib/features/culture/culture_home_part.dart',
      'lib/features/culture/culture_detail_part.dart',
      'lib/features/culture/poetry_detail_part.dart',
      'lib/features/learning/poetry_vocabulary.dart',
      'lib/features/data/daily_content_service.dart',
    ]) {
      expect(File(path).existsSync(), isFalse,
          reason: 'Import the owning module instead of recreating $path');
    }
  });
  test('query use cases and migrated views do not reach into storage or codecs',
      () {
    final failures = <String>[];
    final files = <File>[
      for (final directory in [
        'lib/features/dictionary/application',
        'lib/features/learning/application',
        'lib/features/culture/application',
        'lib/features/profile/application'
      ])
        ...Directory(directory).listSync(recursive: true).whereType<File>(),
      for (final path in [
        'lib/features/index_search/index_search_page.dart',
        'lib/features/learning/classical_dictionary_page.dart',
        'lib/features/learning/word_study_page.dart',
        'lib/features/learning/guess_character_page.dart',
        'lib/features/learning/polyphonic_learning_page.dart',
        'lib/features/learning/polyphonic_challenge_page.dart',
        'lib/features/learning/polyphonic_endless_page.dart',
        'lib/features/learning/primary_school_characters_page.dart',
        'lib/features/learning/favorites_page.dart',
        'lib/features/learning/sentence_page.dart',
        'lib/features/learning/poetry_vocabulary_page.dart',
        'lib/features/privacy/privacy_notice_gate.dart',
        'lib/features/dictionary/dictionary_pages.dart',
        'lib/features/dictionary/word_detail_page.dart',
        'lib/features/floating_search/floating_detail_page.dart',
        'lib/features/culture/poetry_browser.dart',
        'lib/features/culture/culture_page.dart',
        'lib/features/culture/culture_detail_page.dart',
        'lib/features/culture/culture_passage_reader.dart',
        'lib/features/culture/poetry_detail_page.dart',
        'lib/features/culture/poetry_author_page.dart',
        'lib/features/culture/rhyme_books.dart',
        'lib/features/profile/settings_page.dart',
        'lib/features/profile/search_history_page.dart'
      ])
        File(path),
    ];
    for (final file in files) {
      for (final match in RegExp(r'''import\s+['"]([^'"]+)['"]''')
          .allMatches(file.readAsStringSync())) {
        final uri = match.group(1)!;
        if (uri.contains('/data/') ||
            uri.contains('shared_preferences') ||
            uri.contains('hive') ||
            uri.contains('binary_codec')) {
          failures.add('${file.path} -> $uri');
        }
      }
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });
  test('domain and data layers cannot depend on application or UI modules', () {
    final failures = <String>[];
    for (final directory in ['lib/features/domain', 'lib/features/data']) {
      for (final file
          in Directory(directory).listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        for (final match in RegExp(r'''(?:import|export)\s+['"]([^'"]+)['"]''')
            .allMatches(file.readAsStringSync())) {
          final uri = match.group(1)!;
          if (uri.contains('/app/') ||
              uri.contains('/widgets/') ||
              uri.contains('_page.dart') ||
              uri.contains('flutter/material.dart') ||
              uri.contains('flutter/widgets.dart') ||
              (directory.endsWith('domain') &&
                  (uri.contains('../data/') || uri.startsWith('package:')))) {
            failures.add('${file.path} -> $uri');
          }
        }
      }
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  test('reading engine depends only on its domain and Flutter rendering', () {
    final failures = <String>[];
    for (final file in Directory('lib/features/reading')
        .listSync(recursive: true)
        .whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final domain = file.path.replaceAll('\\', '/').contains('/domain/');
      for (final match in RegExp(r'''(?:import|export)\s+['"]([^'"]+)['"]''')
          .allMatches(file.readAsStringSync())) {
        final uri = match.group(1)!;
        if (uri.contains('/app/') ||
            uri.contains('/culture/') ||
            uri.contains('/data/') ||
            uri.contains('riverpod') ||
            (domain && uri.startsWith('package:flutter/'))) {
          failures.add('${file.path} -> $uri');
        }
      }
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  test('provider modules have no circular dependency or facade back-reference',
      () {
    final modules = Directory('lib/app')
        .listSync()
        .whereType<File>()
        .where((file) => RegExp(r'_providers?\.dart$').hasMatch(file.path));
    final graph = <String, List<String>>{};
    for (final file in modules) {
      final source = file.readAsStringSync();
      expect(source, isNot(contains("import 'providers.dart'")),
          reason: file.path);
      graph[file.uri.pathSegments.last] = [
        for (final match in RegExp(r"import '([a-z_]+_providers?\.dart)'")
            .allMatches(source))
          match.group(1)!,
      ];
    }
    void visit(String node, Set<String> path) {
      expect(path, isNot(contains(node)),
          reason: '${path.join(' -> ')} -> $node');
      for (final dependency in graph[node] ?? <String>[]) {
        visit(dependency, {...path, node});
      }
    }

    for (final node in graph.keys) {
      visit(node, {});
    }
  });
}
