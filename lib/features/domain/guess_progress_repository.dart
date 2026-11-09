abstract interface class GuessProgressRepository {
  Future<Set<String>> load();
  Future<Set<String>> markGuessed(String character);
}
