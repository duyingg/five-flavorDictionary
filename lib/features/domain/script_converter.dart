import 'script.dart';

abstract interface class ScriptConverter {
  String convert(String text, ScriptDisplay display);
  String toSimplified(String text);
  String toTraditional(String text);
}
