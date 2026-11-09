import 'codecs/polyphonic_lesson_codec.dart';
import '../domain/polyphonic_lesson.dart';
import '../domain/polyphonic_lesson_repository.dart';
import 'dart:convert';

import 'package:flutter/services.dart';

import '../../core/async/async_resource.dart';

class PolyphonicLearningRepository implements PolyphonicLessonRepository {
  PolyphonicLearningRepository({AssetBundle? bundle})
      : _bundle = bundle ?? rootBundle;
  final AssetBundle _bundle;

  final _resource = AsyncResource<List<PolyphonicLesson>>();

  @override
  Future<List<PolyphonicLesson>> all() => _resource.load(_read);

  Future<List<PolyphonicLesson>> _read() async {
    final raw = await _bundle.loadString('assets/data/polyphonic_lessons.json',
        cache: false);
    return (jsonDecode(raw) as List)
        .map((item) =>
            PolyphonicLessonCodec.decode(item as Map<String, dynamic>))
        .toList(growable: false);
  }
}
