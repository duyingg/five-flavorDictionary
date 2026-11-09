enum CharacterScript { simplified, traditional, common }

extension CharacterScriptLabel on CharacterScript {
  String get label => switch (this) {
        CharacterScript.simplified => '简体字',
        CharacterScript.traditional => '繁体字',
        CharacterScript.common => '简繁同形',
      };
}

enum ScriptDisplay { simplified, traditional }

extension ScriptDisplayLabel on ScriptDisplay {
  String get label => switch (this) {
        ScriptDisplay.simplified => '简体',
        ScriptDisplay.traditional => '繁体',
      };
}
