class PolyphonicLesson {
  const PolyphonicLesson({
    required this.level,
    required this.character,
    required this.readings,
    required this.phrases,
    required this.meanings,
  });

  final int level;
  final String character;
  final List<String> readings;
  final List<String> phrases;
  final List<String> meanings;
}
